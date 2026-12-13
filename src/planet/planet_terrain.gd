class_name PlanetTerrain
extends RefCounted
## The shape of a planet, independent of how it is drawn or collided with.
##
## Mesh generation and collision queries must agree: if collision used a
## different noise instance, the ship would rest a few metres off the visible
## ground or sink into it. Both call [method surface_radius_at] on the same
## instance, so the surface the player sees is the surface they land on.

var seed_value: int
var radius: float
var displacement: float
var frequency: float

var _noise: FastNoiseLite


func _init(
	p_seed: int = 0,
	p_radius: float = 1000.0,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6
) -> void:
	seed_value = p_seed
	radius = p_radius
	displacement = p_displacement
	frequency = p_frequency

	_noise = FastNoiseLite.new()
	_noise.seed = p_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = p_frequency


## Radius of the surface along [param direction], measured from the centre.
## [param direction] need not be normalised; it is treated as a bearing only.
func surface_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	return radius * (1.0 + _noise.get_noise_3dv(direction.normalized()) * displacement)


## Height of the surface above the mean radius along [param direction].
func elevation_at(direction: Vector3) -> float:
	return surface_radius_at(direction) - radius
