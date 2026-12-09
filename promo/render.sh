#!/bin/bash
# Renders the promo in three languages (promo/out/, not in git) and the README GIFs (docs/media/).
# Usage: promo/render.sh   (first: promo/build-assets.sh)
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p out ../docs/media

for lang in en it es; do
  npx -y hyperframes@0.10.25 render --quality high --variables-file "copy/$lang.json" --output "out/Kymiq-$lang-master.mp4"

  # H.264 within 10 MB: the size limit for videos attached on GitHub (free plan)
  crf=18
  while :; do
    ffmpeg -v error -y -i "out/Kymiq-$lang-master.mp4" -c:v libx264 -preset slow -crf "$crf" \
      -pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 160k "out/Kymiq-$lang.mp4"
    [ "$(stat -f%z "out/Kymiq-$lang.mp4")" -le 10000000 ] && break
    crf=$((crf + 2))
  done
  echo "$lang: MP4 with crf $crf"

  # README GIF: the app scenes (6.3–16.3 s), within 5 MB (800 px at 12 fps first, lighter if needed)
  for opt in "800 12" "800 10" "720 10" "640 10"; do
    set -- $opt
    ffmpeg -v error -y -ss 6.3 -t 10 -i "out/Kymiq-$lang.mp4" -vf "fps=$2,scale=$1:-1:flags=lanczos,palettegen=stats_mode=diff" "out/palette-$lang.png"
    ffmpeg -v error -y -ss 6.3 -t 10 -i "out/Kymiq-$lang.mp4" -i "out/palette-$lang.png" \
      -lavfi "fps=$2,scale=$1:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "../docs/media/promo-$lang.gif"
    [ "$(stat -f%z "../docs/media/promo-$lang.gif")" -le 5000000 ] && { echo "$lang: GIF ${1}px ${2}fps"; break; }
  done
done
ls -la out/Kymiq-??.mp4 ../docs/media/promo-*.gif
