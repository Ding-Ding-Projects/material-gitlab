#!/usr/bin/env bash
# Records Material GitLab Host's own window (never the screen) on an off-screen X display while
# main.cjs clicks through a real path in the built renderer, then encodes a small MP4 and a poster.
# Needs: npm run build, xvfb-run, ffmpeg. Usage: scripts/recording/record.sh <out.mp4>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/../.."
OUT="$(realpath -m "${1:-host-recording.mp4}")"
FRAMES="$(mktemp -d)"
trap 'rm -rf "$FRAMES"' EXIT
xvfb-run -a -s "-screen 0 1400x900x24" "$APP/node_modules/.bin/electron" --no-sandbox "$HERE/main.cjs" "$FRAMES" 2>/dev/null | grep -E "Captured|renderer" || true
FPS="$(cat "$FRAMES/fps.txt")"
ffmpeg -y -loglevel error -framerate "$FPS" -i "$FRAMES/f%05d.png" -vf "scale=960:-2,fps=24" -c:v libx264 -pix_fmt yuv420p -crf 30 -movflags +faststart "$OUT"
ffmpeg -y -loglevel error -i "$FRAMES/f00020.png" -vf "scale=960:-2" "${OUT%.mp4}-poster.png"
echo "Wrote $OUT ($(du -h "$OUT" | cut -f1)) and ${OUT%.mp4}-poster.png"
