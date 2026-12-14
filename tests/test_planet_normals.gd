extends TestCase
## Verifies planet geometry faces the right way.
##
## Godot treats CLOCKWISE winding as front-facing. If a mesh is emitted
## counter-clockwise, `cull_back` discards the near surface and the player sees
## the inside of the far hemisphere - a planet that looks plausible in a still
## frame but rotates backwards, i.e. "inside out". That shipped once; these
## tests and tools/winding_probe exist to stop it shipping again.
##
## So for a triangle emitted as (a, b, c) with an outward vertex normal:
##   - (b - a) x (c - a) points INWARD (clockwise from outside), and
##   - the stored normal points OUTWARD for lighting.

const RADIUS := 1000.0
const DISPLACEMENT := 0.05
const SEGMENTS := 12
const RINGS := 6


func run() -> void:
	_test_emitted_winding_is_clockwise_from_outside()
	_test_stored_normals_point_outward()
	_test_stored_normals_are_unit_length()


func _arrays() -> Array:
	var terrain := PlanetTerrain.new(55, RADIUS, DISPLACEMENT, 1.6, SEGMENTS, RINGS)
	return PlanetGen.build_mesh(terrain).surface_get_arrays(0)


func _test_emitted_winding_is_clockwise_from_outside() -> void:
	var vertices: PackedVector3Array = _arrays()[Mesh.ARRAY_VERTEX]
	var wrong_way := 0
	var checked := 0
	for i in range(0, vertices.size() - 2, 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		var wound_normal := (b - a).cross(c - a)
		if wound_normal.length() < 1e-9:
			continue
		checked += 1
		var centroid := (a + b + c) / 3.0
		# Front faces must wind so that this normal points inward.
		if wound_normal.normalized().dot(centroid.normalized()) > 0.0:
			wrong_way += 1
	assert_true(checked > 0, "mesh has non-degenerate faces")
	assert_eq(wrong_way, 0, "no face is wound counter-clockwise (checked %d)" % checked)


func _test_stored_normals_point_outward() -> void:
	var arrays := _arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inward := 0
	for i in range(0, vertices.size() - 2, 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		var wound_normal := (b - a).cross(c - a)
		if wound_normal.length() < 1e-9:
			continue
		var centroid := (a + b + c) / 3.0
		# Lighting normals are independent of winding and must face outward.
		if normals[i].dot(centroid.normalized()) < 0.0:
			inward += 1
	assert_eq(inward, 0, "stored normals point away from the planet centre")


func _test_stored_normals_are_unit_length() -> void:
	var normals: PackedVector3Array = _arrays()[Mesh.ARRAY_NORMAL]
	for normal in normals:
		if absf(normal.length() - 1.0) > 1e-3:
			assert_true(false, "normal is not unit length (%.4f)" % normal.length())
			return
	assert_true(true, "all normals are unit length")
