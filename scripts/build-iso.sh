#!/usr/bin/env bash
#
# build-iso.sh — build the Linuxium live ISO with live-build.
#
#   1. reads config/linuxium.yml (version, distribution, ISO name)
#   2. assembles the live-build image tree (scripts/sync-includes.sh)
#   3. runs `lb config` (live-build/auto/config) and `lb build`
#   4. collects the ISO + sha256 checksum into build/
#
# Usage: ./scripts/build-iso.sh [extra lb config args...]
#        ./scripts/build-iso.sh --distribution forky

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${ROOT}/config/linuxium.yml"
BUILD_DIR="${ROOT}/build"

command -v python3 >/dev/null 2>&1 || {
    echo "error: python3 is required" >&2
    exit 1
}
python3 -c 'import yaml' 2>/dev/null || {
    echo "error: python3-yaml is required (apt-get install python3-yaml)" >&2
    exit 1
}
command -v lb >/dev/null 2>&1 || {
    echo "error: live-build is not installed (run scripts/setup-build-deps.sh)" >&2
    exit 1
}

# Shell assignments from the manifest (capture first so a failure here
# aborts instead of evaluating an empty string under `set -e`).
LINUXIUM_ENV="$(python3 - "$MANIFEST" <<'PY'
import shlex
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as handle:
    manifest = yaml.safe_load(handle)

def emit(name, value):
    print(f"{name}={shlex.quote(str(value))}")

emit("LINUXIUM_NAME", manifest["name"])
emit("LINUXIUM_VERSION", manifest["version"])
emit("LINUXIUM_CODENAME", manifest["codename"])
PY
)"
eval "${LINUXIUM_ENV}"

if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        SUDO=(sudo)
    else
        echo "error: live-build needs root privileges (root or sudo)" >&2
        exit 1
    fi
else
    SUDO=()
fi

echo "==> Building ${LINUXIUM_NAME} ${LINUXIUM_VERSION} (${LINUXIUM_CODENAME})"

echo "==> Syncing branding into the live-build tree"
"${ROOT}/scripts/sync-includes.sh"

echo "==> Configuring live-build"
(
    cd "${ROOT}/live-build"
    "${SUDO[@]}" lb config "$@"
)

echo "==> Building (this takes a while)"
(
    cd "${ROOT}/live-build"
    "${SUDO[@]}" lb build
)

echo "==> Collecting output"
mkdir -p "${BUILD_DIR}"
ISO_NAME="linuxium-${LINUXIUM_VERSION}-amd64.iso"

shopt -s nullglob
ISOS=("${ROOT}"/live-build/*.iso)
shopt -u nullglob
if [ "${#ISOS[@]}" -eq 0 ]; then
    echo "error: no ISO produced in ${ROOT}/live-build" >&2
    exit 1
fi

"${SUDO[@]}" mv -f "${ISOS[0]}" "${BUILD_DIR}/${ISO_NAME}"
if [ "${#SUDO[@]}" -gt 0 ]; then
    "${SUDO[@]}" chown "$(id -u):$(id -g)" "${BUILD_DIR}/${ISO_NAME}" 2>/dev/null \
        || true
fi

(
    cd "${BUILD_DIR}"
    sha256sum "${ISO_NAME}" > "${ISO_NAME}.sha256"
)

echo
echo "Build complete:"
ls -lh "${BUILD_DIR}/${ISO_NAME}" "${BUILD_DIR}/${ISO_NAME}.sha256"
