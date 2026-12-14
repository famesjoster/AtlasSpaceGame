class_name PlanetTerrain
extends RefCounted
## The shape of a planet, independent of how it is drawn or collided with.
##
## Two different surfaces exist and must not be confused:
##
## - [method surface_radius_at] is the *analytic* noise surface. Mesh vertices
##   are placed on it.
## - [method collision_radius_at] is the *drawn* surface: the flat triangles
##   between those vertices, interpolated exactly as the GPU draws them.
##
## Collision must use the second one. A chord between two vertices cuts inside
## a smooth surface, so resolving against the analytic surface leaves the ship
## hovering above the visible ground - measured at up to 18 m on a 3000 m
## planet, which reads as a bug in a game about landing.

var seed_value: int
var radius: float
var displacement: float
var frequency: float
var segments: int
var rings: int

var _noise: FastNoiseLite


func _init(
	p_seed: int = 0,
	p_radius: float = 1000.0,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_segments: int = 64,
	p_rings: int = 32
) -> void:
	reconfigure(p_seed, p_radius, p_displacement, p_frequency, p_segments, p_rings)


## Reconfigures in place. Mutating rather than replacing matters: the world
## shares this instance with the body's collision handle, and replacing it
## would leave collision following the old planet.
func reconfigure(
	p_seed: int,
	p_radius: float,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_segments: int = 64,
	p_rings: int = 32
) -> void:
	seed_value = p_seed
	radius = p_radius
	displacement = p_displacement
	frequency = p_frequency
	segments = maxi(p_segments, 3)
	rings = maxi(p_rings, 2)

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
##
## This is what landing resolves against, so the ship rests on the visible
## ground rather than on the idealised surface inside it.
##
## Note this is a ray/plane intersection, not an interpolation of the corner
## radii: interpolating radius and then projecting along the bearing does not
## land on the triangle's plane at all, and was measured up to 117 m off on a
## 3000 m planet with a coarse mesh.
func collision_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	var dir := direction.normalized()

	var polar := acos(clampf(dir.y, -1.0, 1.0))
	var lon := atan2(dir.z, dir.x)
	if lon < 0.0:
		lon += TAU

	var row := minf(polar / PI * float(rings), float(rings) - 1e-6)
	var col := fposmod(lon / TAU * float(segments), float(segments))

	var r0 := int(floor(row))
	var s0 := int(floor(col))
	var u := row - float(r0)
	var v := col - float(s0)
	var r1 := r0 + 1
	var s1 := (s0 + 1) % segments

	var top_left := _corner_point(r0, s0)
	var bottom_right := _corner_point(r1, s1)

	var p0: Vector3
	var p1: Vector3
	var p2: Vector3
	# The quad is split along the top-left to bottom-right diagonal, matching
	# PlanetGen.build_mesh(); v >= u selects the upper-right triangle.
	if v >= u:
		p0 = top_left
		p1 = bottom_right
		p2 = _corner_point(r0, s1)
	else:
		p0 = top_left
		p1 = _corner_point(r1, s0)
		p2 = bottom_right

	var plane_normal := (p1 - p0).cross(p2 - p0)
	var denominator := dir.dot(plane_normal)
	if absf(denominator) < 1e-12:
		# Degenerate triangle (a pole sliver). Fall back to the smooth surface.
		return surface_radius_at(dir)

	var distance := p0.dot(plane_normal) / denominator
	if distance <= 0.0:
		return surface_radius_at(dir)
	return distance


## Position of a grid vertex, using exactly the directions build_mesh() uses,
## including the pinned poles.
func _corner_point(row: int, col: int) -> Vector3:
	var dir: Vector3
	if row <= 0:
		dir = Vector3(0.0, 1.0, 0.0)
	elif row >= rings:
		dir = Vector3(0.0, -1.0, 0.0)
	else:
		var polar := PI * float(row) / float(rings)
		var lon := TAU * float(col) / float(segments)
		dir = Vector3(
			sin(polar) * cos(lon),
			cos(polar),
			sin(polar) * sin(lon),
		).normalized()
	return dir * surface_radius_at(dir)
