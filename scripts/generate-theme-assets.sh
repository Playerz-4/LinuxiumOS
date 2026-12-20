#!/usr/bin/env bash
#
# generate-theme-assets.sh — regenerate the Linuxium boot/branding images
# from the single mascot source asset using ImageMagick.
#
# Produces:
#   plymouth/linuxium/linuxium_logo.png      (splash logo, 360x360)
#   plymouth/linuxium/progress_dot_off.png   (unlit progress dot, white)
#   plymouth/linuxium/progress_dot_on.png    (lit progress dot, accent blue)
#   grub/theme/background.png                (1920x1080 GRUB background)
#   grub/theme/icons/*.png                   (48x48 entry icons)
#   grub/theme/selected_item_*.png           (9-slice menu highlight)
#
# All outputs are committed to git; re-run this script only when the
# mascot artwork or the palette changes.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MASCOT="${ROOT}/assets/mascot/linuxium-mascot-1024.png"
OUT_PLYMOUTH="${ROOT}/plymouth/linuxium"
OUT_GRUB="${ROOT}/grub/theme"

# Brand palette (must match config/linuxium.yml and the Plymouth script)
BG_TOP="#0d1f45"
BG_BOTTOM="#051029"
ACCENT="#1f5cff"

command -v convert >/dev/null 2>&1 || {
    echo "error: ImageMagick 'convert' is required" >&2
    exit 1
}
[ -f "$MASCOT" ] || {
    echo "error: mascot asset not found: $MASCOT" >&2
    exit 1
}

mkdir -p "$OUT_PLYMOUTH" "$OUT_GRUB/icons" "$OUT_GRUB/selected_slices"

echo "==> Plymouth splash logo (360x360)"
convert "$MASCOT" -resize 360x360 -extent 360x360 \
    "${OUT_PLYMOUTH}/linuxium_logo.png"

echo "==> Plymouth progress dots (24x24, 10px circle)"
# Off state: white dot, like Ubuntu's ubuntu-logo theme.
convert -size 24x24 xc:none -fill '#ffffff' \
    -draw "circle 12,12 12,7" \
    "${OUT_PLYMOUTH}/progress_dot_off.png"
# On state: Linuxium accent blue dot drawn over the off dot.
convert -size 24x24 xc:none -fill "${ACCENT}" \
    -draw "circle 12,12 12,7" \
    "${OUT_PLYMOUTH}/progress_dot_on.png"

echo "==> GRUB background (1920x1080)"
convert -size 1920x1080 "gradient:${BG_TOP}-${BG_BOTTOM}" /tmp/linuxium-bg.$$.$$.png
convert /tmp/linuxium-bg.$$.$$.png \
    \( "$MASCOT" -resize 360x360 \) -geometry +780+170 -composite \
    "${OUT_GRUB}/background.png"
rm -f /tmp/linuxium-bg.$$.$$.png

echo "==> GRUB icons (48x48)"
convert "$MASCOT" -resize 48x48 /tmp/linuxium-icon.$$.$$.png
for icon in linuxium gnu-linux gnu os debian; do
    cp /tmp/linuxium-icon.$$.$$.png "${OUT_GRUB}/icons/${icon}.png"
done
rm -f /tmp/linuxium-icon.$$.$$.png

echo "==> GRUB 9-slice selection highlight"
# Rounded translucent accent bar; split into the nine tiles GRUB expects.
convert -size 64x36 xc:none -fill "${ACCENT}" \
    -draw "roundrectangle 1,1,62,34 10,10" /tmp/linuxium-sel.$$.$$.png
convert /tmp/linuxium-sel.$$.$$.png -channel A -evaluate multiply 0.55 +channel \
    /tmp/linuxium-sela.$$.$$.png
declare -a NAMES=(tl t tr l c r bl b br)
declare -a GEOS=("12x12+0+0" "40x12+12+0" "12x12+52+0" \
                 "12x12+0+12" "40x12+12+12" "12x12+52+12" \
                 "12x12+0+24" "40x12+12+24" "12x12+52+24")
for i in "${!NAMES[@]}"; do
    convert /tmp/linuxium-sela.$$.$$.png -crop "${GEOS[$i]}" +repage \
        "${OUT_GRUB}/selected_item_${NAMES[$i]}.png"
done
rm -f /tmp/linuxium-sel.$$.$$.png /tmp/linuxium-sela.$$.$$.png

echo "Done. Theme assets regenerated."
