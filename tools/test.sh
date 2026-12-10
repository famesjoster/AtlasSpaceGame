#!/usr/bin/env bash
# Runs the headless test suite.
#
# GODOT must point at a Godot 4.7+ binary, e.g.:
#   GODOT=/opt/godot/Godot_v4.7.2-stable_linux.x86_64 ./tools/test.sh
#
# Godot writes logs and caches to the user data dir. The project directory is
# always writable, so redirect it there instead of ~/.local/share.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"

if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
	echo "error: Godot binary not found (set GODOT=/path/to/godot)" >&2
	exit 127
fi

export XDG_DATA_HOME="${XDG_DATA_HOME:-$ROOT/.godot-userdata}"
mkdir -p "$XDG_DATA_HOME"

exec "$GODOT" --headless --path "$ROOT" res://tests/test_runner.tscn
