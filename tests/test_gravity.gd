extends TestCase
## Verifies the gravitational field: magnitude, falloff, direction and the
## influence cutoff that keeps distant bodies from tugging the ship.

const RADIUS := 1000.0
const INFLUENCE := 10000.0
const SURFACE_G := 10.0


func run() -> void:
	_test_surface_acceleration()
	_test_inverse_square_falloff()
	_test_zero_beyond_influence()
	_test_points_toward_the_body()
	_test_field_sums_and_up_is_opposite()
	_test_up_defaults_to_y_when_weightless()


func _body() -> MassiveBody:
	var body := MassiveBody.new(SpacePos.new(), RADIUS, INFLUENCE, "Test")
	body.surface_gravity = SURFACE_G
	return body


func _test_surface_acceleration() -> void:
	var body := _body()
	var acceleration := body.gravity_at(SpacePos.new(0.0, 0.0, RADIUS))
	assert_almost_eq(acceleration.length(), SURFACE_G, 1e-3, "surface gravity at the surface")


func _test_inverse_square_falloff() -> void:
	var body := _body()
	var near := body.gravity_at(SpacePos.new(0.0, 0.0, RADIUS))
	var far := body.gravity_at(SpacePos.new(0.0, 0.0, RADIUS * 2.0))
	assert_almost_eq(
		far.length(), near.length() / 4.0, 1e-3, "quarter strength at twice the distance"
	)


func _test_zero_beyond_influence() -> void:
	var body := _body()
	var outside := body.gravity_at(SpacePos.new(0.0, 0.0, INFLUENCE + 1.0))
	assert_almost_eq(outside.length(), 0.0, 1e-9, "no pull outside the influence radius")


func _test_points_toward_the_body() -> void:
	var body := _body()
	var acceleration := body.gravity_at(SpacePos.new(0.0, 0.0, RADIUS))
	assert_vector_approx(acceleration.normalized(), Vector3(0.0, 0.0, -1.0), 1e-6, "pulls inward")


func _test_field_sums_and_up_is_opposite() -> void:
	var a := MassiveBody.new(SpacePos.new(0.0, 0.0, -500.0), 500.0, 20000.0, "A")
	a.surface_gravity = 10.0
	var b := MassiveBody.new(SpacePos.new(0.0, 0.0, 500.0), 500.0, 20000.0, "B")
	b.surface_gravity = 10.0

	# Exactly between two identical bodies the pulls cancel: weightless.
	var middle := SpacePos.new()
	var combined := GravityField.acceleration_at(middle, [a, b])
	assert_almost_eq(combined.length(), 0.0, 1e-6, "opposing pulls cancel")

	# Outside both bodies, above the origin: gravity pulls down, up is +Y.
	var above := SpacePos.new(0.0, 5000.0, 0.0)
	var up := GravityField.up_at(above, [a, b])
	var gravity := GravityField.acceleration_at(above, [a, b])
	assert_true(gravity.length() > 0.0, "there is gravity above the pair")
	assert_vector_approx(up, -gravity.normalized(), 1e-5, "up is opposite gravity")


func _test_up_defaults_to_y_when_weightless() -> void:
	var up := GravityField.up_at(SpacePos.new(0.0, 0.0, 1.0e9), [_body()])
	assert_vector_approx(up, Vector3.UP, 1e-6, "weightless means up is +Y")
