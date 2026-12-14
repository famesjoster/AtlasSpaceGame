extends TestCase
## Verifies cube-sphere planet generation: determinism, bounds, clamping, the
## level-of-detail ladder, and - critically - that the collision surface and
## the drawn surface are the same surface.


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
	_test_lod_selection()
	_test_elevation_palette()


func _terrain(
	seed_value: int = 7,
	radius: float = 1000.0,
	displacement: float = 0.02,
	resolution: int = 6
) -> PlanetTerrain:
	return PlanetTerrain.new(seed_value, radius, displacement, 1.6, resolution)


func _vertices_of(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _corner(face: int, u: float, v: float, terrain: PlanetTerrain) -> Vector3:
	var dir := CubeSphere.face_uv_to_direction(face, u, v)
	return dir * terrain.surface_radius_at(dir)


func _test_parameter_clamping() -> void:
	var terrain := _terrain(1, 1000.0, 0.02, 0)
	assert_eq(terrain.resolution, 1, "resolution clamps to at least 1")
	var mesh := PlanetGen.build_mesh(terrain)
	assert_eq(mesh.get_surface_count(), 1, "a degenerate resolution still builds one surface")
	assert_eq(_vertices_of(mesh).size(), 6 * 1 * 1 * 2 * 3, "6 faces, 2 triangles, 3 vertices")


func _test_exact_triangle_count() -> void:
	var resolution := 6
	var vertices := _vertices_of(PlanetGen.build_mesh(_terrain(7, 1000.0, 0.02, resolution)))
	# 6 faces, resolution^2 quads each, 2 triangles per quad, 3 vertices each.
	var expected := 6 * resolution * resolution * 2 * 3
	assert_eq(vertices.size(), expected, "exact vertex count for resolution %d" % resolution)


func _test_deterministic_from_seed() -> void:
	var va := _vertices_of(PlanetGen.build_mesh(_terrain(4242, 1000.0, 0.05, 6)))
	var vb := _vertices_of(PlanetGen.build_mesh(_terrain(4242, 1000.0, 0.05, 6)))
	assert_eq(va.size(), vb.size(), "same seed produces same vertex count")
	var mismatch := -1
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-5:
			mismatch = i
			break
	assert_eq(mismatch, -1, "every vertex is reproducible (first mismatch index)")


func _test_different_seeds_differ() -> void:
	var va := _vertices_of(PlanetGen.build_mesh(_terrain(1, 1000.0, 0.05, 6)))
	var vb := _vertices_of(PlanetGen.build_mesh(_terrain(2, 1000.0, 0.05, 6)))
	var differing := 0
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-3:
			differing += 1
	assert_true(differing > va.size() / 2, "different seeds change most vertices")


func _test_vertices_within_displacement_bounds() -> void:
	var radius := 1000.0
	var displacement := 0.05
	var vertices := _vertices_of(PlanetGen.build_mesh(_terrain(99, radius, displacement, 8)))
	var lowest := radius * (1.0 - displacement)
	var highest := radius * (1.0 + displacement)
	var outside := 0
	var worst := 0.0
	for vertex in vertices:
		var distance := vertex.length()
		var excess := maxf(lowest - distance, distance - highest)
		if excess > 1e-3:
			outside += 1
			worst = maxf(worst, excess)
	assert_eq(outside, 0, "all vertices inside [%.2f, %.2f] (worst %.4f)" % [lowest, highest, worst])


func _test_zero_displacement_produces_finite_colours() -> void:
	var mesh := PlanetGen.build_mesh(_terrain(5, 1000.0, 0.0, 6))
	var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(colours.size() > 0, "vertex colours were emitted")
	for colour in colours:
		if not (is_finite(colour.r) and is_finite(colour.g) and is_finite(colour.b)):
			assert_true(false, "vertex colour is not finite: %s" % colour)
			return
	assert_true(true, "all vertex colours are finite")


func _test_mesh_matches_analytic_surface() -> void:
	var terrain := _terrain(31, 1000.0, 0.04, 8)
	var vertices := _vertices_of(PlanetGen.build_mesh(terrain))
	var worst := 0.0
	for vertex in vertices:
		var from_terrain := terrain.surface_radius_at(vertex.normalized())
		worst = maxf(worst, absf(vertex.length() - from_terrain))
	assert_true(worst < 0.01, "mesh vertices lie on the analytic surface (worst %.4f m)" % worst)


func _test_collision_follows_drawn_triangles() -> void:
	# A point at collision_radius_at(dir) must lie in the plane of the triangle
	# that covers that bearing, or the ship rests above or inside the ground.
	var resolution := 6
	var terrain := _terrain(2026, 3000.0, 0.02, resolution)
	var checked := 0
	var worst := 0.0

	for face in range(CubeSphere.FACE_COUNT):
		for j in range(resolution):
			for i in range(resolution):
				for uv in [Vector2(0.6, 0.9), Vector2(0.9, 0.6)]:
					var u0 := CubeSphere.grid_coordinate(i, resolution)
					var u1 := CubeSphere.grid_coordinate(i + 1, resolution)
					var v0 := CubeSphere.grid_coordinate(j, resolution)
					var v1 := CubeSphere.grid_coordinate(j + 1, resolution)
					var frac_u: float = uv.x
					var frac_v: float = uv.y
					var u := u0 + frac_u * (u1 - u0)
					var v := v0 + frac_v * (v1 - v0)

					var dir := CubeSphere.face_uv_to_direction(face, u, v)
					var point := dir * terrain.collision_radius_at(dir)

					var p00 := _corner(face, u0, v0, terrain)
					var p10 := _corner(face, u1, v0, terrain)
					var p01 := _corner(face, u0, v1, terrain)
					var p11 := _corner(face, u1, v1, terrain)

					var a: Vector3
					var b: Vector3
					var c: Vector3
					if frac_v <= frac_u:
						a = p00
						b = p10
						c = p11
					else:
						a = p00
						b = p11
						c = p01

					var plane := (b - a).cross(c - a)
					if plane.length() < 1e-9:
						continue
					plane = plane.normalized()
					worst = maxf(worst, absf((point - a).dot(plane)))
					checked += 1

	assert_true(checked > 100, "checked a meaningful number of samples (%d)" % checked)
	assert_true(worst < 0.05, "collision point lies on the drawn triangle (worst %.3f m)" % worst)


func _test_reconfigure_updates_in_place() -> void:
	var terrain := _terrain(1, 1000.0, 0.02, 6)
	var instance := terrain
	terrain.reconfigure(2, 2000.0, 0.05, 1.6, 6)
	assert_eq(terrain, instance, "reconfigure keeps the same object")
	assert_almost_eq(terrain.radius, 2000.0, 1e-6, "radius updated")
	var vertices := _vertices_of(PlanetGen.build_mesh(terrain))
	assert_true(absf(vertices[0].length() - 2000.0) < 200.0, "mesh rebuilt at the new radius")


func _test_lod_selection() -> void:
	var radius := 3000.0
	var previous := 9999
	for altitude in [0.0, 100.0, 500.0, 2000.0, 10000.0, 1.0e6]:
		var resolution := PlanetGen.resolution_for_altitude(altitude, radius)
		assert_true(
			PlanetGen.LOD_LEVELS.has(resolution), "altitude %.0f gives a known level" % altitude
		)
		assert_true(
			resolution <= previous, "resolution never grows with altitude (at %.0f)" % altitude
		)
		previous = resolution

	assert_true(
		PlanetGen.resolution_for_altitude(1.0, radius)
			> PlanetGen.resolution_for_altitude(1.0e6, radius),
		"close to the surface means more detail"
	)


func _test_elevation_palette() -> void:
	var low := PlanetGen.elevation_colour(-1.0)
	var high := PlanetGen.elevation_colour(1.0)
	var mid := PlanetGen.elevation_colour(0.0)
	assert_true(high.v > low.v, "peaks are brighter than basins")
	assert_true(mid.v > low.v and mid.v < high.v, "mid tones sit between")
