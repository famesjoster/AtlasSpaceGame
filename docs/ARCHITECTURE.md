# Architecture

Design notes and the reasoning behind them. Read this before changing anything
in `src/core/` — the coordinate system decisions there are load-bearing.

## The problem: numbers run out

A star system spans roughly 1e11 metres. Godot's `Vector3` components are
32-bit floats, which have about 7 significant decimal digits. That gives:

| Distance from origin | float32 resolution |
| --- | --- |
| 1 km | ~0.06 mm |
| 10 km | ~1 mm |
| 1,000 km | ~0.1 m |
| 1 AU (~1.5e11 m) | tens of kilometres |

A ship cannot manoeuvre, and a planet surface cannot be walked on, if positions
quantise to tens of kilometres. This is the single constraint that shapes the
whole codebase, and it is why "just use `Vector3` everywhere" is not an option
once the game leaves a single small sandbox.

## Two representations, one conversion point

**Absolute positions** live in `SpacePos`: three GDScript `float`s, which are
64-bit doubles. At 1e9 m the separation of two points 0.5 m apart survives.

**Render positions** are `Vector3`, valid only relative to a moving origin.

The conversion happens in exactly one place, `Frame.localize()`. Nothing else
subtracts a world origin by hand.

## Frames and the floating origin

`Frame` holds an `origin: SpacePos` that is snapped to a 2048 m grid. A node's
`position` is `frame.localize(its_absolute_position)`.

Because the origin snaps to a grid cell, the camera's local position stays
within about `SNAP * sqrt(3) / 2` of zero regardless of where in the system it
is. Float32 precision near the camera is therefore constant: the frame can be
1e11 m from the system origin and the maths still behaves as if the ship were
at the origin.

`SpaceWorld` drives this once per physics tick:

1. step the ship (absolute state only),
2. rebase the frame if the ship has drifted past the threshold,
3. write every node transform through `localize()`.

The starfield is a sibling of the ship, not a child of the camera: it copies
the ship's local position each tick so it always surrounds the camera, but it
does not inherit the ship's rotation, so stars stay fixed as the ship rolls.

### Rules for new code

- Simulation state is absolute (`SpacePos`). Node transforms are derived, never
  authoritative.
- Never store a `Vector3` position and treat it as a world position.
- Never compare two absolute positions by converting both to `Vector3`.
- Velocities, dimensions and offsets are small and may stay `Vector3`.

## Module map

| Path | Responsibility |
| --- | --- |
| `src/core/space_pos.gd` | 64-bit absolute position value type |
| `src/core/frame.gd` | Floating origin, snapping, `localize()` |
| `src/core/controls.gd` | InputMap registration + input → `ShipInput` (autoload `Controls`) |
| `src/ship/ship_input.gd` | Plain data: one frame of pilot input |
| `src/ship/ship_flight.gd` | Kinematic 6DOF flight model |
| `src/planet/planet_gen.gd` | Deterministic procedural planet mesh |
| `src/planet/planet.gd` | Planet node, owns its absolute position |
| `src/world/space_world.gd` | Simulation owner: steps ship, rebases frame, syncs transforms |
| `src/env/starfield.gdshader` | Procedural star background |

## Why the flight model is kinematic

`ShipFlight` integrates its own velocity and basis instead of using
`RigidBody3D`. Three reasons:

1. **Determinism.** The same input sequence produces the same trajectory, which
   makes headless tests meaningful.
2. **Precision.** Physics runs in float32; a physics-driven body at 1e9 m would
   inherit the precision problem the frame system exists to avoid.
3. **Control.** Space flight wants arcade-tuned drag and rotation, not
   simulation-accurate rigid body dynamics.

Collision for landing and ship interiors is layered on top later, not baked in.

## Determinism

Everything procedural is derived from an explicit seed, and the same seed must
always produce the same output. `PlanetGen.build_mesh()` takes the seed as an
argument, never reads global state, and is covered by a reproducibility test.
No `randf()` in generation code.

## Testing

`tests/` holds headless suites extending `TestCase`. Run `./tools/test.sh`.
Exit code is non-zero on failure, so it is CI-ready.

The suite currently covers the two things that are expensive to get wrong and
easy to get wrong silently: the coordinate maths and the flight model. Anything
that cannot be seen in a screenshot but can be asserted numerically belongs
here.

### Visual verification

Logic tests cannot catch inverted normals, a shader that fails to compile, or a
black frame. `tools/screenshot.sh` renders a real frame offscreen (Xvfb plus
Mesa's llvmpipe software rasteriser) and writes a PNG, which is how rendering
changes get checked. Prefer it to claiming a visual change works.

Note that headless mode uses a dummy renderer, so shaders are only compiled by
the screenshot path, not by `tools/test.sh`.

## Renderer: Compatibility, not Forward+

`renderer/rendering_method="gl_compatibility"` is a hard requirement, because
HTML5 export is a target. Forward+ features (volumetric fog, SDFGI, clustered
lighting) are unavailable. Design within: unshaded/simple materials, low-poly
geometry, no post-processing stack.

## Roadmap

1. **Flight, landing, walking** — the vertical slice. Spaceflight, one planet,
   descent, landing, on-foot movement on the surface and inside the ship.
2. **Procedural systems** — star systems, planets from space, orbital layout.
3. **Planet diversity** — the parameters that make worlds interesting.
4. **Life and cities** — flora, fauna, settlements.

Current state: step 1 scaffolding. The ship flies, the planet is procedurally
generated, the frame maths is tested and wired up. Not yet: collision, landing,
on-foot player, multiple bodies, LOD.

## Deliberately deferred

- **Terrain LOD** (cube-sphere quadtree). The current lat/long sphere is a
  placeholder that cannot be subdivided without pole pinching. Replaced in
  step 2.
- **Seamless orbit → surface transition.** Needs the LOD system first.
- **Ship interior.** Needs player reparenting into ship-local space.
- **Real-time speeds above ~0.01c.** Velocity is `Vector3` (float32); relativistic
  and FTL travel will need their own representation.
