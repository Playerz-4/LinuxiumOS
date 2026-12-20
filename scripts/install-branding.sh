#!/usr/bin/env bash
#
# install-branding.sh — apply Linuxium OS identity to the running
# system: /etc/os-release, wallpapers, GNOME defaults (dconf), the
# mascot icon. Plymouth and GRUB themes have their own scripts.
#
# Usage: sudo ./scripts/install-branding.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

[ "$(id -u)" -eq 0 ] || {
    echo "error: this script must run as root (sudo)" >&2
    exit 1
}

echo "==> Installing os-release"
if [ -L /etc/os-release ]; then
    # Debian keeps /etc/os-release as a symlink into /usr/lib — write
    # through it so both paths stay consistent.
    install -m 0644 "${ROOT}/config/os-release" \
        "$(readlink -f /etc/os-release)"
else
    [ -f /etc/os-release ] && cp -a /etc/os-release /etc/os-release.bak
    install -m 0644 "${ROOT}/config/os-release" /etc/os-release
fi

echo "==> Installing wallpapers to /usr/share/backgrounds/linuxium"
mkdir -p /usr/share/backgrounds/linuxium
install -m 0644 "${ROOT}"/assets/wallpapers/*.png \
    /usr/share/backgrounds/linuxium/

echo "==> Registering wallpapers with GNOME"
mkdir -p /usr/share/gnome-background-properties
install -m 0644 "${ROOT}/config/gnome-background-properties/linuxium.xml" \
    /usr/share/gnome-background-properties/linuxium.xml

echo "==> Installing mascot icon"
install -D -m 0644 "${ROOT}/assets/mascot/linuxium-mascot-1024.png" \
    /usr/share/pixmaps/linuxium.png

echo "==> Installing neofetch with the Lynx logo"
install -D -m 0755 "${ROOT}/third_party/neofetch/neofetch" \
    /usr/libexec/neofetch/neofetch
install -D -m 0755 "${ROOT}/config/neofetch/neofetch" /usr/bin/neofetch
install -D -m 0644 "${ROOT}/config/neofetch/config.conf" \
    /etc/neofetch/config.conf
install -D -m 0644 "${ROOT}/config/neofetch/linuxium.ascii" \
    /usr/share/neofetch/linuxium.ascii
install -D -m 0644 "${ROOT}/third_party/neofetch/neofetch.1" \
    /usr/share/man/man1/neofetch.1

echo "==> Installing GNOME system defaults (dconf)"
mkdir -p /etc/dconf/db/local.d
install -m 0644 "${ROOT}/config/dconf/00-linuxium" \
    /etc/dconf/db/local.d/00-linuxium
if command -v dconf >/dev/null 2>&1; then
    dconf update
else
    echo "warning: dconf not found; run 'dconf update' after installing it" >&2
fi

# If invoked via sudo, refresh the calling user's session settings too.
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
    echo "==> Applying wallpaper for ${SUDO_USER}"
    WALLPAPER_URI="file:///usr/share/backgrounds/linuxium/linuxium-starry-night.png"
    sudo -u "${SUDO_USER}" dbus-launch gsettings set \
        org.gnome.desktop.background picture-uri "${WALLPAPER_URI}" \
        2>/dev/null || true
fi

echo "Done. Branding installed."
