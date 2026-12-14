class_name PlanetLOD
extends RefCounted
## Chooses which quadtree patches to draw for a planet.
##
## Each of the six faces starts as one patch and is split while the camera is
## close enough that the patch would show visible faceting. The result is a set
## of leaves that covers the whole sphere exactly once, with fine patches near
## the viewer and coarse ones elsewhere. That is what lets detail underfoot be
## independent of planet size.

## Splitting stops here. With 8 quads per patch edge, level 6 gives quads of
## 2 * radius / (64 * 8) metres, so about 12 m on a 3 km body and 390 m on a
## 100 km body.
const MAX_LEVEL := 6

## Quads per patch edge. Patch cost is constant, so this trades triangle count
## against the number of patches rather than against detail near the camera.
const PATCH_GRID := 8

## A patch splits while the camera is within this multiple of its edge length.
## Higher means more patches and more detail.
const DETAIL_FACTOR := 2.5


## Builds the leaf patch set covering a body.
##
## [param camera] and [param center] are absolute positions; everything else is
## geometry.
static func select_patches(
	camera: SpacePos,
	center: SpacePos,
	radius: float,
	max_level: int = MAX_LEVEL,
	detail_factor: float = DETAIL_FACTOR
) -> Array[PlanetPatch]:
	var leaves: Array[PlanetPatch] = []
	for face in range(CubeSphere.FACE_COUNT):
		_refine(PlanetPatch.new(face, 0), camera, center, radius, max_level, detail_factor, leaves)
	return leaves


static func _refine(
	patch: PlanetPatch,
	camera: SpacePos,
	center: SpacePos,
	radius: float,
	max_level: int,
	detail_factor: float,
	leaves: Array[PlanetPatch]
) -> void:
	if patch.level >= max_level or not _needs_split(patch, camera, center, radius, detail_factor):
		leaves.append(patch)
		return
	for child: PlanetPatch in patch.subdivide():
		_refine(child, camera, center, radius, max_level, detail_factor, leaves)


## Distance from the camera to the patch's centre point on the surface, versus
## how big the patch is there. Split when the camera is close.
static func _needs_split(
	patch: PlanetPatch,
	camera: SpacePos,
	center: SpacePos,
	radius: float,
	detail_factor: float
) -> bool:
	var direction := patch.center_direction()
	var surface_point_x := center.x + direction.x * radius
	var surface_point_y := center.y + direction.y * radius
	var surface_point_z := center.z + direction.z * radius

	var dx := camera.x - surface_point_x
	var dy := camera.y - surface_point_y
	var dz := camera.z - surface_point_z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)

	return distance < patch.edge_length(radius) * detail_factor


## The leaf patch on [param face] covering a face-local coordinate.
##
## Coordinates are nudged just inside the +1 edge first. Patch bounds are
## half-open so a point on a shared edge belongs to exactly one leaf, but a
## direction lying exactly on a face seam can produce a coordinate of +1.0,
## which would then match no patch at all and leave a hole in collision.
static func patch_for(leaves: Array, face: int, coord_u: float, coord_v: float) -> PlanetPatch:
	var u := minf(coord_u, 1.0 - 1e-9)
	var v := minf(coord_v, 1.0 - 1e-9)
	for patch: PlanetPatch in leaves:
		if patch.face != face:
			continue
		if patch.contains_coord(u, v):
			return patch
	return null


## True when the sets of patches in [param a] and [param b] differ.
##
## Used to decide whether a mesh rebuild is needed without hashing geometry.
static func differs(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return true
	for index in range(a.size()):
		var left: PlanetPatch = a[index]
		var right: PlanetPatch = b[index]
		if (
			left.face != right.face
			or left.level != right.level
			or not is_equal_approx(left.u0, right.u0)
			or not is_equal_approx(left.v0, right.v0)
		):
			return true
	return false
