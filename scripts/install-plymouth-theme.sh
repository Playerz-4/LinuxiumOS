#!/usr/bin/env bash
#
# install-plymouth-theme.sh — install the Linuxium boot splash onto the
# running system (any Debian/Ubuntu-family host with Plymouth).
#
# The splash is the Ubuntu-style screen: night-navy background, the
# Linuxium penguin mascot logo, and five progress dots below it.
#
# Usage: sudo ./scripts/install-plymouth-theme.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEME_SRC="${ROOT}/plymouth/linuxium"
THEME_DST="/usr/share/plymouth/themes/linuxium"

[ "$(id -u)" -eq 0 ] || {
    echo "error: this script must run as root (sudo)" >&2
    exit 1
}
[ -d "${THEME_SRC}" ] || {
    echo "error: theme source not found: ${THEME_SRC}" >&2
    exit 1
}
command -v update-initramfs >/dev/null 2>&1 || {
    echo "error: update-initramfs not found — is this a Debian-based system?" >&2
    exit 1
}

# set_theme_conf — point /etc/plymouth/plymouthd.conf at the theme,
# preserving the rest of the file.
set_theme_conf() {
    local conf="/etc/plymouth/plymouthd.conf"
    mkdir -p /etc/plymouth
    if [ ! -f "${conf}" ]; then
        printf '[Daemon]\nTheme=linuxium\n' > "${conf}"
    elif grep -q '^Theme=' "${conf}"; then
        sed -i 's/^Theme=.*/Theme=linuxium/' "${conf}"
    elif grep -q '^\[Daemon\]' "${conf}"; then
        sed -i '/^\[Daemon\]/a Theme=linuxium' "${conf}"
    else
        printf '[Daemon]\nTheme=linuxium\n' >> "${conf}"
    fi
}

echo "==> Installing theme to ${THEME_DST}"
rm -rf "${THEME_DST}"
mkdir -p "${THEME_DST}"
install -m 0644 "${THEME_SRC}"/* "${THEME_DST}/"

echo "==> Selecting Linuxium as the default splash"
if command -v plymouth-set-default-theme >/dev/null 2>&1 \
    && plymouth-set-default-theme -R linuxium; then
    echo "    selected via plymouth-set-default-theme (initramfs rebuilt)"
else
    echo "    selecting manually via /etc/plymouth/plymouthd.conf" >&2
    set_theme_conf
    update-initramfs -u
fi

echo "Done. Reboot to see the Linuxium boot splash."
