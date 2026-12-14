extends TestCase
## Verifies procedural planet generation: determinism, bounds, clamping, the
## degenerate cases that produce invisible-but-broken output, and - critically
## - that the collision surface and the drawn surface are the same surface.


func run() -> void:
	_test_parameter_clamping()
	_test_exact_triangle_count()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_vertices_within_displacement_bounds()
	_test_zero_displacement_produces_finite_colours()
	_test_mesh_matches_analytic_surface()
	_test_collision_follows_drawn_triangles()
	_test_reconfigure_updates_in_place()
	_test_elevation_palette()


func _terrain(
	seed_value: int = 7,
	radius: float = 1000.0,
	displacement: float = 0.02,
	segments: int = 16,
	rings: int = 8
) -> PlanetTerrain:
	return PlanetTerrain.new(seed_value, radius, displacement, 1.6, segments, rings)


func _vertices_of(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _test_parameter_clamping() -> void:
	# 2 segments and 1 ring would be nonsensical; both are clamped up.
	var terrain := _terrain(1, 1000.0, 0.02, 2, 1)
	var mesh := PlanetGen.build_mesh(terrain)
	var segments := 3
	var rings := 2
	var expected := (2 * segments * rings - 2 * segments) * 3
	assert_eq(mesh.get_surface_count(), 1, "degenerate parameters still build one surface")
	assert_eq(terrain.segments, segments, "segments clamp to 3")
	assert_eq(terrain.rings, rings, "rings clamp to 2")
	assert_eq(_vertices_of(mesh).size(), expected, "clamped resolution is what gets meshed")


func _test_exact_triangle_count() -> void:
	var segments := 16
	var rings := 8
	var vertices := _vertices_of(PlanetGen.build_mesh(_terrain(7, 1000.0, 0.02, segments, rings)))
	# Two triangles per quad, minus the zero-area triangle at each pole of
	# every longitude wedge.
	var triangles := 2 * segments * rings - 2 * segments
	assert_eq(vertices.size(), triangles * 3, "exact vertex count for a %dx%d mesh" % [segments, rings])


func _test_deterministic_from_seed() -> void:
	var va := _vertices_of(PlanetGen.build_mesh(_terrain(4242, 1000.0, 0.05, 16, 8)))
	var vb := _vertices_of(PlanetGen.build_mesh(_terrain(4242, 1000.0, 0.05, 16, 8)))
	assert_eq(va.size(), vb.size(), "same seed produces same vertex count")
	assert_true(va.size() > 0, "mesh is not empty")
	var mismatch := -1
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-5:
			mismatch = i
			break
	assert_eq(mismatch, -1, "every vertex is reproducible (first mismatch index)")


func _test_different_seeds_differ() -> void:
	var va := _vertices_of(PlanetGen.build_mesh(_terrain(1, 1000.0, 0.05, 16, 8)))
	var vb := _vertices_of(PlanetGen.build_mesh(_terrain(2, 1000.0, 0.05, 16, 8)))
	assert_eq(va.size(), vb.size(), "seed does not change topology")
	var differing := 0
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-3:
			differing += 1
	assert_true(differing > va.size() / 2, "different seeds change most vertices")


func _test_vertices_within_displacement_bounds() -> void:
	var radius := 1000.0
	var displacement := 0.05
	var vertices := _vertices_of(PlanetGen.build_mesh(_terrain(99, radius, displacement, 24, 12)))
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
	var mesh := PlanetGen.build_mesh(_terrain(5, 1000.0, 0.0, 12, 6))
	var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(colours.size() > 0, "vertex colours were emitted")
	for colour in colours:
		if not (is_finite(colour.r) and is_finite(colour.g) and is_finite(colour.b)):
			assert_true(false, "vertex colour is not finite: %s" % colour)
			return
	assert_true(true, "all vertex colours are finite")


func _test_mesh_matches_analytic_surface() -> void:
	# Vertices sit on the smooth noise surface.
	var terrain := _terrain(31, 1000.0, 0.04, 24, 12)
	var vertices := _vertices_of(PlanetGen.build_mesh(terrain))
	var worst := 0.0
	for vertex in vertices:
		var from_terrain := terrain.surface_radius_at(vertex.normalized())
		worst = maxf(worst, absf(vertex.length() - from_terrain))
	assert_true(worst < 0.01, "mesh vertices lie on the analytic surface (worst %.4f m)" % worst)


func _direction_at(row: float, col: float, segments: int, rings: int) -> Vector3:
	var polar := PI * row / float(rings)
	var lon := TAU * fposmod(col, float(segments)) / float(segments)
	return Vector3(
		sin(polar) * cos(lon), cos(polar), sin(polar) * sin(lon)
	).normalized()


func _corner(row: int, col: int, terrain: PlanetTerrain) -> Vector3:
	var dir := _direction_at(float(row), float(col), terrain.segments, terrain.rings)
	return dir * terrain.surface_radius_at(dir)


func _test_collision_follows_drawn_triangles() -> void:
	# The important one: a point at collision_radius_at(dir) must lie in the
	# plane of the triangle that covers that bearing. If this fails, the ship
	# rests above or inside the visible ground.
	#
	# Sample points that are unambiguously inside a chosen triangle by
	# choosing (u, v) within the quad, rather than using triangle centroids:
	# with unequal vertex radii a centroid's bearing can fall outside its own
	# triangle.
	var terrain := _terrain(2026, 3000.0, 0.02, 12, 8)
	var checked := 0
	var worst := 0.0

	for row in range(1, terrain.rings - 1):
		for col in range(terrain.segments):
			for uv: Vector2 in [Vector2(0.6, 0.9), Vector2(0.9, 0.6)]:
				var u := uv.x
				var v := uv.y
				var dir := _direction_at(
					float(row) + u, float(col) + v, terrain.segments, terrain.rings
				)
				var point := dir * terrain.collision_radius_at(dir)

				var tl := _corner(row, col, terrain)
				var tr := _corner(row, col + 1, terrain)
				var bl := _corner(row + 1, col, terrain)
				var br := _corner(row + 1, col + 1, terrain)

				var p0: Vector3
				var p1: Vector3
				var p2: Vector3
				if v >= u:
					p0 = tl
					p1 = br
					p2 = tr
				else:
					p0 = tl
					p1 = bl
					p2 = br

				var face: Vector3 = (p1 - p0).cross(p2 - p0)
				if face.length() < 1e-9:
					continue
				face = face.normalized()

				worst = maxf(worst, absf((point - p0).dot(face)))
				checked += 1

	assert_true(checked > 50, "checked a meaningful number of samples (%d)" % checked)
	assert_true(worst < 0.05, "collision point lies on the drawn triangle (worst %.3f m)" % worst)


func _test_reconfigure_updates_in_place() -> void:
	# The world shares one terrain instance between rendering and collision.
	# Reconfiguring must mutate that instance, not orphan it.
	var terrain := _terrain(1, 1000.0, 0.02, 12, 6)
	var instance := terrain
	terrain.reconfigure(2, 2000.0, 0.05, 1.6, 12, 6)
	assert_eq(terrain, instance, "reconfigure keeps the same object")
	assert_almost_eq(terrain.radius, 2000.0, 1e-6, "radius updated")
	var mesh := PlanetGen.build_mesh(terrain)
	var vertices := _vertices_of(mesh)
	assert_true(absf(vertices[0].length() - 2000.0) < 200.0, "mesh rebuilt at the new radius")


func _test_elevation_palette() -> void:
	var low := PlanetGen.elevation_colour(-1.0)
	var high := PlanetGen.elevation_colour(1.0)
	var mid := PlanetGen.elevation_colour(0.0)
	assert_true(high.v > low.v, "peaks are brighter than basins")
	assert_true(mid.v > low.v and mid.v < high.v, "mid tones sit between")
