#!/bin/sh
# Renders the silent film: sh build.sh  (needs the Lemo-Opuscar library at $LIB)
set -e
LIB=${LIB:-/c/Users/rayen/lemo-opuscar}
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$LIB"
node core/render/video.mjs "$HERE" --fps 30 --workers 4 --out "$HERE/out/video.mp4"
# no sound by design: light film grain only, as the style's master does
ffmpeg -y -loglevel error -i "$HERE/out/video.mp4" -vf "noise=alls=3:allf=t" -c:v libx264 -crf 22 -pix_fmt yuv420p -an "$HERE/phishguard-flow.mp4"
ffmpeg -y -loglevel error -ss 57 -i "$HERE/phishguard-flow.mp4" -frames:v 1 -q:v 2 "$HERE/poster.jpg"
