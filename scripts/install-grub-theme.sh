#!/usr/bin/env bash
#
# install-grub-theme.sh — install the Linuxium GRUB theme (mascot as
# the boot menu logo) onto the running system.
#
# Usage: sudo ./scripts/install-grub-theme.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEME_SRC="${ROOT}/grub/theme"
THEME_DST="/boot/grub/themes/linuxium"
DROPIN="/etc/default/grub.d/99-linuxium.cfg"

[ "$(id -u)" -eq 0 ] || {
    echo "error: this script must run as root (sudo)" >&2
    exit 1
}
[ -f "${THEME_SRC}/theme.txt" ] || {
    echo "error: GRUB theme not found: ${THEME_SRC}/theme.txt" >&2
    exit 1
}

echo "==> Installing theme to ${THEME_DST}"
rm -rf "${THEME_DST}"
mkdir -p "${THEME_DST}/icons"
install -m 0644 "${THEME_SRC}"/*.txt "${THEME_DST}/"
install -m 0644 "${THEME_SRC}"/*.png "${THEME_DST}/"
install -m 0644 "${THEME_SRC}"/icons/*.png "${THEME_DST}/icons/"

echo "==> Writing ${DROPIN}"
install -D -m 0644 "${ROOT}/config/grub/grub-defaults.cfg" "${DROPIN}"

echo "==> Regenerating grub.cfg"
if command -v update-grub >/dev/null 2>&1; then
    update-grub
elif command -v grub-mkconfig >/dev/null 2>&1; then
    grub-mkconfig -o /boot/grub/grub.cfg
else
    echo "warning: update-grub/grub-mkconfig not found; regenerate manually" >&2
fi

echo "Done. Reboot to see the Linuxium boot menu."
