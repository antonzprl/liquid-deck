#!/bin/zsh
# Makes docs/demo.webp, the moving picture at the top of the README: films the window on two simulated decks (tests/film/), cuts to the deck, puts both together.
#   tools/clip.sh [OUT.webp]      needs ffmpeg and img2webp (brew install ffmpeg webp). Not a GIF: its 256 colors ruin the glass
set -e
cd "${0:A:h}/.."; OUT=${1:-docs/demo.webp} D=$(mktemp -d); trap 'rm -rf $D' EXIT
for m in neo plus; do      # one after the other, or frames go missing
  F=.test/film-$m; mkdir -p $F; rm -f $F/focus-minutes.txt; cp tests/film/$m.json $F/layout${${m#neo}:+-$m}.json
  # the volume of the Mac is a made-up 50 %: 8 seconds until it is said keeps it from taking back what the film turns
  NEO_BOARD=$m NEO_ZOOM=2 NEO_CLOCK=9:41 NEO_VOLUME_MS=8000 caffeinate -d ./neo try film-$m < tests/film/$m.txt | grep FILM
done
A=.test/film-neo/neo.mov B=.test/film-plus/plus.mov
ffmpeg -v error -i $A -i $B -filter_complex "
[0]fps=20,crop=1356:1112:510:148,settb=AVTB[a];[1]fps=20,crop=1356:1112:510:190,settb=AVTB[b];
[a][b]xfade=duration=0.4:offset=$(( $(ffprobe -v error -show_entries format=duration -of csv=p=0 $A) - 0.5 )),scale=1000:-2:flags=lanczos" $D/%04d.png
img2webp -loop 0 -lossy -q 92 -m 4 -d 50 $D/*.png -o $OUT
