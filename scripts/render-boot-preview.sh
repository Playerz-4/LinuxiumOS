#!/usr/bin/env bash
#
# render-boot-preview.sh — render a static mock of the Linuxium boot
# splash (Plymouth) screen to a PNG, using the same layout maths as
# plymouth/linuxium/linuxium.script. Used by CI and for README docs.
#
# Usage: ./scripts/render-boot-preview.sh [output.png]

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-${ROOT}/docs/boot-preview.png}"

MASCOT="${ROOT}/assets/mascot/linuxium-mascot-1024.png"
BG_TOP="#0d1f45"
BG_BOTTOM="#051029"
ACCENT="#1f5cff"

command -v convert >/dev/null 2>&1 || {
    echo "error: ImageMagick 'convert' is required" >&2
    exit 1
}

# Layout mirrors linuxium.script:
#   logo:   360x360, bottom edge at screen centre
#   dots:   24px canvases, 1.1x pitch, row top at centre + logo.height/4
W=1920
H=1080
LOGO=360
DOT=24
PITCH_AWK="26.4"                       # 24 * 1.1
LOGO_Y=$(( H / 2 - LOGO ))             # 180
DOTS_Y=$(awk "BEGIN { printf \"%d\", ${H}/2 + ${LOGO}/4 }")   # 630
X0=$(awk "BEGIN { printf \"%d\", ${W}/2 - ${DOT}*5/2 }")      # 900
LIT=(0 1)                              # moment frozen into the preview

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Background gradient (top -> bottom, like Window.SetBackgroundTop/BottomColor)
convert -size "${W}x${H}" "gradient:${BG_TOP}-${BG_BOTTOM}" "${TMP}/bg.png"

# Mascot logo: bottom edge at the vertical centre
convert "${TMP}/bg.png" \
    \( "$MASCOT" -resize "${LOGO}x${LOGO}" \) \
    -geometry "+$(( (W - LOGO) / 2 ))+${LOGO_Y}" -composite "${TMP}/stage.png"

# Progress dots: white "off" dots with accent "on" dots layered on top
for i in 0 1 2 3 4; do
    cx=$(awk "BEGIN { printf \"%d\", ${X0} + ${i}*${PITCH_AWK} + ${DOT}/2 }")
    cy=$(( DOTS_Y + DOT / 2 ))
    convert "${TMP}/stage.png" -fill '#ffffff' \
        -draw "circle ${cx},${cy} ${cx},$(( cy - 5 ))" "${TMP}/stage2.png"
    mv "${TMP}/stage2.png" "${TMP}/stage.png"
done
for i in "${LIT[@]}"; do
    cx=$(awk "BEGIN { printf \"%d\", ${X0} + ${i}*${PITCH_AWK} + ${DOT}/2 }")
    cy=$(( DOTS_Y + DOT / 2 ))
    convert "${TMP}/stage.png" -fill "${ACCENT}" \
        -draw "circle ${cx},${cy} ${cx},$(( cy - 5 ))" "${TMP}/stage2.png"
    mv "${TMP}/stage2.png" "${TMP}/stage.png"
done

mkdir -p "$(dirname "$OUT")"
mv "${TMP}/stage.png" "$OUT"
echo "Boot screen preview written to ${OUT}"
