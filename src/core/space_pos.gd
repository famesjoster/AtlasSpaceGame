class_name SpacePos
extends RefCounted
## An absolute position in metres, stored as three 64-bit floats.
##
## Godot's [Vector3] components are 32-bit floats. That is plenty for a
## room, but at 10 km it has ~1 mm resolution, at 1,000 km ~0.1 m, and at
## 1 AU the value cannot even represent a difference of a few metres. A
## star system spans ~1e11 m, so world positions cannot live in [Vector3].
##
## GDScript's [code]float[/code] is a 64-bit double, so world positions are
## kept here and only converted to [Vector3] relative to a [Frame] for
## rendering. See docs/ARCHITECTURE.md.

var x: float
var y: float
var z: float


func _init(px: float = 0.0, py: float = 0.0, pz: float = 0.0) -> void:
	x = px
	y = py
	z = pz


static func from_vector3(v: Vector3) -> SpacePos:
	return SpacePos.new(v.x, v.y, v.z)


func copy() -> SpacePos:
	return SpacePos.new(x, y, z)


## Returns a new position offset by [param v] metres. Does not mutate.
func translated(v: Vector3) -> SpacePos:
	return SpacePos.new(x + v.x, y + v.y, z + v.z)


## Returns a new position offset by another absolute position. Does not mutate.
func moved_by(other: SpacePos) -> SpacePos:
	return SpacePos.new(x + other.x, y + other.y, z + other.z)


## Offsets this position in place by [param v] metres.
func translate(v: Vector3) -> void:
	x += v.x
	y += v.y
	z += v.z


func distance_to(other: SpacePos) -> float:
	var dx := x - other.x
	var dy := y - other.y
	var dz := z - other.z
	return sqrt(dx * dx + dy * dy + dz * dz)


## Length of the position vector, i.e. distance from the coordinate origin.
func length() -> float:
	return sqrt(x * x + y * y + z * z)


func is_equal_approx(other: SpacePos, epsilon: float = 1e-9) -> bool:
	return (
		absf(x - other.x) <= epsilon
		and absf(y - other.y) <= epsilon
		and absf(z - other.z) <= epsilon
	)


func _to_string() -> String:
	return "SpacePos(%.3f, %.3f, %.3f)" % [x, y, z]
