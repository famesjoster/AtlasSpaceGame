extends TestCase
## Verifies procedural planet generation is deterministic and in bounds.


func run() -> void:
	_test_empty_guards()
	_test_vertex_count()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_vertices_within_displacement_bounds()
	_test_elevation_palette()


func _test_empty_guards() -> void:
	var mesh := PlanetGen.build_mesh(100.0, 1, 2, 1)
	assert_eq(mesh.get_surface_count(), 1, "degenerate parameters still build a surface")


func _test_vertex_count() -> void:
	var segments := 16
	var rings := 8
	var mesh := PlanetGen.build_mesh(1000.0, 7, segments, rings)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Two triangles per quad, three vertices each, minus zero-area triangles
	# collapsed at the poles (which are skipped rather than emitted degenerate).
	var maximum := segments * rings * 6
	assert_eq(vertices.size() % 3, 0, "geometry is emitted as whole triangles")
	assert_true(vertices.size() > 0, "mesh is not empty")
	assert_true(
		vertices.size() >= int(maximum * 0.85) and vertices.size() <= maximum,
		"vertex count near the %d maximum (got %d)" % [maximum, vertices.size()]
	)


func _test_deterministic_from_seed() -> void:
	var a := PlanetGen.build_mesh(1000.0, 4242, 16, 8, 0.05)
	var b := PlanetGen.build_mesh(1000.0, 4242, 16, 8, 0.05)
	var va: PackedVector3Array = a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vb: PackedVector3Array = b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(va.size(), vb.size(), "same seed produces same vertex count")
	assert_true(va.size() > 0, "mesh is not empty")
	for i in range(mini(64, va.size())):
		assert_vector_approx(va[i], vb[i], 1e-5, "vertex %d reproducible" % i)


func _test_different_seeds_differ() -> void:
	var a := PlanetGen.build_mesh(1000.0, 1, 16, 8, 0.05)
	var b := PlanetGen.build_mesh(1000.0, 2, 16, 8, 0.05)
	var va: PackedVector3Array = a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vb: PackedVector3Array = b.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var differs := false
	for i in range(mini(64, va.size())):
		if va[i].distance_to(vb[i]) > 1e-3:
			differs = true
			break
	assert_true(differs, "different seeds produce different terrain")


func _test_vertices_within_displacement_bounds() -> void:
	var radius := 1000.0
	var displacement := 0.05
	var mesh := PlanetGen.build_mesh(radius, 99, 24, 12, displacement)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lowest := radius * (1.0 - displacement)
	var highest := radius * (1.0 + displacement)
	for vertex in vertices:
		var distance := vertex.length()
		if distance < lowest - 1e-3 or distance > highest + 1e-3:
			assert_true(false, "vertex %.2f outside [%.2f, %.2f]" % [distance, lowest, highest])
			return
	assert_true(true, "all vertices within displacement bounds")


func _test_elevation_palette() -> void:
	var low := PlanetGen.elevation_colour(-1.0)
	var high := PlanetGen.elevation_colour(1.0)
	var mid := PlanetGen.elevation_colour(0.0)
	assert_true(high.v > low.v, "peaks are brighter than basins")
	assert_true(mid.v > low.v and mid.v < high.v, "mid tones sit between")
