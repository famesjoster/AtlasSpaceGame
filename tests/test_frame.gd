extends TestCase
## Verifies the floating-origin frame keeps camera-relative coordinates small.


func run() -> void:
	_test_localize_from_origin()
	_test_rebase_snaps_to_grid()
	_test_should_rebase_threshold()
	_test_camera_stays_addressable_far_from_system_origin()
	_test_localize_precision_far_from_origin()


func _test_localize_from_origin() -> void:
	var frame := Frame.new(SpacePos.new(10.0, 20.0, 30.0))
	var local := frame.localize(SpacePos.new(13.0, 18.0, 34.0))
	assert_vector_approx(local, Vector3(3.0, -2.0, 4.0), 1e-6, "localize subtracts origin")


func _test_rebase_snaps_to_grid() -> void:
	var frame := Frame.new()
	frame.rebase_to(SpacePos.new(5000.0, -3000.0, 100.0))
	assert_almost_eq(frame.origin.x, 4096.0, 1e-6, "origin snaps to the nearest grid cell")
	# -3000 is nearest to -2048, not -4096: snapping rounds rather than truncates.
	assert_almost_eq(frame.origin.y, -2048.0, 1e-6, "rounding is symmetric about zero")
	assert_almost_eq(frame.origin.z, 0.0, 1e-6, "small offsets snap to the origin cell")


func _test_should_rebase_threshold() -> void:
	var frame := Frame.new()
	var focus := SpacePos.new(0.0, 0.0, 0.0)
	assert_false(frame.should_rebase(focus), "no rebase needed at origin")
	focus.translate(Vector3(0.0, 0.0, Frame.SNAP * 2.0))
	assert_true(frame.should_rebase(focus), "rebase needed beyond the threshold")


func _test_camera_stays_addressable_far_from_system_origin() -> void:
	# Simulate a long flight: 1e9 m out, then step away from the origin.
	var frame := Frame.new()
	var focus := SpacePos.new(1.0e9, -2.5e8, 3.3e7)
	frame.rebase_to(focus)
	focus.translate(Vector3(300.0, -120.0, 45.0))
	var local := frame.localize(focus)
	assert_true(
		local.length() < Frame.SNAP,
		"camera local position stays within one snap interval"
	)


func _test_localize_precision_far_from_origin() -> void:
	# Two points 1 cm apart, 1e9 m from the system origin, must stay
	# distinguishable once localised - this is the property that lets a ship
	# manoeuvre near a planet billions of metres from (0, 0, 0).
	var frame := Frame.new()
	var anchor := SpacePos.new(1.0e9, 1.0e9, 1.0e9)
	frame.rebase_to(anchor)
	var a := anchor.translated(Vector3(0.0, 0.0, 0.0))
	var b := anchor.translated(Vector3(0.01, 0.0, 0.0))
	var separation := frame.localize(a).distance_to(frame.localize(b))
	assert_almost_eq(separation, 0.01, 1e-4, "1 cm separation survives localisation")
