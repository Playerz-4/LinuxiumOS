#!/usr/bin/env bash
#
# validate.sh — repository checks run by CI (.github/workflows/ci.yml)
# and available locally via `make validate`:
#
#   1. shell syntax        (bash -n on every shell script)
#   2. shell lint          (shellcheck, when installed)
#   3. YAML well-formed    (every *.yml parses)
#   4. manifest schema     (config/linuxium.yml required keys + values)
#   5. required files      (branding, themes, workflows, installers)
#   6. consistency         (Plymouth descriptor, wallpaper XML,
#                           workflow run: steps point at real scripts,
#                           executable bits)

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILURES=0

fail() {
    echo "  FAIL: $*" >&2
    FAILURES=$((FAILURES + 1))
}

pass() {
    echo "    ok: $*"
}

echo "==> 1/6 Shell syntax (bash -n)"
SYNTAX_LIST=()
while IFS= read -r file; do
    SYNTAX_LIST+=("$file")
done < <(
    find "${ROOT}/scripts" -name '*.sh' -type f | sort
    printf '%s\n' "${ROOT}/live-build/auto/config" "${ROOT}/live-build/auto/build"
    printf '%s\n' "${ROOT}/config/neofetch/neofetch" \
        "${ROOT}/config/neofetch/config.conf"
    find "${ROOT}/live-build/config/hooks" -name '*.hook.chroot' -type f | sort
)
for file in "${SYNTAX_LIST[@]}"; do
    if ! bash -n "$file" 2>/tmp/lint.$$; then
        fail "bash -n $(basename "$file"): $(cat /tmp/lint.$$)"
    fi
done
rm -f /tmp/lint.$$
pass "${#SYNTAX_LIST[@]} scripts parse"

echo "==> 2/6 Shell lint (shellcheck)"
if command -v shellcheck >/dev/null 2>&1; then
    if shellcheck -S warning "${SYNTAX_LIST[@]}"; then
        pass "shellcheck clean (${#SYNTAX_LIST[@]} files)"
    else
        fail "shellcheck reported issues"
    fi
else
    echo "    skip: shellcheck not installed"
fi

echo "==> 3-4/6 YAML parse + manifest schema + consistency (python)"
if ! python3 "${ROOT}/scripts/validate.py" "${ROOT}"; then
    FAILURES=$((FAILURES + 1))
fi

echo "==> 5/6 Required files + boot menus"
REQUIRED_FILES=(
    "assets/mascot/linuxium-mascot-1024.png"
    "assets/wallpapers/linuxium-starry-night.png"
    "assets/wallpapers/linuxium-snowy-forest.png"
    "assets/wallpapers/linuxium-snowball-fight.png"
    "assets/wallpapers/linuxium-night-square.png"
    "assets/wallpapers/linuxium-oak.png"
    "assets/wallpapers/linuxium-autumn-days.png"
    "plymouth/linuxium/linuxium.plymouth"
    "plymouth/linuxium/linuxium.script"
    "plymouth/linuxium/linuxium_logo.png"
    "plymouth/linuxium/progress_dot_off.png"
    "plymouth/linuxium/progress_dot_on.png"
    "plymouth/linuxium/password_field.png"
    "grub/theme/theme.txt"
    "grub/theme/background.png"
    "grub/theme/icons/linuxium.png"
    "grub/theme/icons/gnu-linux.png"
    "grub/theme/icons/gnu.png"
    "grub/theme/icons/os.png"
    "grub/theme/icons/debian.png"
    "grub/theme/selected_item_tl.png"
    "grub/theme/selected_item_t.png"
    "grub/theme/selected_item_tr.png"
    "grub/theme/selected_item_l.png"
    "grub/theme/selected_item_c.png"
    "grub/theme/selected_item_r.png"
    "grub/theme/selected_item_bl.png"
    "grub/theme/selected_item_b.png"
    "grub/theme/selected_item_br.png"
    "config/linuxium.yml"
    "config/os-release"
    "config/dconf/00-linuxium"
    "config/gnome-background-properties/linuxium.xml"
    "config/grub/grub-defaults.cfg"
    "config/neofetch/neofetch"
    "config/neofetch/config.conf"
    "config/neofetch/linuxium.ascii"
    "third_party/neofetch/neofetch"
    "third_party/neofetch/neofetch.1"
    "third_party/neofetch/LICENSE.md"
    "third_party/neofetch/README.md"
    "live-build/auto/config"
    "live-build/auto/build"
    "live-build/config/hooks/0600-linuxium.hook.chroot"
    "live-build/config/bootloaders/grub-pc/config.cfg"
    "live-build/config/bootloaders/grub-pc/theme.cfg"
    "config/calamares/settings.conf"
    "config/calamares/branding/linuxium/branding.desc"
    "config/calamares/modules/packages.conf"
    "config/installer/calamares-install-debian.desktop"
    "config/installer/49-linuxium-live-installer.rules"
    "config/installer/fstab"
    ".github/workflows/ci.yml"
    ".github/workflows/build-iso.yml"
    ".github/workflows/release.yml"
    "Makefile"
    "README.md"
)
for rel in "${REQUIRED_FILES[@]}"; do
    if [ ! -f "${ROOT}/${rel}" ]; then
        fail "missing: ${rel}"
    fi
done
pass "${#REQUIRED_FILES[@]} required files present"

# The installer opens from the desktop only: no boot menu may offer an
# installer entry anymore (regression guard for the removed overrides).
if grep -rqs -e "linuxium-installer" -e "install_start" -e "Install Linuxium" \
    "${ROOT}/live-build/config/bootloaders"; then
    fail "bootloader configs still reference an installer entry"
else
    pass "boot menus carry no installer entry"
fi

echo "==> 6/6 Executable bits"
EXECUTABLES=(
    "scripts/validate.sh"
    "scripts/validate.py"
    "scripts/build-iso.sh"
    "scripts/setup-build-deps.sh"
    "scripts/sync-includes.sh"
    "scripts/install-plymouth-theme.sh"
    "scripts/install-grub-theme.sh"
    "scripts/install-branding.sh"
    "scripts/render-boot-preview.sh"
    "scripts/generate-theme-assets.sh"
    "scripts/generate-neofetch-ascii.sh"
    "config/neofetch/neofetch"
    "third_party/neofetch/neofetch"
    "live-build/auto/config"
    "live-build/auto/build"
    "live-build/config/hooks/0600-linuxium.hook.chroot"
)
for rel in "${EXECUTABLES[@]}"; do
    if [ ! -x "${ROOT}/${rel}" ]; then
        fail "not executable: ${rel}"
    fi
done
pass "${#EXECUTABLES[@]} executables checked"

echo
if [ "${FAILURES}" -gt 0 ]; then
    echo "Validation FAILED with ${FAILURES} error(s)." >&2
    exit 1
fi
echo "All checks passed."
