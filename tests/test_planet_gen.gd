extends TestCase
## Verifies patch-based planet generation: exact geometry counts, determinism,
## finite colours, and - critically - that the collision surface is the drawn
## surface, patch by patch.

const RADIUS := 3000.0


func run() -> void:
	_test_root_patches_when_unselected()
	_test_exact_vertex_count()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_zero_displacement_produces_finite_colours()
	_test_patch_points_lie_on_the_analytic_surface()
	_test_collision_follows_drawn_triangles()
	_test_reconfigure_clears_patches()
	_test_elevation_palette()


func _terrain(
	seed_value: int = 7,
	radius: float = RADIUS,
	displacement: float = 0.02
) -> PlanetTerrain:
	return PlanetTerrain.new(seed_value, radius, displacement, 1.6)


func _with_camera(terrain: PlanetTerrain, height: float) -> Array:
	var camera := SpacePos.new(0.0, 0.0, terrain.radius + height)
	var patches := PlanetLOD.select_patches(camera, SpacePos.new(), terrain.radius)
	terrain.set_patches(patches)
	return patches


func _vertices_of(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## Surface triangles plus edge skirts, per patch.
func _vertices_per_patch() -> int:
	var grid := PlanetLOD.PATCH_GRID
	return grid * grid * 2 * 3 + 4 * grid * 2 * 3


func _test_root_patches_when_unselected() -> void:
	var mesh := PlanetGen.build_mesh(_terrain(1))
	assert_eq(mesh.get_surface_count(), 1, "a surface is always produced")
	assert_eq(
		_vertices_of(mesh).size(),
		CubeSphere.FACE_COUNT * _vertices_per_patch(),
		"no selection means the six root patches"
	)


func _test_exact_vertex_count() -> void:
	for height: float in [10.0, 500.0, 5000.0, 1.0e6]:
		var terrain := _terrain(7)
		var patches := _with_camera(terrain, height)
		var vertices := _vertices_of(PlanetGen.build_mesh(terrain))
		assert_eq(
			vertices.size(),
			patches.size() * _vertices_per_patch(),
			"vertex count matches the patch count at %.0f m" % height
		)


func _test_deterministic_from_seed() -> void:
	var a := _terrain(4242, RADIUS, 0.05)
	var b := _terrain(4242, RADIUS, 0.05)
	_with_camera(a, 100.0)
	_with_camera(b, 100.0)
	var va := _vertices_of(PlanetGen.build_mesh(a))
	var vb := _vertices_of(PlanetGen.build_mesh(b))
	assert_eq(va.size(), vb.size(), "same seed produces the same vertex count")
	var mismatch := -1
	for i in range(va.size()):
		if va[i].distance_to(vb[i]) > 1e-5:
			mismatch = i
			break
	assert_eq(mismatch, -1, "every vertex is reproducible (first mismatch index)")


func _test_different_seeds_differ() -> void:
	var a := _terrain(1, RADIUS, 0.05)
	var b := _terrain(2, RADIUS, 0.05)
	_with_camera(a, 100.0)
	_with_camera(b, 100.0)
	var va := _vertices_of(PlanetGen.build_mesh(a))
	var vb := _vertices_of(PlanetGen.build_mesh(b))
	var differing := 0
	for i in range(mini(va.size(), vb.size())):
		if va[i].distance_to(vb[i]) > 1e-3:
			differing += 1
	assert_true(differing > mini(va.size(), vb.size()) / 2, "different seeds change most vertices")


func _test_zero_displacement_produces_finite_colours() -> void:
	var terrain := _terrain(5, RADIUS, 0.0)
	_with_camera(terrain, 100.0)
	var colours: PackedColorArray = PlanetGen.build_mesh(terrain).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(colours.size() > 0, "vertex colours were emitted")
	for colour in colours:
		if not (is_finite(colour.r) and is_finite(colour.g) and is_finite(colour.b)):
			assert_true(false, "vertex colour is not finite: %s" % colour)
			return
	assert_true(true, "all vertex colours are finite")


func _test_patch_points_lie_on_the_analytic_surface() -> void:
	var terrain := _terrain(31, RADIUS, 0.04)
	var patches := _with_camera(terrain, 200.0)
	var worst := 0.0
	for patch: PlanetPatch in patches:
		for j in range(PlanetLOD.PATCH_GRID + 1):
			for i in range(PlanetLOD.PATCH_GRID + 1):
				var dir := patch.grid_direction(i, j, PlanetLOD.PATCH_GRID)
				var point := terrain.patch_point(patch, i, j)
				worst = maxf(worst, absf(point.length() - terrain.surface_radius_at(dir)))
	assert_true(worst < 0.01, "patch points lie on the analytic surface (worst %.4f m)" % worst)


func _test_collision_follows_drawn_triangles() -> void:
	# A point at collision_radius_at(dir) must lie on the plane of the triangle
	# covering that bearing, in whichever patch owns it.
	var terrain := _terrain(2026, RADIUS, 0.02)
	var patches := _with_camera(terrain, 300.0)
	var grid := PlanetLOD.PATCH_GRID
	var worst := 0.0
	var checked := 0

	for patch: PlanetPatch in patches:
		for j in range(grid):
			for i in range(grid):
				for uv in [Vector2(0.6, 0.9), Vector2(0.9, 0.6)]:
					var frac_u: float = uv.x
					var frac_v: float = uv.y
					var coord_u := patch.u0 + (patch.u1 - patch.u0) * (float(i) + frac_u) / float(grid)
					var coord_v := patch.v0 + (patch.v1 - patch.v0) * (float(j) + frac_v) / float(grid)
					var dir := CubeSphere.face_uv_to_direction(patch.face, coord_u, coord_v)
					var point := dir * terrain.collision_radius_at(dir)

					var p00 := terrain.patch_point(patch, i, j)
					var p10 := terrain.patch_point(patch, i + 1, j)
					var p01 := terrain.patch_point(patch, i, j + 1)
					var p11 := terrain.patch_point(patch, i + 1, j + 1)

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


func _test_reconfigure_clears_patches() -> void:
	var terrain := _terrain(1)
	_with_camera(terrain, 100.0)
	assert_true(terrain.patches.size() > 0, "patches were selected")
	terrain.reconfigure(2, RADIUS, 0.05, 1.6)
	assert_eq(terrain.patches.size(), 0, "reconfigure drops the old selection")


func _test_elevation_palette() -> void:
	var low := PlanetGen.elevation_colour(-1.0)
	var high := PlanetGen.elevation_colour(1.0)
	var mid := PlanetGen.elevation_colour(0.0)
	assert_true(high.v > low.v, "peaks are brighter than basins")
	assert_true(mid.v > low.v and mid.v < high.v, "mid tones sit between")
