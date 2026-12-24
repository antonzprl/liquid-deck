#!/bin/zsh
# Makes docs/demo.webp, the moving picture at the top of the README: films the window on two simulated decks (tests/film/), cuts to the deck, puts both together.
#   tools/clip.sh [OUT.webp]      needs ffmpeg, cwebp and webpmux (brew install ffmpeg webp). Not a GIF: its 256 colors ruin the glass
set -e
cd "${0:A:h}/.."      # NEO_FILMED=1: only the last films again, without filming
OUT=${1:-docs/demo.webp} D=$(mktemp -d); trap 'rm -rf $D' EXIT
[[ -n $NEO_FILMED ]] || for m in neo plus; do      # one after the other, or frames go missing
  F=.test/film-$m; mkdir -p $F; rm -f $F/focus-minutes.txt; cp tests/film/$m.json $F/layout${${m#neo}:+-$m}.json
  # the volume of the Mac is a made-up 50 %: 8 seconds until it is said keeps it from taking back what the film turns
  NEO_BOARD=$m NEO_ZOOM=2 NEO_CLOCK=9:41 NEO_VOLUME_MS=8000 caffeinate -d ./neo try film-$m < tests/film/$m.txt | grep FILM
done
A=.test/film-neo/neo.mov B=.test/film-plus/plus.mov
ffmpeg -v error -i $A -i $B -filter_complex "
[0]fps=20,crop=1356:1112:510:148,settb=AVTB[a];[1]fps=20,crop=1356:1112:510:190,settb=AVTB[b];
[a][b]xfade=duration=0.4:offset=$(( $(ffprobe -v error -show_entries format=duration -of csv=p=0 $A) - 0.5 )),scale=1000:-2:flags=lanczos" $D/%04d.png
# Every frame complete and on its own: img2webp only saves what changed a lot, which left traces of the Neo on the + (2.28.0). Only identical frames become one
ls $D/*.png | xargs -P 6 -I{} sh -c 'cwebp -quiet -q 86 -m 6 -sharp_yuv -pass 6 "$1" -o "${1%.png}.webp"' _ {}
a=() last="" n=0
for f in $D/*.webp; do
  if [[ -n $last ]] && cmp -s $f $last; then n=$((n + 50)); else [[ -z $last ]] || a+=(-frame $last +$n+0+0+0-b); last=$f n=50; fi
done
webpmux $a -frame $last +$n+0+0+0-b -loop 0 -o $OUT
