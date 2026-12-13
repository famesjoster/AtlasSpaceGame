extends TestCase
## Verifies procedural planet generation: determinism, bounds, clamping and
## the degenerate cases that produce invisible-but-broken output.


func run() -> void:
	_test_parameter_clamping()
	_test_exact_triangle_count()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_vertices_within_displacement_bounds()
	_test_zero_displacement_produces_finite_colours()
	_test_mesh_matches_terrain_surface()
	_test_elevation_palette()


func _vertices_of(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _test_parameter_clamping() -> void:
	# 2 segments and 1 ring would be nonsensical; both are clamped up.
	var mesh := PlanetGen.build_mesh(PlanetTerrain.new(1, 1000.0), 2, 1)
	var segments := 3
	var rings := 2
	var expected := (2 * segments * rings - 2 * segments) * 3
	assert_eq(mesh.get_surface_count(), 1, "degenerate parameters still build one surface")
	assert_eq(
		_vertices_of(mesh).size(),
		expected,
		"segments clamp to 3 and rings clamp to 2"
	)


func _test_exact_triangle_count() -> void:
	var segments := 16
	var rings := 8
	var vertices := _vertices_of(PlanetGen.build_mesh(PlanetTerrain.new(7, 1000.0), segments, rings))
	# Two triangles per quad, minus the zero-area triangle at each pole of
	# every longitude wedge.
	var triangles := 2 * segments * rings - 2 * segments
	assert_eq(vertices.size(), triangles * 3, "exact vertex count for a %dx%d mesh" % [segments, rings])


func _test_deterministic_from_seed() -> void:
	var a := PlanetGen.build_mesh(PlanetTerrain.new(4242, 1000.0, 0.05), 16, 8)
	var b := PlanetGen.build_mesh(PlanetTerrain.new(4242, 1000.0, 0.05), 16, 8)
	var va := _vertices_of(a)
	var vb := _vertices_of(b)
	assert_eq(va.size(), vb.size(), "same seed produces same vertex count")
	assert_true(va.size() > 0, "mesh is not empty")
	var mismatch := -1
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-5:
			mismatch = i
			break
	assert_eq(mismatch, -1, "every vertex is reproducible (first mismatch index)")


func _test_different_seeds_differ() -> void:
	var va := _vertices_of(PlanetGen.build_mesh(PlanetTerrain.new(1, 1000.0, 0.05), 16, 8))
	var vb := _vertices_of(PlanetGen.build_mesh(PlanetTerrain.new(2, 1000.0, 0.05), 16, 8))
	assert_eq(va.size(), vb.size(), "seed does not change topology")
	var differing := 0
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-3:
			differing += 1
	assert_true(differing > va.size() / 2, "different seeds change most vertices")


func _test_vertices_within_displacement_bounds() -> void:
	var radius := 1000.0
	var displacement := 0.05
	var vertices := _vertices_of(PlanetGen.build_mesh(PlanetTerrain.new(99, radius, displacement), 24, 12))
	var lowest := radius * (1.0 - displacement)
	var highest := radius * (1.0 + displacement)
	var worst := 0.0
	var outside := 0
	for vertex in vertices:
		var distance := vertex.length()
		var excess := maxf(lowest - distance, distance - highest)
		if excess > 1e-3:
			outside += 1
			worst = maxf(worst, excess)
	assert_eq(outside, 0, "all vertices inside [%.2f, %.2f] (worst excess %.4f)" % [lowest, highest, worst])


func _test_zero_displacement_produces_finite_colours() -> void:
	# A perfectly smooth planet is legitimate and must not divide by zero.
	var mesh := PlanetGen.build_mesh(PlanetTerrain.new(5, 1000.0, 0.0), 12, 6)
	var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(colours.size() > 0, "vertex colours were emitted")
	for colour in colours:
		if not (is_finite(colour.r) and is_finite(colour.g) and is_finite(colour.b)):
			assert_true(false, "vertex colour is not finite: %s" % colour)
			return
	assert_true(true, "all vertex colours are finite")


func _test_mesh_matches_terrain_surface() -> void:
	# Landing uses PlanetTerrain.surface_radius_at(); the drawn mesh must sit
	# on exactly the same surface, or the ship rests visibly above/below ground.
	var terrain := PlanetTerrain.new(31, 1000.0, 0.04)
	var mesh := PlanetGen.build_mesh(terrain, 24, 12)
	var vertices := _vertices_of(mesh)
	var worst := 0.0
	for vertex in vertices:
		var from_terrain := terrain.surface_radius_at(vertex.normalized())
		worst = maxf(worst, absf(vertex.length() - from_terrain))
	assert_true(worst < 0.01, "mesh vertices lie on the terrain surface (worst %.4f m)" % worst)


func _test_elevation_palette() -> void:
	var low := PlanetGen.elevation_colour(-1.0)
	var high := PlanetGen.elevation_colour(1.0)
	var mid := PlanetGen.elevation_colour(0.0)
	assert_true(high.v > low.v, "peaks are brighter than basins")
	assert_true(mid.v > low.v and mid.v < high.v, "mid tones sit between")
