class_name PlanetTerrain
extends RefCounted
## The shape of a planet, independent of how it is drawn or collided with.
##
## Two different surfaces exist and must not be confused:
##
## - [method surface_radius_at] is the *analytic* noise surface. Mesh vertices
##   are placed on it.
## - [method collision_radius_at] is the *drawn* surface: the flat triangles
##   between those vertices, within the quadtree patch covering that bearing.
##
## Collision must use the second one. A chord between two vertices cuts inside
## a smooth surface, so resolving against the analytic surface leaves the ship
## hovering above the visible ground.

var seed_value: int
var radius: float
var displacement: float
var frequency: float

## The quadtree leaves currently drawn. Collision resolves against these, so
## it always matches the mesh on screen. Empty means "use root patches".
var patches: Array[PlanetPatch] = []

## What kind of world this is: palette, relief, and whether it has oceans.
var profile: PlanetProfile

var _noise: FastNoiseLite


func _init(
	p_seed: int = 0,
	p_radius: float = 1000.0,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_profile: PlanetProfile = null
) -> void:
	reconfigure(p_seed, p_radius, p_displacement, p_frequency, p_profile)


## Reconfigures in place. Mutating rather than replacing matters: the world
## shares this instance with the body's collision handle.
func reconfigure(
	p_seed: int,
	p_radius: float,
	p_displacement: float = 0.02,
	p_frequency: float = 1.6,
	p_profile: PlanetProfile = null
) -> void:
	seed_value = p_seed
	radius = p_radius
	displacement = p_displacement
	frequency = p_frequency
	profile = p_profile if p_profile != null else PlanetProfile.default_profile()
	patches.clear()

	_noise = FastNoiseLite.new()
	_noise.seed = p_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = p_frequency
	# Fractal octaves matter for LOD: a single octave gives one landform per
	# planet and nothing smaller, so close-up terrain looks flat no matter how
	# fine the mesh gets. Octaves put detail at every scale, and the quadtree
	# then resolves the small ones only where the camera can see them.
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 5
	_noise.fractal_lacunarity = 2.0
	_noise.fractal_gain = 0.55


## Replaces the patch set. Does not rebuild the mesh; the caller does that.
func set_patches(new_patches: Array[PlanetPatch]) -> void:
	patches = new_patches


## Radius of the smooth noise surface along [param direction]. Vertices are
## placed here; this is not what the player sees between vertices.
func surface_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	var height := _noise.get_noise_3dv(direction.normalized())
	# An ocean is a flat surface at sea level: clamp the noise, so water is
	# something you can land on rather than paint over a bumpy floor.
	if profile.sea_level >= 0.0 and height < profile.sea_level:
		height = profile.sea_level
	return radius * (1.0 + height * displacement)


## Height of the smooth surface above the mean radius.
func elevation_at(direction: Vector3) -> float:
	return surface_radius_at(direction) - radius


## The leaf patch covering a face-local coordinate, or a root patch when no
## selection has been made yet.
func patch_containing(face: int, coord_u: float, coord_v: float) -> PlanetPatch:
	var patch := PlanetLOD.patch_for(patches, face, coord_u, coord_v)
	if patch != null:
		return patch
	return PlanetPatch.new(face, 0)


## Radius of the surface that is actually drawn along [param direction]:
## the intersection of that bearing with the triangle covering it.
func collision_radius_at(direction: Vector3) -> float:
	if direction.length_squared() < 1e-12:
		return radius
	var dir := direction.normalized()

	var face_uv := CubeSphere.direction_to_face_uv(dir)
	var face := int(face_uv.x)
	var patch := patch_containing(face, face_uv.y, face_uv.z)

	var grid := PlanetLOD.PATCH_GRID
	var frac_u := (face_uv.y - patch.u0) / maxf(patch.u1 - patch.u0, 1e-9)
	var frac_v := (face_uv.z - patch.v0) / maxf(patch.v1 - patch.v0, 1e-9)

	var cell_u := clampi(int(floor(frac_u * float(grid))), 0, grid - 1)
	var cell_v := clampi(int(floor(frac_v * float(grid))), 0, grid - 1)
	var local_u := clampf(frac_u * float(grid) - float(cell_u), 0.0, 1.0)
	var local_v := clampf(frac_v * float(grid) - float(cell_v), 0.0, 1.0)

	var p00 := patch_point(patch, cell_u, cell_v)
	var p10 := patch_point(patch, cell_u + 1, cell_v)
	var p01 := patch_point(patch, cell_u, cell_v + 1)
	var p11 := patch_point(patch, cell_u + 1, cell_v + 1)

	# The quad is split along the p00-p11 diagonal, matching build_mesh().
	var a: Vector3
	var b: Vector3
	var c: Vector3
	if local_v <= local_u:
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


## Position of grid point (i, j) of a patch.
func patch_point(patch: PlanetPatch, i: int, j: int) -> Vector3:
	var dir := patch.grid_direction(i, j, PlanetLOD.PATCH_GRID)
	return dir * surface_radius_at(dir)
