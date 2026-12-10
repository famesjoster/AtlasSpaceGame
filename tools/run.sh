#!/usr/bin/env bash
# Runs the game. Needs a display; under a headless shell use tools/screenshot.sh.
#
#   GODOT=/opt/godot/Godot_v4.7.2-stable_linux.x86_64 ./tools/run.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"

if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
	echo "error: Godot binary not found (set GODOT=/path/to/godot)" >&2
	exit 127
fi

export XDG_DATA_HOME="${XDG_DATA_HOME:-$ROOT/.godot-userdata}"
mkdir -p "$XDG_DATA_HOME"

exec "$GODOT" --path "$ROOT" "$@"
