#!/usr/bin/env bash
#
# generate-neofetch-ascii.sh — render the mascot into the neofetch
# ASCII logo: config/neofetch/linuxium.ascii
#
# The art uses neofetch's ${c1}/${c2}/${c3} colour slots. Their
# values come from ascii_colors in config/neofetch/config.conf and
# must be the xterm-256 indices nearest to the mascot's colours:
#
#   ${c1}  navy body       #14459E -> 25
#   ${c2}  blue beak/feet  #1F5CFE -> 27
#   ${c3}  white belly     #FFFFFF -> 231
#
# If the mascot artwork changes, re-run this script AND re-check the
# three indices (nearest xterm-256 colour to each dominant colour).
#
# All outputs are committed to git; re-run only when the artwork
# changes. Requires ImageMagick (convert).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MASCOT="${ROOT}/assets/mascot/linuxium-mascot-1024.png"
OUT="${ROOT}/config/neofetch/linuxium.ascii"
COLS=40
ROWS=20

command -v convert >/dev/null 2>&1 || {
    echo "error: ImageMagick 'convert' is required" >&2
    exit 1
}

pixels="$(mktemp)"
trap 'rm -f "${pixels}"' EXIT

# One pixel per character cell; RGBA text dump (the hex colour is
# taken from field 3, "#RRGGBBAA", which works on ImageMagick 6/7).
convert "${MASCOT}" -resize "${COLS}x${ROWS}!" "txt:-" > "${pixels}"

awk -v cols="${COLS}" -v rows="${ROWS}" -v out="${OUT}" '
function h2d(s,   i, c, v, n) {
    n = 0
    s = tolower(s)
    for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        v = index("0123456789abcdef", c) - 1
        if (v < 0) return -1
        n = n * 16 + v
    }
    return n
}
function lum(c,   p) {
    split(c, p, ",")
    return 0.299 * p[1] + 0.587 * p[2] + 0.114 * p[3]
}
/^#/ { next }
{
    split($1, coord, ",")
    x = coord[1] + 0
    y = coord[2] + 0
    hex = $3
    sub(/^#/, "", hex)
    if (length(hex) == 6) hex = hex "FF"
    else if (length(hex) != 8) next
    if (h2d(substr(hex, 7, 2)) < 128) next    # transparent
    key = h2d(substr(hex, 1, 2)) "," h2d(substr(hex, 3, 2)) "," h2d(substr(hex, 5, 2))
    px[x "," y] = key
    cnt[key]++
}
END {
    # Three dominant opaque colours (navy body, white belly, blue
    # beak/feet — anti-aliased edge blends are far too rare to win).
    for (i = 1; i <= 3; i++) {
        best = -1; bk = ""
        for (k in cnt) if (cnt[k] > best) { best = cnt[k]; bk = k }
        if (bk == "") break
        dom[i] = bk
        delete cnt[bk]
    }
    if (dom[3] == "") { print "generate-neofetch-ascii: fewer than 3 colours" > "/dev/stderr"; exit 1 }

    # Rank by luminance: dimmest = c1 (navy), middle = c2 (blue),
    # brightest = c3 (white).
    for (i = 1; i <= 3; i++) lm[i] = lum(dom[i])
    for (i = 1; i <= 3; i++)
        for (j = i + 1; j <= 3; j++)
            if (lm[j] < lm[i]) {
                t = lm[i]; lm[i] = lm[j]; lm[j] = t
                t = dom[i]; dom[i] = dom[j]; dom[j] = t
            }

    # Classify every opaque pixel to its nearest dominant colour and
    # track the ink bounding box (mascot canvas padding is trimmed).
    for (k in px) {
        split(k, p, ",")
        split(px[k], c, ",")
        best = -1; slot = 0
        for (i = 1; i <= 3; i++) {
            split(dom[i], d, ",")
            dist = (c[1] - d[1]) ^ 2 + (c[2] - d[2]) ^ 2 + (c[3] - d[3]) ^ 2
            if (best < 0 || dist < best) { best = dist; slot = i }
        }
        cls[k] = slot
        x = p[1] + 0; y = p[2] + 0
        if (!n++) { x0 = x1 = x; y0 = y1 = y }
        if (x < x0) x0 = x
        if (x > x1) x1 = x
        if (y < y0) y0 = y
        if (y > y1) y1 = y
    }

    # Emit run-length colour tokens: a ${cN} before each colour run.
    # (No comment lines: neofetch prints this file verbatim.)
    for (y = y0; y <= y1; y++) {
        line = ""; prev = 0
        for (x = x0; x <= x1; x++) {
            k = x "," y
            if (!(k in cls)) { line = line " "; prev = 0; continue }
            s = cls[k]
            if (s != prev) { line = line "${c" s "}"; prev = s }
            line = line "█"
        }
        total = total line "\n"
    }
    printf "%s", total > out
}
' "${pixels}"

echo "wrote ${OUT}"
