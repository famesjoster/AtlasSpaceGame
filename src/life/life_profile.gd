class_name LifeProfile
extends RefCounted
## How much life a world has.
##
## A world gets one stage, from lifeless through microbial mats to a
## civilisation. The stage is derived from the planet's seed, its type and the
## global [member abundance] dial, so the same world always has the same life
## and the dial can be turned up while developing.

enum Stage { NONE, MICROBIAL, PLANT, ANIMAL, CIVILISATION }

const STAGE_NAMES := ["Lifeless", "Microbial", "Plant life", "Animal life", "Civilisation"]

## Global probability multiplier. 1.0 is the intended prevalence (most worlds
## lifeless). Raise it while testing so interesting worlds are common.
static var abundance := 1.0

var stage: int = Stage.NONE
var coverage := 0.0


func stage_name() -> String:
	return STAGE_NAMES[stage]


func is_barren() -> bool:
	return stage == Stage.NONE


func has_life() -> bool:
	return stage != Stage.NONE


## Whether the surface should read as vegetated.
func has_vegetation() -> bool:
	return stage >= Stage.PLANT


## Builds the life profile for a world. Deterministic for a given seed.
static func from_seed(seed_value: int, planet_type: String) -> LifeProfile:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 2246822519 + 374761393

	var profile := LifeProfile.new()

	# Base chance of any life, by planet type. Ocean worlds are the most
	# hospitable; ice and desert less so.
	var base_chance := 0.18
	match planet_type:
		PlanetProfile.TYPE_OCEAN:
			base_chance = 0.55
		PlanetProfile.TYPE_DESERT:
			base_chance = 0.15
		PlanetProfile.TYPE_ICY:
			base_chance = 0.10
		_:
			base_chance = 0.28

	var chance := clampf(base_chance * abundance, 0.0, 0.98)
	if rng.randf() > chance:
		return profile

	# Stage within a living world: simple life is common, civilisations rare.
	# Abundance also raises the ceiling a little, not just the presence chance.
	var roll := rng.randf()
	var upgrade := clampf(abundance * 0.1, 0.0, 0.35)
	roll = maxf(0.0, roll - upgrade * 0.25)

	if roll < 0.45:
		profile.stage = Stage.MICROBIAL
	elif roll < 0.78:
		profile.stage = Stage.PLANT
	elif roll < 0.95:
		profile.stage = Stage.ANIMAL
	else:
		profile.stage = Stage.CIVILISATION

	profile.coverage = rng.randf_range(0.15, 0.85)
	return profile


## The colour a vegetated surface shifts towards, for the planet palette.
func vegetation_colour() -> Color:
	if not has_vegetation():
		return Color(0.0, 0.0, 0.0)
	# A generalised chlorophyll green, not tied to Earth's exact shade.
	return Color(0.24, 0.42, 0.20).lerp(Color(0.38, 0.50, 0.24), coverage)
