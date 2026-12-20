#!/usr/bin/env python3
"""validate.py — YAML / manifest / consistency checks for LinuxiumOS.

Invoked by scripts/validate.sh (and therefore CI). Exit code 0 means
all checks passed; 1 means at least one problem was reported.
"""

from __future__ import annotations

import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    print("  FAIL: python3-yaml is required (apt-get install python3-yaml)",
          file=sys.stderr)
    sys.exit(1)

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.cwd()
FAILURES = 0


def fail(message: str) -> None:
    global FAILURES
    FAILURES += 1
    print(f"  FAIL: {message}", file=sys.stderr)


def ok(message: str) -> None:
    print(f"    ok: {message}")


def parse_yaml_files() -> dict[Path, object]:
    loaded: dict[Path, object] = {}
    for path in sorted(ROOT.rglob("*.yml")) + sorted(ROOT.rglob("*.yaml")):
        if any(part in {".git", "chroot", "cache", "build"} for part in path.parts):
            continue
        try:
            loaded[path] = yaml.safe_load(path.read_text(encoding="utf-8"))
        except yaml.YAMLError as exc:
            fail(f"{path.relative_to(ROOT)}: invalid YAML: {exc}")
    return loaded


def check_manifest(documents: dict[Path, object]) -> None:
    manifest_path = ROOT / "config" / "linuxium.yml"
    manifest = documents.get(manifest_path)
    if manifest is None:
        fail("config/linuxium.yml missing or unparseable")
        return

    required = [
        "name",
        "version",
        "codename",
        "summary",
        ("base", "distribution"),
        ("base", "mode"),
        ("base", "mirror"),
        ("base", "archive_areas"),
        ("desktop", "environment"),
        ("desktop", "session"),
        ("iso", "application"),
        ("iso", "publisher"),
        ("iso", "volume"),
        ("iso", "image_name"),
        ("iso", "debian_installer"),
        ("iso", "bootappend_live"),
        ("branding", "mascot"),
        ("branding", "plymouth_theme"),
        ("branding", "grub_theme"),
        ("branding", "default_wallpaper"),
        ("branding", "wallpapers_dir"),
        ("branding", "accent_color"),
    ]
    for key in required:
        node: object = manifest
        path = key if isinstance(key, tuple) else (key,)
        for part in path:
            if not isinstance(node, dict) or part not in node:
                fail(f"manifest missing key: {'.'.join(path)}")
                node = None
                break
            node = node[part]
        if node is not None and node == "":
            fail(f"manifest key empty: {'.'.join(path)}")

    packages = (manifest.get("packages") or {}).get("gnome") if isinstance(manifest, dict) else None
    if not isinstance(packages, list) or not packages:
        fail("manifest packages.gnome must be a non-empty list")
    elif not all(isinstance(p, str) and p for p in packages):
        fail("manifest packages.gnome entries must be non-empty strings")

    if not isinstance(manifest, dict):
        return

    mascot = manifest.get("branding", {}).get("mascot")
    if isinstance(mascot, str) and not (ROOT / mascot).is_file():
        fail(f"branding.mascot not found: {mascot}")

    wallpapers_dir = manifest.get("branding", {}).get("wallpapers_dir")
    if isinstance(wallpapers_dir, str):
        wallpapers = sorted((ROOT / wallpapers_dir).glob("*.png")) \
            if (ROOT / wallpapers_dir).is_dir() else []
        if len(wallpapers) < 3:
            fail(f"expected >=3 wallpapers in {wallpapers_dir}, found {len(wallpapers)}")
        default_wp = manifest.get("branding", {}).get("default_wallpaper")
        if isinstance(default_wp, str) and default_wp not in {p.name for p in wallpapers}:
            fail(f"branding.default_wallpaper not among wallpapers: {default_wp}")

    distribution = manifest.get("base", {}).get("distribution")
    if isinstance(distribution, str) and not re.fullmatch(r"[a-z][a-z0-9-]*", distribution):
        fail(f"base.distribution does not look like a Debian codename: {distribution}")

    ok("manifest schema")


def check_workflows(documents: dict[Path, object]) -> None:
    referenced: set[str] = set()
    for path, doc in documents.items():
        if ".github" not in path.parts:
            continue
        if not isinstance(doc, dict) or "jobs" not in doc:
            fail(f"{path.relative_to(ROOT)}: no jobs mapping found")
            continue
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r"\./scripts/[A-Za-z0-9_.-]+", text):
            referenced.add(match.group(0)[2:])
    missing = sorted(ref for ref in referenced if not (ROOT / ref).is_file())
    for ref in missing:
        fail(f"workflow references missing script: {ref}")
    if referenced and not missing:
        ok(f"workflow scripts exist ({len(referenced)} referenced)")


def check_python_files() -> None:
    """Every Python file (validate.py, the Linuxium Settings app) must compile."""
    checked = 0
    for path in sorted(ROOT.rglob("*.py")):
        if any(part in {".git", "chroot", "cache", "build", "venv"}
               for part in path.parts):
            continue
        try:
            compile(path.read_text(encoding="utf-8"), str(path), "exec")
        except SyntaxError as exc:
            fail(f"{path.relative_to(ROOT)}: Python syntax error: {exc}")
        checked += 1
    if checked:
        ok(f"{checked} Python files compile")


def check_plymouth_descriptor() -> None:
    descriptor = ROOT / "plymouth" / "linuxium" / "linuxium.plymouth"
    if not descriptor.is_file():
        fail("plymouth/linuxium/linuxium.plymouth missing")
        return
    text = descriptor.read_text(encoding="utf-8")
    image_dir = re.search(r"^ImageDir=(.+)$", text, re.M)
    script_file = re.search(r"^ScriptFile=(.+)$", text, re.M)
    module = re.search(r"^ModuleName=(.+)$", text, re.M)
    if not image_dir or not script_file or not module:
        fail("plymouth descriptor: ImageDir/ScriptFile/ModuleName incomplete")
        return
    if module.group(1).strip() != "script":
        fail(f"plymouth descriptor: unexpected ModuleName {module.group(1).strip()}")
    if not image_dir.group(1).strip().endswith("/linuxium"):
        fail("plymouth descriptor: ImageDir must end with /linuxium")
    if not (ROOT / "plymouth" / "linuxium" / "linuxium.script").is_file():
        fail("plymouth/linuxium/linuxium.script missing")

    script = (ROOT / "plymouth" / "linuxium" / "linuxium.script").read_text(encoding="utf-8")
    for asset in sorted(set(re.findall(r'"([A-Za-z0-9_\-]+\.png)"', script))):
        if not (ROOT / "plymouth" / "linuxium" / asset).is_file():
            fail(f"linuxium.script references missing asset: {asset}")
    ok("plymouth descriptor consistent")


def check_wallpaper_xml() -> None:
    xml_path = ROOT / "config" / "gnome-background-properties" / "linuxium.xml"
    if not xml_path.is_file():
        fail("gnome-background-properties/linuxium.xml missing")
        return
    try:
        tree = ET.parse(xml_path)
    except ET.ParseError as exc:
        fail(f"linuxium.xml: parse error: {exc}")
        return
    wallpapers = tree.getroot().findall("wallpaper")
    if len(wallpapers) < 3:
        fail(f"linuxium.xml declares only {len(wallpapers)} wallpapers")
    for entry in wallpapers:
        filename = entry.findtext("filename") or ""
        name = entry.findtext("name") or ""
        if not name:
            fail("linuxium.xml: wallpaper without <name>")
        basename = Path(filename).name
        if not (ROOT / "assets" / "wallpapers" / basename).is_file():
            fail(f"linuxium.xml references missing asset: {basename}")
    ok(f"wallpaper XML consistent ({len(wallpapers)} wallpapers)")


def main() -> int:
    documents = parse_yaml_files()
    yml_count = len(documents)
    if yml_count == 0:
        fail("no YAML documents found")
    else:
        ok(f"{yml_count} YAML documents parse")

    check_manifest(documents)
    check_workflows(documents)
    check_python_files()
    check_plymouth_descriptor()
    check_wallpaper_xml()

    if FAILURES:
        print(f"validate.py: {FAILURES} failure(s)", file=sys.stderr)
        return 1
    print("    ok: consistency checks")
    return 0


if __name__ == "__main__":
    sys.exit(main())
