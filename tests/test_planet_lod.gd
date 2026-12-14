extends TestCase
## Verifies the quadtree patch selection: the leaves tile the whole sphere
## exactly once, detail concentrates near the camera, and the selection is
## stable enough not to rebuild every frame.

const RADIUS := 3000.0


func run() -> void:
	_test_leaves_cover_the_sphere()
	_test_leaves_do_not_overlap()
	_test_detail_concentrates_near_the_camera()
	_test_patch_edge_length_shrinks_with_level()
	_test_differs_detects_changes()
	_test_deepest_levels_are_near_the_camera()
	_test_max_level_scales_with_radius()


func _camera_at_height(height: float) -> SpacePos:
	return SpacePos.new(0.0, 0.0, RADIUS + height)


func _test_leaves_cover_the_sphere() -> void:
	var leaves := PlanetLOD.select_patches(_camera_at_height(100.0), SpacePos.new(), RADIUS)
	assert_true(leaves.size() >= CubeSphere.FACE_COUNT, "at least one patch per face")
	assert_eq(leaves.size() % CubeSphere.FACE_COUNT, 0, "faces are refined alike here")

	# Every direction must land in exactly one leaf.
	var missing := 0
	for direction: Vector3 in [
		Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1),
		Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1),
		Vector3(0.5, 0.5, 0.5), Vector3(-0.3, 0.8, 0.2),
	]:
		var fuv := CubeSphere.direction_to_face_uv(direction)
		var patch := PlanetLOD.patch_for(leaves, int(fuv.x), fuv.y, fuv.z)
		if patch == null:
			missing += 1
	assert_eq(missing, 0, "every direction is covered by a leaf")


func _test_leaves_do_not_overlap() -> void:
	var leaves := PlanetLOD.select_patches(_camera_at_height(50.0), SpacePos.new(), RADIUS)
	# Two distinct leaves on the same face must not share interior points.
	var overlaps := 0
	for a in range(leaves.size()):
		for b in range(a + 1, leaves.size()):
			var left: PlanetPatch = leaves[a]
			var right: PlanetPatch = leaves[b]
			if left.face != right.face:
				continue
			var u := (maxf(left.u0, right.u0) + minf(left.u1, right.u1)) * 0.5
			var v := (maxf(left.v0, right.v0) + minf(left.v1, right.v1)) * 0.5
			if left.contains_coord(u, v) and right.contains_coord(u, v):
				overlaps += 1
	assert_eq(overlaps, 0, "no two leaves claim the same point")


func _test_detail_concentrates_near_the_camera() -> void:
	var near := PlanetLOD.select_patches(_camera_at_height(10.0), SpacePos.new(), RADIUS)
	var far := PlanetLOD.select_patches(_camera_at_height(1.0e6), SpacePos.new(), RADIUS)
	assert_true(
		near.size() > far.size(),
		"close camera needs more patches (%d vs %d)" % [near.size(), far.size()]
	)
	assert_eq(far.size(), CubeSphere.FACE_COUNT, "a distant camera uses the six root patches")


func _test_patch_edge_length_shrinks_with_level() -> void:
	var root := PlanetPatch.new(0, 0)
	var level_one := PlanetPatch.new(0, 1, -1.0, -1.0, 0.0, 0.0)
	assert_almost_eq(
		level_one.edge_length(RADIUS), root.edge_length(RADIUS) * 0.5, 1e-6, "half the edge"
	)


func _test_differs_detects_changes() -> void:
	var a := PlanetLOD.select_patches(_camera_at_height(10.0), SpacePos.new(), RADIUS)
	var b := PlanetLOD.select_patches(_camera_at_height(10.0), SpacePos.new(), RADIUS)
	assert_false(PlanetLOD.differs(a, b), "same inputs give the same selection")
	var c := PlanetLOD.select_patches(_camera_at_height(5000.0), SpacePos.new(), RADIUS)
	assert_true(PlanetLOD.differs(a, c), "different heights give a different selection")


func _test_max_level_scales_with_radius() -> void:
	assert_true(
		PlanetLOD.max_level_for(RADIUS * 10.0) > PlanetLOD.max_level_for(RADIUS),
		"a bigger body needs a deeper tree for the same detail"
	)
	assert_true(PlanetLOD.max_level_for(1.0) >= PlanetLOD.MIN_LEVEL, "clamped at the bottom")
	assert_true(
		PlanetLOD.max_level_for(1.0e9) <= PlanetLOD.MAX_LEVEL_LIMIT, "clamped at the top"
	)


func _test_deepest_levels_are_near_the_camera() -> void:
	var camera := _camera_at_height(5.0)
	var leaves := PlanetLOD.select_patches(camera, SpacePos.new(), RADIUS)
	var deepest := 0
	for patch: PlanetPatch in leaves:
		deepest = maxi(deepest, patch.level)
	assert_eq(
		deepest,
		PlanetLOD.max_level_for(RADIUS),
		"the camera's patch reaches the finest level for this radius"
	)
