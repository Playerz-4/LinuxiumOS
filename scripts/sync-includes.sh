#!/usr/bin/env bash
#
# sync-includes.sh — assemble the live-build image tree from the single
# sources of truth in this repository:
#
#   config/linuxium.yml (packages)          -> live-build/config/package-lists/
#   config/*                                -> live-build/config/includes.chroot/
#   plymouth/, grub/theme/, assets/         -> live-build/config/includes.chroot/
#
# The generated directories (includes.chroot, package-lists/linuxium*)
# are gitignored; always run scripts/build-iso.sh (which calls this
# script) before invoking lb directly.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${ROOT}/config/linuxium.yml"
INCLUDES="${ROOT}/live-build/config/includes.chroot"
PKGLIST="${ROOT}/live-build/config/package-lists/linuxium.list.chroot"

command -v python3 >/dev/null 2>&1 || {
    echo "error: python3 is required to read ${MANIFEST}" >&2
    exit 1
}

echo "==> Reading ${MANIFEST}"
PACKAGES="$(python3 - "$MANIFEST" <<'PY'
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as handle:
    manifest = yaml.safe_load(handle)

packages = manifest.get("packages", {}).get("gnome", [])
if not packages:
    sys.exit("error: packages.gnome is empty in the manifest")
for package in packages:
    print(package)
PY
)"

echo "==> Resetting live-build image tree"
rm -rf "${INCLUDES}"
mkdir -p \
    "${INCLUDES}/etc/dconf/db/local.d" \
    "${INCLUDES}/etc/default/grub.d" \
    "${INCLUDES}/usr/lib" \
    "${INCLUDES}/usr/share/backgrounds/linuxium" \
    "${INCLUDES}/usr/share/gnome-background-properties" \
    "${INCLUDES}/usr/share/pixmaps" \
    "${INCLUDES}/usr/share/plymouth/themes/linuxium" \
    "${INCLUDES}/boot/grub/themes/linuxium" \
    "$(dirname "${PKGLIST}")"

echo "==> Copying OS identity and GNOME defaults"
install -m 0644 "${ROOT}/config/os-release" "${INCLUDES}/usr/lib/os-release"
# Debian's bootstrap image carries its own /etc/os-release as a regular
# file, and GNOME reads /etc first — ship ours there too unless it is
# already the usual symlink into /usr/lib.
if [ ! -L "${INCLUDES}/etc/os-release" ]; then
    install -m 0644 "${ROOT}/config/os-release" "${INCLUDES}/etc/os-release"
fi
install -m 0644 "${ROOT}/config/dconf/00-linuxium" \
    "${INCLUDES}/etc/dconf/db/local.d/00-linuxium"
install -m 0644 "${ROOT}/config/gnome-background-properties/linuxium.xml" \
    "${INCLUDES}/usr/share/gnome-background-properties/linuxium.xml"
install -m 0644 "${ROOT}/config/grub/grub-defaults.cfg" \
    "${INCLUDES}/etc/default/grub.d/99-linuxium.cfg"

echo "==> Installing neofetch with the Lynx logo"
install -D -m 0755 "${ROOT}/third_party/neofetch/neofetch" \
    "${INCLUDES}/usr/libexec/neofetch/neofetch"
install -D -m 0755 "${ROOT}/config/neofetch/neofetch" \
    "${INCLUDES}/usr/bin/neofetch"
install -D -m 0644 "${ROOT}/config/neofetch/config.conf" \
    "${INCLUDES}/etc/neofetch/config.conf"
install -D -m 0644 "${ROOT}/config/neofetch/linuxium.ascii" \
    "${INCLUDES}/usr/share/neofetch/linuxium.ascii"
install -D -m 0644 "${ROOT}/third_party/neofetch/neofetch.1" \
    "${INCLUDES}/usr/share/man/man1/neofetch.1"

echo "==> Installing the Calamares installer (Linuxium branding)"
# Overlays on top of calamares + calamares-settings-debian (installed from
# the manifest's package list): settings, branding, and the desktop app
# launcher. The boot menus no longer offer an installer entry — the
# installer opens from the app grid only.
install -D -m 0644 "${ROOT}/config/calamares/settings.conf" \
    "${INCLUDES}/etc/calamares/settings.conf"
install -D -m 0644 "${ROOT}/config/calamares/branding/linuxium/branding.desc" \
    "${INCLUDES}/etc/calamares/branding/linuxium/branding.desc"
install -D -m 0644 "${ROOT}/assets/mascot/linuxium-mascot-1024.png" \
    "${INCLUDES}/etc/calamares/branding/linuxium/linuxium.png"
install -D -m 0644 "${ROOT}/config/calamares/modules/packages.conf" \
    "${INCLUDES}/etc/calamares/modules/packages.conf"
# Overrides Debian's "Install Debian" application launcher; the Exec line
# points at Debian's wrapper, which handles the live fstab dance, Xwayland
# access and pkexec escalation.
install -D -m 0644 "${ROOT}/config/installer/calamares-install-debian.desktop" \
    "${INCLUDES}/usr/share/applications/calamares-install-debian.desktop"
# The wrapper escalates with pkexec; the live user has no password yet,
# so allow passwordless Calamares for that user's local sessions only.
install -D -m 0644 "${ROOT}/config/installer/49-linuxium-live-installer.rules" \
    "${INCLUDES}/etc/polkit-1/rules.d/49-linuxium-live-installer.rules"
# Clean, comment-only fstab (see the file's header for why).
install -D -m 0644 "${ROOT}/config/installer/fstab" "${INCLUDES}/etc/fstab"

echo "==> Copying wallpapers"
install -m 0644 "${ROOT}"/assets/wallpapers/*.png \
    "${INCLUDES}/usr/share/backgrounds/linuxium/"

echo "==> Copying mascot (icon + pixmaps)"
install -m 0644 "${ROOT}/assets/mascot/linuxium-mascot-1024.png" \
    "${INCLUDES}/usr/share/pixmaps/linuxium.png"
# os-release LOGO=linuxium-mascot resolves to this icon name.
install -m 0644 "${ROOT}/assets/mascot/linuxium-mascot-1024.png" \
    "${INCLUDES}/usr/share/pixmaps/linuxium-mascot.png"

echo "==> Branding the GNOME Settings About logo"
# gnome-control-center is compiled with -Ddistributor_logo pointing at
# this exact file (Debian's debian/rules), so overwriting it is what
# makes Settings -> About show the Lynx mascot instead of Debian's swirl.
EMBLEM_DIR="${INCLUDES}/usr/share/icons/vendor/scalable/emblems"
mkdir -p "${EMBLEM_DIR}"
MASCOT_B64="$(base64 -w0 "${ROOT}/assets/mascot/linuxium-mascot-1024.png")"
cat > "${EMBLEM_DIR}/emblem-vendor.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="512" height="512" viewBox="0 0 1024 1024"><image width="1024" height="1024" xlink:href="data:image/png;base64,${MASCOT_B64}"/></svg>
EOF

echo "==> Copying Plymouth theme"
install -m 0644 "${ROOT}"/plymouth/linuxium/* \
    "${INCLUDES}/usr/share/plymouth/themes/linuxium/"
# Pin the Plymouth daemon to our theme inside the image itself; the
# chroot hook then rebuilds the initramfs so the splash actually boots.
install -d "${INCLUDES}/etc/plymouth"
printf '[Daemon]\nTheme=linuxium\n' > "${INCLUDES}/etc/plymouth/plymouthd.conf"

echo "==> Copying GRUB theme"
mkdir -p "${INCLUDES}/boot/grub/themes/linuxium/icons"
install -m 0644 "${ROOT}"/grub/theme/*.txt "${INCLUDES}/boot/grub/themes/linuxium/"
install -m 0644 "${ROOT}"/grub/theme/*.png "${INCLUDES}/boot/grub/themes/linuxium/"
install -m 0644 "${ROOT}"/grub/theme/icons/*.png \
    "${INCLUDES}/boot/grub/themes/linuxium/icons/"
for slice in "${ROOT}"/grub/theme/selected_item_*.png; do
    [ -e "$slice" ] || continue
    install -m 0644 "$slice" "${INCLUDES}/boot/grub/themes/linuxium/"
done

echo "==> Staging the GRUB ISO theme"
# The ISO's grub-pc/theme.cfg loads this copy from /boot/grub/linuxium/;
# generated from grub/theme/ on every sync and gitignored.
ISO_THEME="${ROOT}/live-build/config/bootloaders/grub-pc/linuxium"
rm -rf "${ISO_THEME}"
mkdir -p "${ISO_THEME}"
cp -a "${ROOT}/grub/theme/." "${ISO_THEME}/"

echo "==> Writing package list from manifest"
{
    echo "# Generated by scripts/sync-includes.sh from config/linuxium.yml"
    echo "# Do not edit by hand; edit packages.gnome in the manifest instead."
    printf '%s\n' "${PACKAGES}"
} > "${PKGLIST}"

echo "==> Image tree ready:"
echo "    ${INCLUDES}"
echo "    ${PKGLIST}"
