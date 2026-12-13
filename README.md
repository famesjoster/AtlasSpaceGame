# Atlas Space Game

An experimental 3D space exploration game. Fly a ship between star systems, land
on procedurally generated worlds, and get out to walk around. Everything derived
from a seed. Low-poly for now.

## Status

Early scaffold. The ship flies in a real coordinate system, a procedural planet
exists, and the floating-origin maths is tested. No collision, landing, or
on-foot player yet — see the roadmap in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

![First rendered frame: a low-poly procedural planet with the ship's HUD](docs/first-frame.png)

## Requirements

- [Godot 4.7.2](https://godotengine.org/) (standard build; we use the
  Compatibility renderer so HTML5 export stays possible)

Point `GODOT` at the binary if it is not on your `PATH`:

```bash
export GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64
```

## Running

```bash
./tools/run.sh
```

Or open `project.godot` in the Godot editor and press F5.

## Tests

```bash
./tools/test.sh
```

Runs headless and exits non-zero on failure.

## Visual verification

```bash
./tools/screenshot.sh                       # -> screenshots/game.png
./tools/screenshot.sh /tmp/frame.png 90     # custom path, 90 frames in
```

Renders one frame offscreen through Xvfb and Mesa's software rasteriser, so it
works with no GPU and no attached display. Use it to check that a change
actually put pixels where you meant.

## Controls

| Input | Action |
| --- | --- |
| `W` / `S` | Thrust forward / retro |
| `A` / `D` | Strafe left / right |
| `Space` / `C` | Thrust up / down |
| `Arrow keys` | Pitch / yaw |
| `Q` / `E` | Roll |
| `Shift` | Boost |
| Mouse | Pitch / yaw (captured by default) |
| Right mouse drag | Look when pointer capture is unavailable (some Wayland/WSLg setups) |
| `Esc` | Release / capture mouse; click to recapture |

Speed is capped by your surroundings, Elite-style: about 40 m/s at a planet's
surface rising to 5000 m/s in open space. The HUD shows current speed and the
local ceiling. `Shift` boosts acceleration (12x) but never the ceiling, so it
gets you to the limit faster rather than past it.

## Layout

```
src/core/     coordinates, frames, input
src/ship/     flight model
src/planet/   procedural planet generation
src/world/    simulation owner, main scene
src/env/      shaders
tests/        headless test suites
tools/        run and test helpers
docs/         architecture notes
```

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) before touching `src/core/` —
the coordinate system choices there affect everything else.
