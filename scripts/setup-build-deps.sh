#!/usr/bin/env bash
#
# setup-build-deps.sh — install everything needed to build the Linuxium
# ISO on a Debian or Ubuntu host (also used by the GitHub Actions
# build workflows).

set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        SUDO=(sudo)
    else
        echo "error: run as root or install sudo" >&2
        exit 1
    fi
else
    SUDO=()
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Updating package index"
"${SUDO[@]}" apt-get update

echo "==> Installing live-build and ISO tooling"
"${SUDO[@]}" apt-get install -y --no-install-recommends \
    live-build \
    debootstrap \
    python3-yaml \
    rsync \
    file \
    squashfs-tools \
    xorriso \
    dosfstools \
    mtools \
    isolinux \
    syslinux-common \
    grub-common \
    grub-pc-bin \
    grub-efi-amd64-bin \
    cpio

echo "==> Installing validation tooling (best effort)"
"${SUDO[@]}" apt-get install -y --no-install-recommends shellcheck \
    || echo "warning: shellcheck unavailable; validate.sh will skip it"

echo "Done. Next: ./scripts/build-iso.sh"
