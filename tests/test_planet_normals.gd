extends TestCase
## Planet geometry must be usable by a lit renderer: every face must wind
## counter-clockwise as seen from outside, and stored vertex normals must
## agree with that winding.
##
## This suite exists because inverted normals are invisible to a headless test
## that only counts vertices, but produce a planet lit from the wrong side.
## They cost real debugging time once: the terminator appeared on the far limb
## and the near side rendered black under ambient light only.

const RADIUS := 1000.0
const DISPLACEMENT := 0.05


func run() -> void:
	_test_faces_wind_outward()
	_test_stored_normals_match_winding()
	_test_normals_are_unit_length()


func _mesh_arrays() -> Array:
	var mesh := PlanetGen.build_mesh(PlanetTerrain.new(55, RADIUS, DISPLACEMENT, 1.6, 12, 6))
	return mesh.surface_get_arrays(0)


func _test_faces_wind_outward() -> void:
	var vertices: PackedVector3Array = _mesh_arrays()[Mesh.ARRAY_VERTEX]
	var inward := 0
	var checked := 0
	for i in range(0, vertices.size() - 2, 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		# Godot treats counter-clockwise winding as front-facing.
		var face := (b - a).cross(c - a)
		if face.length() < 1e-9:
			continue
		checked += 1
		var centroid := (a + b + c) / 3.0
		if face.normalized().dot(centroid.normalized()) < 0.0:
			inward += 1
	assert_true(checked > 0, "mesh has non-degenerate faces")
	assert_eq(inward, 0, "no face winds inward (checked %d)" % checked)


func _test_stored_normals_match_winding() -> void:
	var arrays := _mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var mismatched := 0
	for i in range(0, vertices.size() - 2, 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		var face := (b - a).cross(c - a)
		if face.length() < 1e-9:
			continue
		face = face.normalized()
		if face.dot(normals[i]) < 0.0:
			mismatched += 1
	assert_eq(mismatched, 0, "stored normals agree with face winding")


func _test_normals_are_unit_length() -> void:
	var normals: PackedVector3Array = _mesh_arrays()[Mesh.ARRAY_NORMAL]
	for normal in normals:
		if absf(normal.length() - 1.0) > 1e-3:
			assert_true(false, "normal is not unit length (%.4f)" % normal.length())
			return
	assert_true(true, "all normals are unit length")
