# Atlas Space Game

An experimental 3D space exploration game. Fly a ship between star systems, land
on procedurally generated worlds, and get out to walk around. Everything derived
from a seed. Low-poly for now.

## Status

A multi-body star system is simulated in a real coordinate system with
position-dependent speed limits. The ship flies, lands on any body's
procedural surface, and you can get out and walk around under real gravity
(`F` to leave the seat). No ship interior yet — see the roadmap in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

![Approaching a procedural planet](docs/first-frame.png)

![A ringed ocean world, with its atmosphere glowing at the limb](docs/rings.png)

![Landed on the surface, horizon and starfield](docs/landed.png)

![On foot on the surface](docs/on-foot.png)

![The star, seen from orbit around the primary planet](docs/star.png)

![Bodies remain visible as scaled impostors past the draw distance](docs/distant.png)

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
actually put pixels where you meant. Add `--land` to place the ship on the
primary's sunlit surface first:

```bash
./tools/screenshot.sh /tmp/landed.png 60 --land
./tools/screenshot.sh /tmp/onfoot.png 120 --on-foot
```

## Testing aids

```bash
./tools/run.sh --life=10          # make life common (1.0 = normal)
./tools/screenshot.sh /tmp/life.png 60 --life=10
```

`LifeProfile.abundance` multiplies how often a planet has life, and how far up
the stage ladder it goes. The same flag reaches the world through both scripts:
the runner's arguments are read directly, and the screenshot tool passes its
extra arguments after `--`.

## Controls

| Input | Action |
| --- | --- |
| `W` / `S` | Thrust forward / retro |
| `A` / `D` | Strafe left / right |
| `Space` / `C` | Thrust up / down |
| `Arrow keys` | Pitch / yaw in flight; look around on foot |
| `Q` / `E` | Roll |
| `Shift` | Boost |
| Mouse | Pitch / yaw (captured by default) |
| Right mouse drag | Look when pointer capture is unavailable (some Wayland/WSLg setups) |
| `Esc` | Release / capture mouse; click to recapture |
| `F` | Leave / enter the pilot seat |

The HUD lists the nearest three bodies with distance and a rough bearing
(ahead / left / right / behind), so a body that has been culled past the draw
distance can still be found.

Speed is capped by your surroundings, Elite-style: about 40 m/s at a planet's
surface rising to 5000 m/s in open space. The HUD shows current speed and the
local ceiling. `Shift` boosts acceleration (12x) but never the ceiling, so it
gets you to the limit faster rather than past it.

## Layout

```
src/core/     coordinates, frames, input
src/ship/     flight model
src/planet/   procedural planet generation and terrain shape
src/world/    star system definition, bodies, simulation owner, main scene
src/flight/   speed rules and landing contact
src/env/      shaders
tests/        headless test suites
tools/        run and test helpers
docs/         architecture notes
```

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) before touching `src/core/` —
the coordinate system choices there affect everything else.
