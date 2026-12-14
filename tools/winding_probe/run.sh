#!/usr/bin/env bash
# Verifies that planet geometry faces outward under cull_back.
#
# Renders a sphere whose near hemisphere is red and far hemisphere blue. Red
# means front faces are visible and winding is correct; blue means the mesh is
# inside out and the player is seeing the far hemisphere from within.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-godot}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$ROOT/.godot-userdata}"
mkdir -p "$XDG_DATA_HOME"

timeout 180 "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true

exec xvfb-run -a -s "-screen 0 640x360x24" \
	"$GODOT" --path "$ROOT" --rendering-driver opengl3 --resolution 640x360 \
	res://tools/winding_probe/probe.tscn
