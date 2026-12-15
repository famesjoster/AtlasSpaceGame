class_name Galaxy
extends RefCounted
## A seeded catalogue of star systems, positioned in galactic space.
##
## These are the stars you see in the sky. Each is a destination with its own
## system seed, so jumping to one builds a system nobody has visited before.
## Positions are in metres at galactic scale - far beyond float32, which is
## why [SpacePos] exists.

class Star:
	var display_name := "Star"
	var position: SpacePos = SpacePos.new()
	var system_seed := 0
	var colour := Color(1.0, 0.86, 0.55)

var stars: Array[Star] = []

const SPACING := 2.0e16


static func generate(count: int, seed_value: int) -> Galaxy:
	var galaxy := Galaxy.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var radius := SPACING * 6.0

	for index in range(count):
		var star := Star.new()
		star.system_seed = seed_value * 31 + index * 7919
		star.display_name = _star_name(star.system_seed)
		# A point in a flattened sphere, so the map reads as a disc.
		var x := rng.randf_range(-1.0, 1.0)
		var y := rng.randf_range(-1.0, 1.0) * 0.35
		var z := rng.randf_range(-1.0, 1.0)
		var dir := Vector3(x, y, z).normalized()
		var distance := radius * pow(rng.randf(), 1.0 / 3.0)
		star.position = SpacePos.new(dir.x * distance, dir.y * distance, dir.z * distance)
		star.colour = STAR_COLOURS[rng.randi_range(0, STAR_COLOURS.size() - 1)]
		galaxy.stars.append(star)
	return galaxy


const STAR_COLOURS := [
	Color(1.00, 0.86, 0.55),
	Color(0.85, 0.90, 1.00),
	Color(1.00, 0.70, 0.45),
	Color(0.75, 0.95, 0.95),
	Color(1.00, 0.78, 0.60),
]

const _SYLLABLES := ["Al", "Be", "Ca", "Den", "Er", "Fal", "Gor", "Hal", "Ix", "Jo",
	"Kal", "Lum", "Mir", "Nox", "Or", "Pax", "Quen", "Ras", "Sol", "Tor", "Ul", "Vex", "Wyn", "Xan", "Yr", "Zel"]


static func _star_name(seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var first: String = _SYLLABLES[rng.randi_range(0, _SYLLABLES.size() - 1)]
	var second: String = _SYLLABLES[rng.randi_range(0, _SYLLABLES.size() - 1)]
	var number := rng.randi_range(1, 99)
	return "%s%s %d" % [first, second.to_lower(), number]


## The star nearest a galactic position, and its distance.
func nearest(position: SpacePos) -> Dictionary:
	var best: Star = null
	var best_distance := INF
	for star in stars:
		var distance := position.distance_to(star.position)
		if distance < best_distance:
			best_distance = distance
			best = star
	return {"star": best, "distance": best_distance}
