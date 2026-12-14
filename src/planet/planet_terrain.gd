class_name PlanetTerrain
extends RefCounted
## The shape of a planet, independent of how it is drawn or collided with.
##
## Two different surfaces exist and must not be confused:
##
## - [method surface_radius_at] is the *analytic* noise surface. Mesh vertices
##   are placed on it.
## - [method collision_radius_at] is the *drawn* surface: the flat triangles
##   between those vertices.
##
## Collision must use the second one. A chord between two vertices cuts inside
## a smooth surface, so resolving against the analytic surface leaves the ship
## hovering above the visible ground.
##
## The grid is a cube-sphere: six faces, each an [member resolution] x
## [member resolution] grid of quads. That gives uniform triangle size and no
## polar degeneracy, and it is the structure that per-patch LOD will subdivide.

var seed_value: int
var radius: float
var displacement: float
var frequency: float

## Subdivisions per face edge. Higher is more detail and more triangles.
var resolution: int

var _noise: FastNoiseLite


func _init(
	p_seed: int = 0,
	p_radius: float = 1000.0,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_resolution: int = 24
) -> void:
	reconfigure(p_seed, p_radius, p_displacement, p_frequency, p_resolution)


## Reconfigures in place. Mutating rather than replacing matters: the world
## shares this instance with the body's collision handle, and replacing it
## would leave collision following the old planet.
func reconfigure(
	p_seed: int,
	p_radius: float,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_resolution: int = 24
) -> void:
	seed_value = p_seed
	radius = p_radius
	displacement = p_displacement
	frequency = p_frequency
	resolution = maxi(p_resolution, 1)

	_noise = FastNoiseLite.new()
	_noise.seed = p_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = p_frequency


## Radius of the smooth noise surface along [param direction]. Vertices are
## placed here; this is not what the player sees between vertices.
func surface_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	return radius * (1.0 + _noise.get_noise_3dv(direction.normalized()) * displacement)


## Height of the smooth surface above the mean radius.
func elevation_at(direction: Vector3) -> float:
	return surface_radius_at(direction) - radius


## Radius of the surface that is actually drawn along [param direction]:
## the intersection of that bearing with the triangle covering it.
func collision_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	var dir := direction.normalized()

	var face_uv := CubeSphere.direction_to_face_uv(dir)
	var face := int(face_uv.x)
	var coord_u := face_uv.y
	var coord_v := face_uv.z

	var cell_u := int(floor((coord_u + 1.0) * 0.5 * float(resolution)))
	var cell_v := int(floor((coord_v + 1.0) * 0.5 * float(resolution)))
	cell_u = clampi(cell_u, 0, resolution - 1)
	cell_v = clampi(cell_v, 0, resolution - 1)

	var u0 := CubeSphere.grid_coordinate(cell_u, resolution)
	var u1 := CubeSphere.grid_coordinate(cell_u + 1, resolution)
	var v0 := CubeSphere.grid_coordinate(cell_v, resolution)
	var v1 := CubeSphere.grid_coordinate(cell_v + 1, resolution)

	var frac_u := clampf((coord_u - u0) / maxf(u1 - u0, 1e-9), 0.0, 1.0)
	var frac_v := clampf((coord_v - v0) / maxf(v1 - v0, 1e-9), 0.0, 1.0)

	var p00 := _corner_point(face, u0, v0)
	var p10 := _corner_point(face, u1, v0)
	var p01 := _corner_point(face, u0, v1)
	var p11 := _corner_point(face, u1, v1)

	# The quad is split along the p00-p11 diagonal, matching build_mesh().
	var a: Vector3
	var b: Vector3
	var c: Vector3
	if frac_v <= frac_u:
		a = p00
		b = p10
		c = p11
	else:
		a = p00
		b = p11
		c = p01

	var plane_normal := (b - a).cross(c - a)
	var denominator := dir.dot(plane_normal)
	if absf(denominator) < 1e-12:
		return surface_radius_at(dir)

	var distance := a.dot(plane_normal) / denominator
	if distance <= 0.0:
		return surface_radius_at(dir)
	return distance


## Position of a grid vertex on a face.
func _corner_point(face: int, u: float, v: float) -> Vector3:
	var dir := CubeSphere.face_uv_to_direction(face, u, v)
	return dir * surface_radius_at(dir)
