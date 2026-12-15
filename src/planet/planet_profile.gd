class_name PlanetProfile
extends RefCounted
## What kind of world a planet is: its palette, its relief, and whether it has
## oceans.
##
## Derived deterministically from the planet's seed, so a body always looks the
## same for a given seed and different bodies look different.
##
## The profile feeds both rendering and collision: [member sea_level] flattens
## the surface radius, so the ocean is a real surface you can land on rather
## than a colour painted on a bumpy rock.

const TYPE_ROCKY := "Rocky"
const TYPE_ICY := "Icy"
const TYPE_DESERT := "Desert"
const TYPE_OCEAN := "Ocean"

var type_name := TYPE_ROCKY

var color_low := Color(0.24, 0.23, 0.28)
var color_mid := Color(0.47, 0.44, 0.41)
var color_high := Color(0.78, 0.76, 0.72)
var water_color := Color(0.08, 0.20, 0.42)

## Normalised elevation below which the surface is ocean, or -1 for no ocean.
var sea_level := -1.0

## Fraction of the radius that relief displaces the surface.
var displacement := 0.02

## Base noise frequency, and how many fractal octaves carry the detail.
var frequency := 12.0
var octaves := 5

var slope_color := Color(0.30, 0.29, 0.33)

## Surface gravity before the radius scale is applied, m/s^2.
var gravity := 9.8

## The world's atmosphere, or a vacuum profile.
var atmosphere: AtmosphereProfile = AtmosphereProfile.new()

## The world's life.
var life: LifeProfile = LifeProfile.new()

## Whether the world has a ring system, and its colour.
var has_rings := false
var ring_colour := Color(0.72, 0.68, 0.62)
var ring_inner := 1.5
var ring_outer := 2.4


static func default_profile() -> PlanetProfile:
	return PlanetProfile.new()


## Builds the profile for a body. The same seed always gives the same profile.
static func from_seed(seed_value: int) -> PlanetProfile:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 2654435761 + 12345

	var profile := PlanetProfile.new()
	var roll := rng.randf()
	if roll < 0.38:
		profile._make_rocky(rng)
	elif roll < 0.60:
		profile._make_icy(rng)
	elif roll < 0.80:
		profile._make_desert(rng)
	else:
		profile._make_ocean(rng)
	profile.life = LifeProfile.from_seed(seed_value, profile.type_name)
	if profile.life.has_vegetation():
		# Vegetated land shifts green; water and the base palette stay.
		profile.color_mid = profile.color_mid.lerp(profile.life.vegetation_colour(), 0.7)
		profile.color_low = profile.color_low.lerp(profile.life.vegetation_colour() * 0.8, 0.4)
	return profile


## Roughly one world in six gets a ring system. Inner and outer radii are in
## units of the planet radius, so rings scale with the body.
func _set_rings(rng: RandomNumberGenerator) -> void:
	has_rings = rng.randf() < 0.16
	if not has_rings:
		return
	ring_colour = Color(0.72, 0.68, 0.62).lerp(Color(0.85, 0.82, 0.74), rng.randf())
	ring_inner = rng.randf_range(1.35, 1.6)
	ring_outer = ring_inner + rng.randf_range(0.7, 1.1)


func _make_rocky(rng: RandomNumberGenerator) -> void:
	_set_rings(rng)
	type_name = TYPE_ROCKY
	var tint := rng.randf_range(-0.04, 0.04)
	color_low = Color(0.24, 0.23, 0.28) + Color(tint, tint, tint)
	color_mid = Color(0.47, 0.44, 0.41) + Color(tint, tint, tint)
	color_high = Color(0.78, 0.76, 0.72)
	displacement = rng.randf_range(0.018, 0.030)
	frequency = rng.randf_range(10.0, 15.0)
	octaves = 5
	sea_level = -1.0
	gravity = rng.randf_range(8.5, 11.0)
	if rng.randf() < 0.25:
		atmosphere = AtmosphereProfile.new()  # airless
	else:
		atmosphere = AtmosphereProfile.from_composition(
			{"n2": 0.78, "o2": 0.21}, rng.randf_range(0.5, 1.0),
			rng.randf_range(6000.0, 9000.0), rng.randf_range(0.0, 0.35)
		)


func _make_icy(rng: RandomNumberGenerator) -> void:
	_set_rings(rng)
	type_name = TYPE_ICY
	var tint := rng.randf_range(-0.03, 0.03)
	color_low = Color(0.42, 0.52, 0.64) + Color(tint, tint, tint)
	color_mid = Color(0.68, 0.78, 0.88)
	color_high = Color(0.92, 0.96, 1.0)
	displacement = rng.randf_range(0.012, 0.022)
	frequency = rng.randf_range(8.0, 13.0)
	octaves = 5
	sea_level = -1.0
	gravity = rng.randf_range(5.0, 7.5)
	atmosphere = AtmosphereProfile.from_composition(
		{"ch4": 0.6, "n2": 0.4}, rng.randf_range(0.05, 0.18),
		rng.randf_range(4000.0, 7000.0), rng.randf_range(0.0, 0.2)
	)


func _make_desert(rng: RandomNumberGenerator) -> void:
	_set_rings(rng)
	type_name = TYPE_DESERT
	var tint := rng.randf_range(-0.04, 0.04)
	color_low = Color(0.42, 0.28, 0.17) + Color(tint, tint * 0.5, 0.0)
	color_mid = Color(0.66, 0.46, 0.27)
	color_high = Color(0.88, 0.75, 0.55)
	displacement = rng.randf_range(0.015, 0.026)
	frequency = rng.randf_range(11.0, 17.0)
	octaves = 5
	sea_level = -1.0
	gravity = rng.randf_range(7.0, 9.5)
	atmosphere = AtmosphereProfile.from_composition(
		{"co2": 0.85, "dust": 0.15}, rng.randf_range(0.2, 0.6),
		rng.randf_range(7000.0, 11000.0), rng.randf_range(0.0, 0.15)
	)


func _make_ocean(rng: RandomNumberGenerator) -> void:
	_set_rings(rng)
	type_name = TYPE_OCEAN
	color_low = Color(0.18, 0.30, 0.26)
	color_mid = Color(0.38, 0.46, 0.34)
	color_high = Color(0.72, 0.72, 0.66)
	water_color = Color(0.06, 0.18, 0.38).lerp(Color(0.10, 0.28, 0.45), rng.randf())
	displacement = rng.randf_range(0.016, 0.026)
	frequency = rng.randf_range(8.0, 12.0)
	octaves = 5
	sea_level = rng.randf_range(0.05, 0.25)
	gravity = rng.randf_range(10.0, 13.0)
	atmosphere = AtmosphereProfile.from_composition(
		{"n2": 0.62, "o2": 0.28, "water": 0.10}, rng.randf_range(0.8, 1.3),
		rng.randf_range(7000.0, 9500.0), rng.randf_range(0.2, 0.7)
	)


## Colour for a normalised elevation (-1 basin .. +1 peak). Below sea level
## this is water, which is what makes an ocean read as an ocean.
func colour_for(elevation: float) -> Color:
	if sea_level >= 0.0 and elevation <= sea_level + 1e-4:
		return water_color
	var t := clampf((elevation + 1.0) * 0.5, 0.0, 1.0)
	if t < 0.5:
		return color_low.lerp(color_mid, t * 2.0)
	return color_mid.lerp(color_high, (t - 0.5) * 2.0)


## Gravity at this world's surface, m/s^2.
##
## Deliberately not physical: a real 40 km body would have almost no gravity.
## This scales the type's gravity with size so small rocks are noticeably
## lighter to walk on than large planets, and everything stays playable.
func surface_gravity_for(radius: float) -> float:
	var scale := clampf(sqrt(radius / 40000.0), 0.25, 1.0)
	return gravity * scale


## Rough representative colour, for impostors and anything that only needs one.
## Haze from the atmosphere shifts it, so a distant world's proxy shows its air
## as well as its ground.
func average_colour() -> Color:
	var base := color_mid
	if not atmosphere.is_vacuum():
		var haze := atmosphere.scatter_colour
		var weight := clampf(atmosphere.density * 0.25, 0.0, 0.4)
		return base.lerp(haze, weight)
	return base


func _to_string() -> String:
	return "PlanetProfile(%s)" % type_name
