#!/usr/bin/env bash
# Runs the headless checks: unit-test suites, then a boot of the real scene
# to catch parse/runtime errors in scripts the suites do not instantiate.
#
# GODOT must point at a Godot 4.7+ binary, e.g.:
#   GODOT=/opt/godot/Godot_v4.7.2-stable_linux.x86_64 ./tools/test.sh
#
# Godot writes logs and caches to the user data dir. The project directory is
# always writable, so redirect it there instead of ~/.local/share.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"

if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
	echo "error: Godot binary not found (set GODOT=/path/to/godot)" >&2
	exit 127
fi

export XDG_DATA_HOME="${XDG_DATA_HOME:-$ROOT/.godot-userdata}"
mkdir -p "$XDG_DATA_HOME"

status=0

# Refresh the import cache and the global class_name registry. Without this a
# fresh clone, or any commit that adds a new `class_name`, fails with
# "Identifier not declared in the current scope" even though the script is
# valid - the registry is only rebuilt by an import pass.
echo "== import =="
import_log="$XDG_DATA_HOME/import.log"
timeout 180 "$GODOT" --headless --path "$ROOT" --import >"$import_log" 2>&1
# The import pass exits 0 even when scripts fail to parse, so the log has to
# be inspected. Harmless editor-settings warnings are not matched here.
if grep -qE "Parse Error|SCRIPT ERROR|Failed to load script" "$import_log"; then
	grep -E "Parse Error|SCRIPT ERROR|Failed to load script" "$import_log" | head -10 >&2
	echo "RESULT: import FAILED (see $import_log)" >&2
	exit 1
fi
echo "ok"

echo "== unit tests =="
timeout 180 "$GODOT" --headless --path "$ROOT" res://tests/test_runner.tscn
unit_status=$?
if [ $unit_status -ne 0 ]; then
	status=1
fi

echo
echo "== world wiring =="
timeout 180 "$GODOT" --headless --path "$ROOT" res://tests/world_wiring.tscn
if [ $? -ne 0 ]; then
	echo "RESULT: world wiring FAILED"
	status=1
fi

echo
echo "== scene boot =="
# The suites do not touch space_world.gd, planet.gd, controls.gd or the
# .tscn files, so a broken node path or a parse error there would otherwise
# only be found by a human launching the game.
boot_log=$(timeout 180 "$GODOT" --headless --path "$ROOT" res://src/world/space_world.tscn --quit-after 90 2>&1)
boot_status=$?
if echo "$boot_log" | grep -qE "SCRIPT ERROR|Parse Error|Failed to load|Invalid (call|assignment)|Nonexistent function"; then
	echo "$boot_log" | grep -E "SCRIPT ERROR|Parse Error|Failed to load|Invalid (call|assignment)|Nonexistent function" | head -10
	echo "RESULT: scene boot FAILED"
	status=1
elif [ $boot_status -ne 0 ]; then
	echo "$boot_log" | tail -20
	echo "RESULT: scene boot FAILED (exit $boot_status)"
	status=1
else
	echo "RESULT: scene boot OK"
fi

exit $status
