#!/bin/sh
# Generates the synthetic test PDFs used by the app and by the unit tests.
# Requires Ghostscript (`brew install ghostscript`).
# Usage: TestFiles/generate.sh   (from any directory)
set -eu

DIR="$(cd "$(dirname "$0")" && pwd)"
GS="${GS:-$(command -v gs || echo /opt/homebrew/bin/gs)}"
SRC="$DIR/src"
OUT="$DIR"

mkdir -p "$SRC"

# ---------------------------------------------------------------------------
# Shared CMYK artwork (PostScript procedure "artwork").
# A4-ish page 400x300 pt. Coloured blocks + a gradient + text.
# ---------------------------------------------------------------------------
cat > "$SRC/artwork.ps" <<'EOF'
/artwork {
  % background light yellow over whole page
  0 0 0.25 0 setcmykcolor 0 0 400 300 rectfill
  % cyan block
  1 0 0 0 setcmykcolor 40 40 150 110 rectfill
  % magenta block
  0 1 0 0 setcmykcolor 210 40 150 110 rectfill
  % rich black block
  0.6 0.4 0.4 1 setcmykcolor 40 160 150 100 rectfill
  % horizontal gradient in K
  0 1 149 {
    /i exch def
    0 0 0 i 149 div setcmykcolor
    210 i add 160 1 100 rectfill
  } for
  % text
  0 0 0 1 setcmykcolor
  /Helvetica-Bold findfont 18 scalefont setfont
  50 270 moveto (Lastre test) show
} bind def

% Spot colour space "Fustella" (alternate: 100% magenta-ish red)
/fustellaCS [/Separation (Fustella) /DeviceCMYK { dup 0 mul exch dup 1 mul exch dup 1 mul exch 0 mul }] def

% Die line: rounded box + crease line, 3pt stroke, plus a filled spot patch
/dieline {
  fustellaCS setcolorspace 1 setcolor
  3 setlinewidth
  newpath 20 20 moveto 380 20 lineto 380 280 lineto 20 280 lineto closepath stroke
  newpath 200 20 moveto 200 280 lineto stroke
  % filled patch partially over cyan and magenta blocks
  150 70 100 50 rectfill
} bind def
EOF

write_page_setup() {
  printf '%%!PS-Adobe-3.0\n%%%%BoundingBox: 0 0 400 300\n<< /PageSize [400 300] >> setpagedevice\n'
}

# 1. Fustella in overprint --------------------------------------------------
{
  write_page_setup
  cat "$SRC/artwork.ps"
  printf 'artwork\ntrue setoverprint\ndieline\nshowpage\n'
} > "$SRC/fustella_overprint.ps"

# 2. Fustella in knockout ---------------------------------------------------
{
  write_page_setup
  cat "$SRC/artwork.ps"
  printf 'artwork\nfalse setoverprint\ndieline\nshowpage\n'
} > "$SRC/fustella_knockout.ps"

# 3. Two spot colours + process -------------------------------------------
{
  write_page_setup
  cat "$SRC/artwork.ps"
  cat <<'EOF'
artwork
/spotRedCS [/Separation (Spot Rosso) /DeviceCMYK { dup 0 mul exch dup 0.91 mul exch dup 0.76 mul exch 0 mul }] def
/varnishCS [/Separation (Vernice) /DeviceCMYK { dup 0.2 mul exch dup 0 mul exch dup 0 mul exch 0 mul }] def
% Spot Rosso circle (knockout)
false setoverprint
spotRedCS setcolorspace 1 setcolor
newpath 300 220 50 0 360 arc fill
% Spot Rosso 50% tint square
spotRedCS setcolorspace 0.5 setcolor
60 60 60 60 rectfill
% Varnish over everything (overprint)
true setoverprint
varnishCS setcolorspace 1 setcolor
30 30 340 240 rectfill
showpage
EOF
} > "$SRC/two_spots.ps"

# 4. Multipage document -----------------------------------------------------
{
  printf '%%!PS-Adobe-3.0\n<< /PageSize [300 400] >> setpagedevice\n'
  printf '/Helvetica-Bold findfont 72 scalefont setfont\n'
  for n in 1 2 3 4 5 6 7; do
    c=$(echo "scale=2; $n / 8" | bc)
    printf '%s 0 %s 0 setcmykcolor 0 0 300 400 rectfill\n' "$c" "0.3"
    printf '0 0 0 1 setcmykcolor 110 170 moveto (%s) show\n' "$n"
    printf '/Helvetica findfont 14 scalefont setfont 20 30 moveto (Pagina %s di 7 - testo ricercabile) show\n' "$n"
    printf '/Helvetica-Bold findfont 72 scalefont setfont\nshowpage\n'
  done
} > "$SRC/multipage.ps"

for name in fustella_overprint fustella_knockout two_spots multipage; do
  "$GS" -q -dNOPAUSE -dBATCH -dSAFER -sDEVICE=pdfwrite \
        -dCompatibilityLevel=1.6 -dAutoRotatePages=/None \
        -sOutputFile="$OUT/$name.pdf" "$SRC/$name.ps"
  echo "generated $OUT/$name.pdf"
done
