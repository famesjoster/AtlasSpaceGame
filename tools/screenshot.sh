#!/usr/bin/env bash
# Renders one frame of the game offscreen and writes it to a PNG.
#
#   ./tools/screenshot.sh                      -> screenshots/game.png
#   ./tools/screenshot.sh /tmp/frame.png 90    -> custom path, 90 frames in
#   ./tools/screenshot.sh /tmp/landed.png 60 --land  -> ship on the surface
#   ./tools/screenshot.sh /tmp/far.png 45 --far      -> ship far from any body
#
# Uses Xvfb + Mesa's software rasteriser, so it works over SSH/CI with no GPU.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
OUT="${1:-$ROOT/screenshots/game.png}"
FRAMES="${2:-45}"
EXTRA=()
if [ "$#" -ge 3 ]; then
	shift 2
	EXTRA=("$@")
fi
LAND=""
case "${EXTRA[0]:-}" in
	--land) LAND="--land" ;;
	--on-foot) LAND="--on-foot" ;;
	--far) LAND="--far" ;;
	--star) LAND="--star" ;;
	--body=*) LAND="$3" ;;
	--interstellar) LAND="--interstellar" ;;
	--cabin) LAND="--cabin" ;;
	*) LAND="" ;;
esac

if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
	echo "error: Godot binary not found (set GODOT=/path/to/godot)" >&2
	exit 127
fi
if ! command -v xvfb-run >/dev/null 2>&1; then
	echo "error: xvfb-run not found. Install with: sudo apt-get install -y xvfb" >&2
	exit 127
fi

mkdir -p "$(dirname "$OUT")"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$ROOT/.godot-userdata}"
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
mkdir -p "$XDG_DATA_HOME"

# Refresh the class_name registry before launching. A new `class_name` is
# invisible until an import pass rebuilds the registry, which shows up as a
# misleading "Identifier not declared in the current scope".
timeout 180 "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true

exec xvfb-run -a -s "-screen 0 1280x720x24" \
	"$GODOT" --path "$ROOT" \
	--rendering-driver opengl3 \
	--resolution 1280x720 \
	res://tools/screenshot.tscn \
	-- "--out=$OUT" "--frames=$FRAMES" "${EXTRA[@]}"
