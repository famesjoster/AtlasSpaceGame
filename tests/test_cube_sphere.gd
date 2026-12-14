extends TestCase
## Verifies the cube-sphere mapping: the six faces cover the sphere, and
## direction <-> (face, u, v) round-trips exactly. Planet geometry and
## collision both depend on this being right.

const DIRECTIONS := [
	Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0),
	Vector3(0.0, 1.0, 0.0), Vector3(0.0, -1.0, 0.0),
	Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0),
	Vector3(1.0, 1.0, 0.0), Vector3(1.0, 0.0, 1.0), Vector3(0.0, 1.0, 1.0),
	Vector3(-1.0, 1.0, 0.0), Vector3(0.0, -1.0, 1.0), Vector3(-1.0, 0.0, -1.0),
	Vector3(0.3, 0.9, 0.2), Vector3(-0.4, 0.1, 0.85), Vector3(0.15, -0.7, -0.5),
]


func run() -> void:
	_test_face_directions()
	_test_round_trip()
	_test_uv_stays_in_range()
	_test_face_centres_are_inside_their_face()
	_test_grid_coordinates()
	_test_degenerate_direction()


func _test_face_directions() -> void:
	var plus_x := CubeSphere.direction_to_face_uv(Vector3.RIGHT)
	assert_almost_eq(plus_x.x, 0.0, 1e-6, "+X maps to face 0")
	assert_almost_eq(plus_x.y, 0.0, 1e-6, "face centre u")
	var minus_y := CubeSphere.direction_to_face_uv(Vector3.DOWN)
	assert_almost_eq(minus_y.x, 3.0, 1e-6, "-Y maps to face 3")
	var minus_z := CubeSphere.direction_to_face_uv(Vector3.FORWARD)
	assert_almost_eq(minus_z.x, 5.0, 1e-6, "-Z maps to face 5")


func _test_round_trip() -> void:
	var worst := 0.0
	for direction: Vector3 in DIRECTIONS:
		var expected := direction.normalized()
		var fuv := CubeSphere.direction_to_face_uv(expected)
		var actual := CubeSphere.face_uv_to_direction(int(fuv.x), fuv.y, fuv.z)
		worst = maxf(worst, actual.distance_to(expected))
	assert_true(worst < 1e-4, "every direction round-trips (worst %.6f)" % worst)


func _test_uv_stays_in_range() -> void:
	var outside := 0
	for direction: Vector3 in DIRECTIONS:
		var fuv := CubeSphere.direction_to_face_uv(direction)
		if absf(fuv.y) > 1.0 + 1e-5 or absf(fuv.z) > 1.0 + 1e-5:
			outside += 1
	assert_eq(outside, 0, "u and v stay within the face")


func _test_face_centres_are_inside_their_face() -> void:
	# Face centres must map back to their own face, not a neighbouring one.
	for face in range(CubeSphere.FACE_COUNT):
		var direction := CubeSphere.face_uv_to_direction(face, 0.0, 0.0)
		var fuv := CubeSphere.direction_to_face_uv(direction)
		assert_almost_eq(fuv.x, float(face), 1e-6, "face %d centre maps to itself" % face)


func _test_grid_coordinates() -> void:
	assert_almost_eq(CubeSphere.grid_coordinate(0, 8), -1.0, 1e-9, "first coordinate is -1")
	assert_almost_eq(CubeSphere.grid_coordinate(8, 8), 1.0, 1e-9, "last coordinate is +1")
	assert_almost_eq(CubeSphere.grid_coordinate(4, 8), 0.0, 1e-9, "middle coordinate is 0")


func _test_degenerate_direction() -> void:
	var fuv := CubeSphere.direction_to_face_uv(Vector3.ZERO)
	assert_true(fuv.x >= 0.0 and fuv.x < 6.0, "zero direction still yields a valid face")
