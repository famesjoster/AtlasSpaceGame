class_name AtmosphereProfile
extends RefCounted
## A world's atmosphere, derived from what it is made of.
##
## Composition is given as gas fractions; the visual colour is a weighted mix
## of per-gas scattering colours. Nothing here is a hand-picked skybox: the
## tint is an emergent property of the gas mixture and its density.
##
## "Bending" is modelled as scattering/opacity, not refraction: what a camera
## sees through the atmosphere is its scattering colour blended in with an
## alpha that falls off exponentially with altitude.

const GAS_COLOURS := {
	"n2": Color(0.42, 0.60, 1.00),
	"o2": Color(0.50, 0.70, 1.00),
	"co2": Color(1.00, 0.62, 0.40),
	"ch4": Color(0.45, 1.00, 0.80),
	"water": Color(0.75, 0.85, 1.00),
	"dust": Color(0.90, 0.75, 0.52),
}

## Gas mole fractions. Empty means no atmosphere.
var composition: Dictionary = {}

## Surface density, 0 = vacuum. Roughly Earth = 1.0.
var density := 0.0

## Height over which density falls by 1/e, in metres.
var scale_height := 8000.0

## Colour that light picks up passing through this gas mixture.
var scatter_colour := Color(0.42, 0.60, 1.00)

## Fraction of the surface hidden by clouds. Clouds mask the tint on approach.
var cloud_cover := 0.0


static func from_composition(
	comp: Dictionary, p_density: float, p_scale_height: float, cloud_cover: float = 0.0
) -> AtmosphereProfile:
	var atmosphere := AtmosphereProfile.new()
	atmosphere.composition = comp
	atmosphere.density = p_density
	atmosphere.scale_height = p_scale_height
	atmosphere.cloud_cover = cloud_cover

	var total := 0.0
	var mixed := Color(0.0, 0.0, 0.0)
	for gas: String in comp:
		var weight: float = comp[gas]
		total += weight
		if GAS_COLOURS.has(gas):
			mixed += GAS_COLOURS[gas] * weight
	if total > 0.0:
		atmosphere.scatter_colour = Color(mixed.r / total, mixed.g / total, mixed.b / total)
	return atmosphere


## True when there is effectively no air.
func is_vacuum() -> bool:
	return density <= 0.0


## Column density above [param altitude], falling off exponentially.
func optical_depth(altitude: float) -> float:
	if is_vacuum():
		return 0.0
	return density * exp(-maxf(altitude, 0.0) / maxf(scale_height, 1.0))


## How strongly the view is tinted at [param altitude].
##
## A thin wash, not a wash-out: at the surface a dense Earth-like atmosphere
## tints about 22% and the scale never exceeds 35%. The first version used the
## optical depth directly and capped it at 0.85, which painted the whole screen
## flat blue and hid the terrain.
func haze_alpha(altitude: float) -> float:
	return clampf(optical_depth(altitude) * 0.22, 0.0, 0.35)


## How far the visible tint is shifted by clouds: 0 = all atmosphere, 1 = all
## cloud. Clouds are a pale grey-white that masks the scattering colour.
func cloud_mask() -> float:
	return clampf(cloud_cover, 0.0, 1.0)


## Final tint colour seen at [param altitude] and the alpha to draw it with.
func tint_at(altitude: float) -> Color:
	var alpha := haze_alpha(altitude)
	if alpha <= 0.0:
		return Color(0.0, 0.0, 0.0, 0.0)
	var cloud := cloud_mask()
	var colour := scatter_colour.lerp(Color(0.86, 0.88, 0.92), cloud)
	return Color(colour.r, colour.g, colour.b, alpha * (1.0 - cloud * 0.35))
