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

The starfield is an environment sky, not geometry. It used to be a 25 km
inverted sphere mesh centred on the camera, which worked until bodies were
placed at similar distances: with a 0.5 m near plane and a 60 km far plane,
depth precision at 25 km is poor enough that a distant planet z-fought the
sphere and rendered as a thin ring. A generated panorama texture used as the
`Sky` is drawn as the background and cannot interact with scene depth.

A sky *shader* would be tidier than a baked texture, but the Compatibility
renderer does not provide `EYE_DIRECTION` in sky shaders, so the view
direction cannot be recovered there. `StarfieldTexture` bakes the stars into
an equirectangular image instead, deterministically from the system seed.

### The system has a centre: a star and orbits

`StarSystem.demo_system()` builds a star at the origin plus bodies placed on
orbits around it or around each other. `CelestialBodyDef` carries the orbital
elements (`orbit_parent`, `orbit_radius`, `orbit_phase`, `orbit_inclination`)
and `_resolve_orbits()` fixes positions once at build time.

**Orbits are static.** Nothing moves; what exists is a shape and a centre.
Dynamic orbits are a later problem, and nothing in the architecture blocks
them: body positions are already absolute and the [Frame] re-localises every
body every tick.

A star is just a body with `BodyType.STAR`: a smooth sphere (displacement
zeroed) drawn unshaded and emissive, with a much larger radius and surface
gravity. Because it is an ordinary body, `DistanceLOD` already keeps it
visible from anywhere and makes it something to navigate toward.

Lighting follows the star rather than a fixed direction: `SpaceWorld` points
the sun light from the star's position through the active camera each tick, so
orbiting to a planet's far side actually leaves you in shadow.

### The world is a system, not a planet

`SpaceWorld` never refers to "the planet". It holds a `StarSystem`, which owns
zero or more `CelestialBodyDef`s, and instantiates one visual node per body.
`bodies` (runtime `MassiveBody` handles, consulted by the flight rules and
later by collision) and `body_nodes` (visuals) are parallel arrays.

A system with no bodies is legal and means deep space. Anything that assumes a
primary body must handle its absence (`star_position()` returns null, and
`primary_index()` still names an index).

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
| `src/planet/planet_terrain.gd` | A planet's shape: one noise source for mesh and collision |
| `src/planet/cube_sphere.gd` | Direction <-> face/uv mapping for the cube-sphere |
| `src/planet/planet_patch.gd` | One quadtree patch: face, level, extents |
| `src/planet/planet_lod.gd` | Patch selection and lookup |
| `src/planet/planet.gd` | Planet node, owns its absolute position |
| `src/world/star_system.gd` | A system: its bodies and spawn point |
| `src/world/celestial_body_def.gd` | One body's definition (name, radius, position) |
| `src/world/massive_body.gd` | Runtime handle used by flight rules |
| `src/world/space_world.gd` | Simulation owner: builds bodies, steps ship or player, rebases frame |
| `src/player/player.gd` | On-foot controller with radial gravity |
| `src/flight/gravity_field.gd` | Summed gravity and the local "up" direction |
| `src/world/distance_lod.gd` | Scaled-space impostor sizing |
| `src/world/navigation.gd` | Bearing and distance formatting for the HUD |
| `src/flight/flight_rules.gd` | Position-dependent speed ceiling |
| `src/flight/surface_contact.gd` | Landing: penetration, absorption, friction |
| `src/env/starfield_texture.gd` | Generated star panorama (environment sky) |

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

## Speed is a function of position

Relativity is out of scope. The ship is a kinematic object moving through a
static world, so real time dilation would mean simulating relativistic physics
for no gameplay benefit, and faking it with a clock multiplier would break the
determinism the test suite depends on.

Instead, following Elite Dangerous: **the speed ceiling is determined by where
you are.** `FlightRules.speed_limit()` walks the nearby `MassiveBody`s and
returns the most restrictive ceiling, interpolating from `SURFACE_SPEED`
(40 m/s) at a body's surface up to `OPEN_SPACE_SPEED` (50 km/s) at the edge of
its influence radius. A `smoothstep` keeps the gradient zero at both ends, so
there is no jolt when crossing the influence boundary or touching down.

The world recomputes the ceiling every tick and hands it to
`ShipFlight.local_speed_limit` **before** the thrust step, so the cap reflects
the ship's position at the start of the tick. At cruise speed a tick moves the
ship a few hundred metres, so the ceiling can lag by one tick — irrelevant
against an influence radius measured in tens of kilometres, but it is a lag
rather than instantaneous truth.

Excess speed is shed at a **fractional** rate (`overspeed_decay_rate`, 1.5/s)
rather than a fixed m/s^2. With a ceiling spanning 40 m/s to 50 km/s, a constant
deceleration would either stop the ship dead at the top of the range or take
minutes to slow it at the bottom; exponential decay takes about five seconds at
either end.

Acceleration likewise scales with the current ceiling (`ceiling / 500`, clamped
to 1..100x). One fixed value cannot serve both hovering at 40 m/s over a
surface and crossing 250 km of open space: too slow to be useful at range, too
violent to control up close.

**Boost raises acceleration, never the ceiling.** Position is the single
authority on top speed; boost gets you to that ceiling faster (12x acceleration
at the default setting). Allowing boost to multiply the ceiling would let a
player bypass the position rule entirely, and would make the HUD's reported
limit untrue.

This is one testable rule with no special cases, and it leaves room for an
explicit jump drive later instead of pretending the ship exceeds light speed.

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

## Planets are cube-spheres

Six square faces, each an N x N grid of quads, normalised onto the sphere. A
lat/long sphere was wrong for three reasons: triangles collapse to slivers at
the poles (which is why pole vertices had to be pinned by hand), triangle size
varies wildly with latitude, and there is no natural unit to subdivide.

`CubeSphere` owns the direction <-> (face, u, v) mapping. `PlanetTerrain` uses
it for both the mesh and the collision query, so the two cannot disagree:
collision maps a bearing to a face cell and intersects the ray with the same
triangle `build_mesh()` emitted, using the same p00-p11 diagonal split.

### Level of detail: a quadtree per face

Each face starts as one patch and splits into four while the camera is close
enough to see the faceting. The result is a set of leaves that covers the whole
sphere, fine under the viewer and coarse at the horizon.

- `PlanetPatch` is a square in face-local (u, v), with a level and its own
  edge length.
- `PlanetLOD.select_patches()` refines from the six roots: split while the
  camera is within `DETAIL_FACTOR` patch-edge-lengths of the patch centre,
  down to `MAX_LEVEL`.
- `PlanetLOD.patch_for()` resolves a bearing to exactly one leaf. Coordinates
  are nudged just inside the +1 edge first, because a direction lying exactly
  on a face seam yields a coordinate of 1.0, which half-open bounds would
  reject, leaving a hole in collision.
- `Planet.update_lod()` recomputes the selection when the camera has moved
  `lod_update_distance` and rebuilds the mesh only if the selection actually
  changed.

Detail underfoot no longer depends on planet size: the tree's maximum level is
derived from the body radius against a target patch edge, so what changes with
radius is how many patches are needed, not how coarse the ground under the
camera is.

Each patch is its own `MeshInstance3D`, which buys two things: a detail change
rebuilds only the changed patches, and each patch carries its own bounding box
so the far side of the planet is frustum-culled for free.

**Cracks.** Where a fine patch meets a coarse one, the shared edge has
T-junctions and a gap opens. Rather than stitching edges - which would require
every patch to know its neighbours' levels - each patch drops a short skirt
below its border (`SKIRT_FRACTION` of the patch edge) so the ground behind the
crack is filled. Skirts are generated with an explicit outward tangent rather
than the centroid-based winding used for surface triangles, because a vertical
skirt's centroid gives no usable outward direction.

**Noise has to match the LOD.** A single-octave noise field put one landform
on the whole planet and nothing smaller, so the ground looked perfectly flat up
close however fine the mesh got. Terrain now uses five fractal octaves, which
is what gives the quadtree small-scale detail to resolve in the first place.

## Camera range follows altitude

A fixed 60 km far plane worked while planets were 3 km rocks. On a 40 km planet
seen from 8 km up, the horizon is 25 km away; from 100 km up it is 90 km, and
without adjustment the terrain simply ends in mid-air.

`SpaceWorld` sets near and far each tick from the nearest body's radius and the
current altitude: `horizon = sqrt(2 * radius * altitude)`, far covers four
horizons, and near is kept at `far / 50000` so a 24-bit depth buffer still has
usable precision. Impostors park at `far * 0.45`, so they always sit inside the
view and scale with it.

## Planets differ from each other

`PlanetProfile.from_seed()` gives each body a type (Rocky, Icy, Desert, Ocean)
plus a palette, relief, noise frequency and a sea level. It is deterministic:
the same seed always produces the same world, and the demo system picks seeds
so its three planets land on three different types (otherwise diversity would
be implemented but invisible).

**An ocean is a real surface.** `sea_level` clamps the noise before it becomes a
radius, so water is flat rather than paint over a bumpy floor, and because
collision calls the same `surface_radius_at()`, the sea is landable. Colours
below sea level come from `water_color`.

The profile is used by both mesh generation (`colour_for(elevation)`) and the
impostor material (`average_colour()`), so a distant world keeps its hue when
it becomes a proxy.

## Gravity and atmosphere are derived per world

`PlanetProfile` carries a type gravity and an `AtmosphereProfile`. Both are
derived from the same seed as the surface, so what you see, what holds you
down and what tints the sky agree.

**Gravity** scales with radius: `profile.gravity * clamp(sqrt(radius / 40000), 0.25, 1)`.
That is deliberately not physical (a real 40 km body would have almost none);
it makes small rocks noticeably lighter than planets while staying playable.

**Atmosphere** is a gas mixture plus density and scale height. The scattering
colour is a weighted mix of per-gas colours, so the sky tint is emergent rather
than a chosen skybox: N2/O2 reads blue, CO2 warm, methane teal, dust tan.
`optical_depth(altitude)` falls exponentially with scale height, and
`tint_at()` blends in that colour as the camera descends - drawn as a full
screen wash over the scene at up to 35% alpha. Clouds (fraction of cover) both
lighten and thin the tint, so they mask the colour on approach.

The tint also shifts `average_colour()`, which is what impostors use: a world's
proxy shows its air as well as its ground.

Not modelled: refraction. Light "bending" is scattering and opacity, not a
refractive path; true refraction would need a shader that bends rays instead of
tinting the frame.

## Distant bodies are scaled impostors

Past `impostor_threshold` a body stops being drawn at its true position and is
replaced by a unit sphere parked at a fixed `impostor_distance` in front of the
camera, scaled so it subtends the same angle as the real body.

The scaling is `proxy_radius = view_distance * (body_radius / distance)`. That
is a `sin`, not a `tan`: a sphere of radius r at distance D subtends
`asin(r/D)`, so the proxy must satisfy `sin(proxy / view_distance) = r/D`.
Using `tan` makes the proxy slightly too large and produces a visible pop at
the swap; `test_distance_lod` pins the angles across distances from 40 km to
1e9 m.

The switch to a proxy happens for two reasons: the body is small in view, or
it is near the camera's **far plane**. The second condition is load-bearing.
The far plane follows the nearest body's horizon and can be as small as 60 km,
while `radius * 8` for a 40 km planet is 320 km. A body between those two
distances was handed its real mesh back and then clipped, so it vanished until
the far plane grew to include it. `world_wiring` now walks the ship through
five distances and asserts every body is either a real mesh inside the far
plane or a visible impostor.

This keeps a planet visible after you leave it, past the camera's far plane,
and it is the mechanism a star will use to be a navigable landmark rather than
a pixel that appears only once you are close. The proxy does not parallax
against nearby geometry because it sits at a fixed distance - acceptable at
range, and the reason the threshold exists.

## Winding: Godot's front faces are clockwise

Godot treats **clockwise** winding (seen from outside) as front-facing, which
is the opposite of the usual OpenGL convention and of most mesh tutorials.
Triangles wound counter-clockwise are discarded by `cull_back`, so the player
sees the *inside of the far hemisphere*: the silhouette is correct, still
images look plausible, and only motion exposes it because parallax runs
backwards.

This shipped for several commits. `tools/winding_probe/run.sh` renders a
sphere with a red near hemisphere and a blue far hemisphere and reports which
one is visible; red is correct. `test_planet_normals` pins the convention in
the test suite, asserting emitted triangles wind clockwise from outside while
stored lighting normals still point outward.

The same bug also invalidated the sun angle: lighting had been tuned against
the inverted mesh, so the world looked lit while the near surface was in
shadow. Fixing the winding required re-aiming the sun.

## Landing is a geometry query, not physics

The ship is kinematic and lives outside Godot's physics server, so it has no
collision shape. Landing is an explicit query in `SurfaceContact.resolve()`:
for each body, compare the ship's distance from the centre against

    terrain.collision_radius_at(up) + ship_radius

where `up` points from the body's centre to the ship. On penetration the ship
is pushed back along `up`, the inward component of velocity is removed, and
ground friction damps what tangential motion remains.

### There are two surfaces, and collision must use the right one

`PlanetTerrain` distinguishes:

- `surface_radius_at()` — the **analytic** noise surface. Mesh *vertices* are
  placed on it.
- `collision_radius_at()` — the **drawn** surface: the flat triangles between
  those vertices.

Chords between vertices cut inside a smooth surface, so resolving against the
analytic surface leaves the ship hovering above the visible ground. Measured
at up to 18 m on a 3000 m planet with a 64x32 mesh — obvious when you land.

`collision_radius_at()` is a **ray/plane intersection** with the covering
triangle, not an interpolation of the corner radii. Interpolating radius and
then projecting along the bearing does not put the point on the triangle's
plane at all; that mistake measured 117 m off on a coarse test mesh.

`test_planet_gen` pins both halves: vertices lie on the analytic surface, and
collision points lie in the plane of the triangle covering their bearing
(within 5 cm).

### Shared state

`MassiveBody.terrain` must be the *same instance* the node's mesh was built
from, which `world_wiring` asserts by identity. `PlanetTerrain.reconfigure()`
therefore mutates in place rather than replacing itself: `Planet.rebuild()`
reconfigures the existing terrain so collision can never end up following a
planet that is no longer drawn.

### Contact details

- **Contact tolerance.** Once pushed exactly onto the surface, the next tick
  shows zero penetration, so a strict test would report "in flight" on
  alternate frames and the landed state would flicker.
- **Only the deepest contact is resolved.** Resolving several bodies in
  sequence can push the ship out of one and into another, which does not
  converge; correcting the deepest contact and letting the next tick handle
  the remainder is stable.
- **Tunnelling is unchecked.** No swept test is done, because the speed
  ceiling near a body keeps per-tick motion under a metre. That assumption
  breaks if the ceiling is raised or a body made tiny; if it does, add a
  segment-vs-sphere sweep rather than lowering the tick rate.
- **Friction is gentle** (`GROUND_FRICTION` 0.9/s), so a landing settles rather
  than stopping dead, but tangential motion does decay — skimming a surface is
  a few seconds of travel, not indefinitely.

## Gravity and the on-foot player

Gravity is real and radial: `MassiveBody.gravity_at()` returns an inverse-square
pull toward each body's centre, cut off at the influence radius, and
`GravityField` sums it. So "up" is wherever away-from-the-planet happens to be
at the player's feet, and the player controller re-levels its basis as they
walk around a body. Controls keep the same meaning everywhere: forward is the
camera's heading, strafe is perpendicular to it, in the local tangent plane.

The ship carries a `gravity_assist` flag, on by default, so the engines hold it
against gravity and it flies like a weightless craft. That is what lets the
pilot stand up mid-flight without the ship dropping out from under them. Turn
the flag off and the ship falls — the model already supports it.

The player is kinematically integrated and resolved by the same
`SurfaceContact` the ship uses, which is why `resolve()` takes any mover with
an `abs_pos` and a `velocity` rather than a `ShipFlight`. Walking on a planet
and landing on one therefore cannot disagree about where the ground is.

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

Current state: the vertical slice is complete and the planets are cube-spheres
with altitude-based level of detail. A multi-body star system is simulated under
position-dependent speed rules; the ship can be flown down onto any body and
landed; the pilot can leave the seat, walk the surface under radial gravity, and
climb back in; distant bodies stay visible as scaled impostors. Not yet:
per-patch terrain LOD, ship interior, a star or orbital layout, procedural
systems.

## Deliberately deferred

- **Patch-boundary continuity beyond skirts.** Skirts hide most cracks but do
  not eliminate them geometrically: thin dark specks still show along some
  seams near the horizon. Skirts also add ~50% to triangle count. Stitching or
  restricted-level triangulation is the upgrade if it becomes objectionable.
- **The LOD rebuild was a full-planet regen.** `tools/lod_probe` measured
  ~396 patches and 228k vertices at 100 m altitude, taking ~159 ms: a visible
  freeze every time a detail boundary was crossed. Patches are now separate
  `MeshInstance3D` children, each built independently at ~0.44 ms for 576
  vertices, so a boundary crossing rebuilds only the handful of patches that
  entered or left the selection. Rebuilds are still throttled by distance
  (200 m) and by speed (0.75x the frame's travel).
- **Seamless orbit → surface transition.** Needs the LOD system first.
- **Ship interior.** Needs player reparenting into ship-local space.
- **Crossing deep space faster than the flight ceiling.** An explicit jump
  drive is the intended answer, not relativistic velocity. Velocity is
  `Vector3` (float32), so any "true" high-speed travel will need its own
  representation regardless.
