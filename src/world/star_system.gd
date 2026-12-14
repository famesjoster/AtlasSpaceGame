class_name StarSystem
extends RefCounted
## A star system: everything that can be flown to, landed on or orbited.
##
## The world is described by a system, not by a single planet. A system may
## hold zero bodies (deep space), one, or many, and the simulation must not
## assume otherwise. Procedural generation in a later milestone fills this in;
## for now [method demo_system] produces a small hand-picked layout.

var display_name := "Unnamed System"

var system_seed := 0

var bodies: Array[CelestialBodyDef] = []

## Where the player starts, in absolute coordinates.
var spawn_position: SpacePos = SpacePos.new()


## A three-body system: one primary rocky planet, a moon, and an asteroid.
## Positions are jittered from [param seed_value] so different seeds give
## different layouts, deterministically.
static func demo_system(seed_value: int) -> StarSystem:
	var system := StarSystem.new()
	system.display_name = "Atlas"
	system.system_seed = seed_value

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var primary := CelestialBodyDef.new()
	primary.display_name = "Terra Nova"
	primary.body_seed = seed_value
	primary.radius = 40000.0
	primary.abs_pos = SpacePos.new()
	primary.influence_radius = primary.radius * 5.0
	system.bodies.append(primary)

	# Start well out, so the planet reads as a world you approach rather than
	# a floor you are standing on. At 2.5 radii the disc subtends about 33
	# degrees, roughly half the vertical field of view.
	system.spawn_position = SpacePos.new(0.0, 0.0, primary.radius * 3.5)

	# Companion placement is constrained rather than free: the azimuth band has
	# to clear the primary's angular radius (~19.5 degrees from spawn) or the
	# companion hides behind it, stay inside the camera's horizontal field of
	# view (~54 degrees), and land on the sunlit hemisphere. The sun is fixed
	# in world space, so bodies to the left of the primary render as nearly
	# black crescents.
	var companions := [
		{
			"name": "Sable",
			"radius": 8000.0,
			"azimuth": [0.60, 0.72],
			"distance": [230000.0, 300000.0],
			"elevation": [8000.0, 24000.0],
		},
		{
			"name": "Ember",
			"radius": 3000.0,
			"azimuth": [0.80, 0.92],
			"distance": [150000.0, 200000.0],
			"elevation": [-30000.0, -12000.0],
		},
	]
	for index in range(companions.size()):
		var spec: Dictionary = companions[index]
		var body := CelestialBodyDef.new()
		body.display_name = spec["name"]
		body.body_seed = seed_value + (index + 1) * 1013
		body.radius = spec["radius"]
		body.abs_pos = _companion_position(rng, spec)
		body.influence_radius = maxf(body.radius * 5.0, 40000.0)
		system.bodies.append(body)

	return system


## A point ahead of the primary and to the sunlit side, within the camera's
## field of view and clear of the primary's disc.
static func _companion_position(rng: RandomNumberGenerator, spec: Dictionary) -> SpacePos:
	var azimuth_band: Array = spec["azimuth"]
	var distance_band: Array = spec["distance"]
	var elevation_band: Array = spec["elevation"]
	var azimuth := rng.randf_range(azimuth_band[0], azimuth_band[1])
	var distance := rng.randf_range(distance_band[0], distance_band[1])
	var elevation := rng.randf_range(elevation_band[0], elevation_band[1])
	return SpacePos.new(
		sin(azimuth) * distance,
		elevation,
		-cos(azimuth) * distance,
	)


## Absolute position of this system's primary body, or the spawn point if the
## system is empty.
func primary_position() -> SpacePos:
	if bodies.is_empty():
		return spawn_position.copy()
	return bodies[0].abs_pos.copy()
