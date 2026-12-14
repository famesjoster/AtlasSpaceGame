class_name PlanetPatch
extends RefCounted
## One square patch of a cube-sphere face at some level of the quadtree.
##
## Coordinates are face-local (u, v) in -1..1. The root patch covers a whole
## face at level 0; each level halves both extents, so a level L patch spans
## 2 / 2^L in each axis.

var face: int
var level: int
var u0: float
var v0: float
var u1: float
var v1: float


func _init(
	p_face: int = 0,
	p_level: int = 0,
	p_u0: float = -1.0,
	p_v0: float = -1.0,
	p_u1: float = 1.0,
	p_v1: float = 1.0
) -> void:
	face = p_face
	level = p_level
	u0 = p_u0
	v0 = p_v0
	u1 = p_u1
	v1 = p_v1


func center_u() -> float:
	return (u0 + u1) * 0.5


func center_v() -> float:
	return (v0 + v1) * 0.5


func center_direction() -> Vector3:
	return CubeSphere.face_uv_to_direction(face, center_u(), center_v())


## Approximate edge length of this patch on a sphere of [param radius], in
## metres. A cube face spans a quarter turn, so a full-face patch (extent 2)
## corresponds to a quarter great circle.
func edge_length(radius: float) -> float:
	return radius * (PI * 0.25) * (u1 - u0)


## Whether a face-local coordinate falls inside this patch. Bounds are
## half-open so exactly one leaf owns a point on a shared edge.
func contains_coord(coord_u: float, coord_v: float) -> bool:
	if coord_u < u0 or coord_u >= u1:
		return false
	if coord_v < v0 or coord_v >= v1:
		return false
	return true


## Direction of grid point (i, j) within this patch, for a patch mesh with
## [param grid] quads per edge.
func grid_direction(i: int, j: int, grid: int) -> Vector3:
	var coord_u := u0 + (u1 - u0) * float(i) / float(grid)
	var coord_v := v0 + (v1 - v0) * float(j) / float(grid)
	return CubeSphere.face_uv_to_direction(face, coord_u, coord_v)


## The four child patches, ordered top-left, top-right, bottom-left,
## bottom-right.
func subdivide() -> Array:
	var mid_u := center_u()
	var mid_v := center_v()
	return [
		PlanetPatch.new(face, level + 1, u0, v0, mid_u, mid_v),
		PlanetPatch.new(face, level + 1, mid_u, v0, u1, mid_v),
		PlanetPatch.new(face, level + 1, u0, mid_v, mid_u, v1),
		PlanetPatch.new(face, level + 1, mid_u, mid_v, u1, v1),
	]


func _to_string() -> String:
	return "Patch(face=%d L%d u%.3f..%.3f v%.3f..%.3f)" % [face, level, u0, u1, v0, v1]
