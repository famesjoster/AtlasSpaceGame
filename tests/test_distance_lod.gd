extends TestCase
## Verifies scaled-space impostors preserve a body's apparent size and
## direction, which is what makes the swap from real mesh to proxy invisible.

const VIEW_DISTANCE := 40000.0


func run() -> void:
	_test_apparent_size_is_preserved()
	_test_direction_is_preserved()
	_test_degenerate_inputs()
	_test_threshold()
	_test_proxy_stays_inside_the_view_distance()


func _proxy_angular_radius(to_body: Vector3, body_radius: float) -> float:
	var xf := DistanceLOD.impostor_transform(to_body, body_radius, VIEW_DISTANCE)
	var scale: float = xf.basis.get_scale().x
	return asin(clampf(scale / VIEW_DISTANCE, 0.0, 1.0))


func _real_angular_radius(to_body: Vector3, body_radius: float) -> float:
	return asin(clampf(body_radius / to_body.length(), 0.0, 1.0))


func _test_apparent_size_is_preserved() -> void:
	for distance: float in [40000.0, 100000.0, 5.0e6, 1.0e9]:
		var to_body := Vector3(0.0, 0.0, -distance)
		var body_radius := 1200.0
		assert_almost_eq(
			_proxy_angular_radius(to_body, body_radius),
			_real_angular_radius(to_body, body_radius),
			1e-6,
			"proxy subtends the same angle at %.0f m" % distance
		)


func _test_direction_is_preserved() -> void:
	var to_body := Vector3(3000.0, 0.0, -4000.0)
	var xf := DistanceLOD.impostor_transform(to_body, 500.0, VIEW_DISTANCE)
	var direction := xf.origin.normalized()
	assert_vector_approx(direction, to_body.normalized(), 1e-5, "proxy sits on the body's bearing")


func _test_degenerate_inputs() -> void:
	var zero_distance := DistanceLOD.impostor_transform(Vector3.ZERO, 100.0, VIEW_DISTANCE)
	assert_almost_eq(zero_distance.basis.get_scale().x, 0.0, 1e-6, "no proxy at zero distance")
	var zero_radius := DistanceLOD.impostor_transform(Vector3(0.0, 0.0, -1000.0), 0.0, VIEW_DISTANCE)
	assert_almost_eq(zero_radius.basis.get_scale().x, 0.0, 1e-6, "no proxy for a zero-radius body")


func _test_threshold() -> void:
	assert_false(
		DistanceLOD.should_use_impostor(1000.0, 100.0, 30000.0, 60000.0),
		"close body uses its mesh"
	)
	assert_true(
		DistanceLOD.should_use_impostor(40000.0, 100.0, 30000.0, 60000.0),
		"distant body uses a proxy"
	)
	# A large body keeps its real mesh well past the nominal threshold.
	assert_false(
		DistanceLOD.should_use_impostor(20000.0, 10000.0, 30000.0, 60000.0),
		"a big body is not proxied early"
	)
	# ...but never past the far plane, or it is clipped and invisible.
	# A 40 km planet is proxied only at 320 km on size; at 100 km from its
	# centre with a 60 km far plane its surface is still 60 km away, inside the
	# plane, so it stays a real mesh.
	assert_false(
		DistanceLOD.should_use_impostor(60000.0, 40000.0, 30000.0, 60000.0),
		"a large body whose surface is still inside the far plane keeps its mesh"
	)
	# Once its surface is past 0.8x the far plane it must become a proxy.
	assert_true(
		DistanceLOD.should_use_impostor(200000.0, 40000.0, 30000.0, 60000.0),
		"a body whose surface is past the far plane is proxied"
	)
	# The planet you are standing on: centre 40 km away, radius 40 km, far
	# 60 km. Its surface is right under you, so it must not be an impostor.
	assert_false(
		DistanceLOD.should_use_impostor(40100.0, 40000.0, 30000.0, 60000.0),
		"the planet underfoot is never an impostor"
	)


func _test_proxy_stays_inside_the_view_distance() -> void:
	# The proxy must never be placed further than the camera's far plane.
	var xf := DistanceLOD.impostor_transform(Vector3(0.0, 0.0, -1.0e12), 5000.0, VIEW_DISTANCE)
	assert_almost_eq(xf.origin.length(), VIEW_DISTANCE, 1e-3, "proxy at the fixed view distance")
