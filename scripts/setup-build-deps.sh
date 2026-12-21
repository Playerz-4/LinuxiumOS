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
    curl \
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

# The build needs a live-build that understands live-build/auto/config's
# options (--image-name, --debian-installer none) and the modern
# config/bootloaders merge semantics. Ubuntu still ships the ancient
# 3.0~a57, so if the installed copy is too old, install Debian's current
# build straight from the package pool over HTTPS (apt resolves its
# dependencies against the host's own repositories).
LB_HELP="$(lb config --help 2>&1 || true)"
if ! grep -q -- '--image-name' <<<"${LB_HELP}" \
    || ! grep -q -- 'businesscard|live|none' <<<"${LB_HELP}"; then
    echo "==> Installed live-build is too old; installing Debian's"
    LB_POOL="https://deb.debian.org/debian/pool/main/l/live-build/"
    LB_DEB="$(curl -fsSL "${LB_POOL}" \
        | grep -oE 'live-build_[0-9][^"<]*_all\.deb' | sort -Vu | tail -n1 || true)"
    if [ -z "${LB_DEB}" ]; then
        echo "error: could not determine Debian's live-build package" >&2
        exit 1
    fi
    echo "    downloading ${LB_DEB}"
    curl -fsSL -o /tmp/live-build.deb "${LB_POOL}${LB_DEB}"
    "${SUDO[@]}" apt-get install -y /tmp/live-build.deb

    LB_HELP="$(lb config --help 2>&1 || true)"
    if ! grep -q -- '--image-name' <<<"${LB_HELP}"; then
        echo "error: live-build is still too old for this build" >&2
        echo "       (need --image-name and --debian-installer none;" >&2
        echo "        build on Debian, or use the GitHub Actions build)" >&2
        exit 1
    fi
fi

# live-build runs debootstrap with --force-check-gpg (LB_APT_SECURE=true
# by default), which requires /usr/share/keyrings/debian-archive-keyring.gpg
# on the host, holding the current Debian archive keys. Ubuntu does not
# ship that file, so debootstrap aborts with
# "Keyring-based check was requested; aborting accordingly".
# Install Debian's current keyring package straight from the pool.
if [ ! -e /usr/share/keyrings/debian-archive-keyring.gpg ]; then
    echo "==> Installing Debian's archive keyring (required by debootstrap)"
    DAR_POOL="https://deb.debian.org/debian/pool/main/d/debian-archive-keyring/"
    DAR_DEB="$(curl -fsSL "${DAR_POOL}" \
        | grep -oE 'debian-archive-keyring_[0-9][^"<]*_all\.deb' | sort -Vu | tail -n1 || true)"
    if [ -z "${DAR_DEB}" ]; then
        echo "error: could not determine Debian's archive keyring package" >&2
        exit 1
    fi
    echo "    downloading ${DAR_DEB}"
    curl -fsSL -o /tmp/debian-archive-keyring.deb "${DAR_POOL}${DAR_DEB}"
    "${SUDO[@]}" apt-get install -y --allow-downgrades /tmp/debian-archive-keyring.deb

    if [ ! -e /usr/share/keyrings/debian-archive-keyring.gpg ]; then
        echo "error: ${DAR_DEB} did not provide" >&2
        echo "       /usr/share/keyrings/debian-archive-keyring.gpg" >&2
        exit 1
    fi
fi

echo "==> Installing validation tooling (best effort)"
"${SUDO[@]}" apt-get install -y --no-install-recommends shellcheck \
    || echo "warning: shellcheck unavailable; validate.sh will skip it"

echo "Done. Next: ./scripts/build-iso.sh"
