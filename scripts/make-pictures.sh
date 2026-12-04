#!/bin/sh
# Takes the pictures of docs/how-it-works.md and the recording at the top of the README anew, out of the game itself.
#
# Run it after the look of the game changed, and look at what comes out. Needs SDL2 as the game does, Python 3 and a display with
# OpenGL. On Linux without one, it uses xvfb-run.
#
#   SWIFT    the swift command to use       (default: swift)
#   SCRATCH  where to put build products    (default: .build/pictures)
set -eu
cd "$(dirname "$0")/.."
SWIFT=${SWIFT:-swift}
SCRATCH=${SCRATCH:-.build/pictures}

# The tool looks into the insides of the game, as the tests do.
"$SWIFT" build -c release --package-path scripts/pictures --scratch-path "$SCRATCH" -Xswiftc -enable-testing

screen=
if [ "$(uname)" = Linux ] && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then screen="xvfb-run -a"; fi
$screen "$SCRATCH/release/Pictures" "$SCRATCH/shots"
python3 scripts/pictures/png.py "$SCRATCH/shots" docs/pictures
cp "$SCRATCH/shots/gameplay.gif" docs/gameplay.gif
