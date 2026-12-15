class_name StarSystem
extends RefCounted
## A star system: everything that can be flown to, landed on or orbited.
##
## The world is described by a system, not by a single planet. A system holds a
## star and any number of bodies on orbits around it or around each other.
##
## Orbits are static: positions are resolved once when the system is built.
## Dynamic orbits are a later problem; what matters here is that the system
## has a centre and a shape.

var display_name := "Unnamed System"

var system_seed := 0

var bodies: Array[CelestialBodyDef] = []

## Index into [member bodies] of the star, or -1 if the system has no star.
var star_index := -1

## Where the player starts, in absolute coordinates.
var spawn_position: SpacePos = SpacePos.new()

## Direction the ship should face on spawn (towards the primary).
var spawn_facing: Vector3 = Vector3.FORWARD


## A four-body system: a star, one large planet, one moon of that planet, and
## one distant planet. Orbit phases are jittered from [param seed_value] so
## different seeds give different layouts, deterministically.
static func demo_system(seed_value: int) -> StarSystem:
	var system := StarSystem.new()
	system.display_name = "Atlas"
	system.system_seed = seed_value

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	# --- The star, fixed at the origin ---------------------------------
	var star := CelestialBodyDef.new()
	star.display_name = "Atlas"
	star.body_type = CelestialBodyDef.BodyType.STAR
	star.body_seed = seed_value
	star.radius = 300000.0
	star.surface_gravity = 60.0
	star.abs_pos = SpacePos.new()
	star.influence_radius = star.radius * 4.0
	star.orbit_parent = -1
	system.bodies.append(star)
	system.star_index = 0

	# --- Primary planet on a large orbit around the star ---------------
	var primary := CelestialBodyDef.new()
	primary.display_name = "Terra Nova"
	primary.body_type = CelestialBodyDef.BodyType.PLANET
	var used_types := {}
	primary.body_seed = _seed_for_unused_type(seed_value, used_types)
	primary.surface_gravity = PlanetProfile.from_seed(primary.body_seed).surface_gravity_for(primary.radius)
	primary.radius = 40000.0
	primary.orbit_parent = system.star_index
	primary.orbit_radius = 3000000.0
	primary.orbit_phase = rng.randf_range(0.0, TAU)
	primary.influence_radius = primary.radius * 5.0
	system.bodies.append(primary)

	# --- Moon of the primary, close enough to be a landmark ------------
	var moon := CelestialBodyDef.new()
	moon.display_name = "Sable"
	moon.body_type = CelestialBodyDef.BodyType.MOON
	moon.body_seed = _seed_for_unused_type(seed_value + 1013, used_types)
	moon.surface_gravity = PlanetProfile.from_seed(moon.body_seed).surface_gravity_for(moon.radius)
	moon.radius = 8000.0
	moon.orbit_parent = 1
	moon.orbit_radius = 260000.0
	moon.orbit_phase = rng.randf_range(-0.9, -0.2)
	moon.orbit_inclination = rng.randf_range(-0.15, 0.15)
	moon.influence_radius = maxf(moon.radius * 5.0, 40000.0)
	system.bodies.append(moon)

	# --- A distant planet around the same star -------------------------
	var distant := CelestialBodyDef.new()
	distant.display_name = "Ember"
	distant.body_type = CelestialBodyDef.BodyType.PLANET
	# One ringed world in the demo so the ring system is visible somewhere.
	distant.body_seed = _seed_for_unused_type(seed_value + 2026, used_types, true)
	distant.surface_gravity = PlanetProfile.from_seed(distant.body_seed).surface_gravity_for(distant.radius)
	distant.radius = 3000.0
	distant.orbit_parent = system.star_index
	distant.orbit_radius = 6000000.0
	distant.orbit_phase = rng.randf_range(0.0, TAU)
	distant.influence_radius = maxf(distant.radius * 5.0, 40000.0)
	system.bodies.append(distant)

	_resolve_orbits(system)

	# Start in orbit above the primary, on the side facing away from the star,
	# so the planet is front-lit wherever the orbit phase happens to put it.
	var to_primary := Vector3(
		primary.abs_pos.x - star.abs_pos.x,
		primary.abs_pos.y - star.abs_pos.y,
		primary.abs_pos.z - star.abs_pos.z
	).normalized()
	var start_radius := primary.radius * 3.5
	# Spawn on the star-facing side of the primary: the star is then behind the
	# camera and the planet is front-lit, whichever way the orbit phase points.
	system.spawn_position = SpacePos.new(
		primary.abs_pos.x - to_primary.x * start_radius,
		primary.abs_pos.y - to_primary.y * start_radius,
		primary.abs_pos.z - to_primary.z * start_radius
	)
	system.spawn_facing = to_primary
	return system


## Finds a seed near [param base_seed] whose planet type has not been used yet.
## Without this the demo system can easily produce two Rocky worlds, and then
## diversity is implemented but invisible.
static func _seed_for_unused_type(
	base_seed: int, used_types: Dictionary, want_rings: bool = false
) -> int:
	for attempt in range(512):
		var candidate := base_seed + attempt * 7919
		var profile := PlanetProfile.from_seed(candidate)
		if want_rings and not profile.has_rings:
			continue
		if not used_types.has(profile.type_name):
			used_types[profile.type_name] = true
			return candidate
	used_types[PlanetProfile.from_seed(base_seed).type_name] = true
	return base_seed


## Resolves each body's position from its orbital elements. Parents must
## appear earlier in the list than their children.
static func _resolve_orbits(system: StarSystem) -> void:
	for index in range(system.bodies.size()):
		var body := system.bodies[index]
		if body.orbit_parent < 0 or body.orbit_parent >= index:
			continue
		var parent := system.bodies[body.orbit_parent]
		var x := cos(body.orbit_phase) * body.orbit_radius
		var z := sin(body.orbit_phase) * body.orbit_radius
		var lift := sin(body.orbit_inclination) * body.orbit_radius * 0.2
		body.abs_pos = SpacePos.new(
			parent.abs_pos.x + x,
			parent.abs_pos.y + lift,
			parent.abs_pos.z + z
		)


## Absolute position of the system's star, or null if it has none.
func star_position() -> SpacePos:
	if star_index < 0 or star_index >= bodies.size():
		return null
	return bodies[star_index].abs_pos


## Index of the largest body, used as the fallback centre for anything that
## expects one (spawn framing, orientation).
func primary_index() -> int:
	if star_index >= 0:
		return star_index
	return 0
