class_name CubeSphere
extends RefCounted
## Maps between directions on a sphere and a cube's six faces.
##
## A lat/long sphere is the wrong parameterisation for a planet: triangles
## collapse to slivers at the poles, so the poles need special handling, and
## triangle size varies wildly with latitude. A cube-sphere has six square
## faces, each subdivided uniformly, so every triangle is about the same size
## and there are no special cases at the poles.
##
## This is also the natural structure for level-of-detail: each face can be
## subdivided independently into patches that follow the camera, which is the
## next step after this one.

const FACE_COUNT := 6

## Outward normal of each face.
const NORMALS := [
	Vector3(1.0, 0.0, 0.0),   # 0: +X
	Vector3(-1.0, 0.0, 0.0),  # 1: -X
	Vector3(0.0, 1.0, 0.0),   # 2: +Y
	Vector3(0.0, -1.0, 0.0),  # 3: -Y
	Vector3(0.0, 0.0, 1.0),   # 4: +Z
	Vector3(0.0, 0.0, -1.0),  # 5: -Z
]

## First tangent of each face, for the u coordinate.
const AXIS_U := [
	Vector3(0.0, 0.0, -1.0),  # +X
	Vector3(0.0, 0.0, 1.0),   # -X
	Vector3(1.0, 0.0, 0.0),   # +Y
	Vector3(1.0, 0.0, 0.0),   # -Y
	Vector3(1.0, 0.0, 0.0),   # +Z
	Vector3(-1.0, 0.0, 0.0),  # -Z
]

## Second tangent of each face, for the v coordinate.
const AXIS_V := [
	Vector3(0.0, 1.0, 0.0),   # +X
	Vector3(0.0, 1.0, 0.0),   # -X
	Vector3(0.0, 0.0, 1.0),   # +Y
	Vector3(0.0, 0.0, -1.0),  # -Y
	Vector3(0.0, 1.0, 0.0),   # +Z
	Vector3(0.0, 1.0, 0.0),   # -Z
]


## Direction for a point on a face, with u and v in -1..1.
##
## The cube point is normalised onto the sphere, so faces bulge outward
## towards their corners.
static func face_uv_to_direction(face: int, u: float, v: float) -> Vector3:
	var clamped_face := clampi(face, 0, FACE_COUNT - 1)
	var point: Vector3 = (
		NORMALS[clamped_face]
		+ AXIS_U[clamped_face] * u
		+ AXIS_V[clamped_face] * v
	)
	return point.normalized()


## Face and local coordinates of a direction.
##
## Returns a Vector3 of (face, u, v) with u and v in -1..1. A Vector3 is used
## rather than a small type because this is called per collision query.
static func direction_to_face_uv(direction: Vector3) -> Vector3:
	if direction.length_squared() < 1e-12:
		return Vector3(2.0, 0.0, 0.0)

	var dir := direction.normalized()
	var ax := absf(dir.x)
	var ay := absf(dir.y)
	var az := absf(dir.z)

	var face: int
	if ax >= ay and ax >= az:
		face = 0 if dir.x > 0.0 else 1
	elif ay >= az:
		face = 2 if dir.y > 0.0 else 3
	else:
		face = 4 if dir.z > 0.0 else 5

	# Project onto the face plane: divide out the component along the normal.
	var divisor := dir.dot(NORMALS[face])
	if absf(divisor) < 1e-9:
		return Vector3(float(face), 0.0, 0.0)
	var u := dir.dot(AXIS_U[face]) / divisor
	var v := dir.dot(AXIS_V[face]) / divisor
	return Vector3(float(face), u, v)


## Grid coordinate of subdivision [param index] out of [param resolution],
## in the range -1..1.
static func grid_coordinate(index: int, resolution: int) -> float:
	if resolution <= 0:
		return -1.0
	return -1.0 + 2.0 * float(index) / float(resolution)
