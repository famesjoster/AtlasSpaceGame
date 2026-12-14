extends TestCase
## Verifies bearing and distance helpers used by the HUD to point at bodies
## that are too far away to render.

func run() -> void:
	_test_bearings_around_the_compass()
	_test_bearing_is_normalised_for_any_length()
	_test_bearing_of_coincident_point()
	_test_describe()
	_test_distance_formatting()


func _bearing(to_target: Vector3) -> float:
	return Navigation.horizontal_bearing(Vector3.FORWARD, Vector3.RIGHT, to_target)


func _test_bearings_around_the_compass() -> void:
	# Forward is -Z, right is +X.
	assert_almost_eq(_bearing(Vector3(0.0, 0.0, -10.0)), 0.0, 1e-6, "straight ahead")
	assert_almost_eq(_bearing(Vector3(10.0, 0.0, 0.0)), 90.0, 1e-6, "to the right")
	assert_almost_eq(_bearing(Vector3(-10.0, 0.0, 0.0)), -90.0, 1e-6, "to the left")
	assert_almost_eq(absf(_bearing(Vector3(0.0, 0.0, 10.0))), 180.0, 1e-6, "behind")


func _test_bearing_is_normalised_for_any_length() -> void:
	var near := _bearing(Vector3(5.0, 0.0, -5.0))
	var far := _bearing(Vector3(500.0, 0.0, -500.0))
	assert_almost_eq(near, far, 1e-6, "distance does not change the bearing")


func _test_bearing_of_coincident_point() -> void:
	assert_almost_eq(_bearing(Vector3.ZERO), 0.0, 1e-6, "zero-length target is ahead")


func _test_describe() -> void:
	assert_eq(Navigation.describe(0.0), "ahead", "straight ahead")
	assert_eq(Navigation.describe(15.0), "ahead", "slightly right is still ahead")
	assert_eq(Navigation.describe(-30.0), "left", "left")
	assert_eq(Navigation.describe(70.0), "right", "right")
	assert_eq(Navigation.describe(175.0), "behind", "behind")


func _test_distance_formatting() -> void:
	assert_eq(Navigation.format_distance(42.0), "42 m", "metres")
	assert_eq(Navigation.format_distance(6000.0), "6.0 km", "kilometres")
	assert_eq(Navigation.format_distance(2.5e6), "2.50 Mm", "megametres")
	assert_eq(Navigation.format_distance(3.0e9), "3.00 Gm", "gigametres")
