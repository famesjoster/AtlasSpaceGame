extends TestCase
## Verifies the kinematic flight model without needing a window or physics server.

const TICK := 1.0 / 60.0

var _spawned: Array[ShipFlight] = []


func run() -> void:
	_test_idle_does_not_move()
	_test_forward_thrust_accelerates_along_forward()
	_test_speed_cap_holds()
	_test_boost_raises_the_cap()
	_test_retro_thrust_reverses()
	_test_yaw_rotates_orthonormally()
	_test_yaw_right_turns_right()
	_test_roll_right_banks_right()
	_test_pitch_up_raises_the_nose()
	_test_damping_bleeds_velocity()
	_test_boost_release_bleeds_gradually()
	_test_local_speed_limit_overrides_default()
	_test_look_is_absolute_not_a_rate()
	_test_zero_delta_is_safe()
	for ship in _spawned:
		ship.free()


func _ship() -> ShipFlight:
	var ship := ShipFlight.new()
	_spawned.append(ship)
	return ship


func _step_for(ship: ShipFlight, input: ShipInput, seconds: float) -> void:
	var ticks := int(round(seconds / TICK))
	for i in range(ticks):
		ship.step(TICK, input)


func _test_idle_does_not_move() -> void:
	var ship := _ship()
	var start := ship.abs_pos.copy()
	_step_for(ship, ShipInput.new(), 1.0)
	assert_almost_eq(ship.speed(), 0.0, 1e-6, "idle ship stays still")
	assert_almost_eq(ship.abs_pos.distance_to(start), 0.0, 1e-6, "idle ship keeps position")


func _test_forward_thrust_accelerates_along_forward() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	_step_for(ship, input, 1.0)
	assert_true(ship.velocity.z < -1.0, "accelerates along -Z (forward)")
	assert_true(ship.abs_pos.z < 0.0, "absolute position advances along -Z")
	assert_almost_eq(ship.speed(), ship.acceleration, 0.05, "one second of full thrust")


func _test_speed_cap_holds() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	_step_for(ship, input, 30.0)
	assert_true(ship.speed() <= ship.max_speed + 0.01, "speed stays at or below the cap")
	assert_true(ship.speed() > ship.max_speed * 0.99, "and actually reaches the cap")


func _test_boost_raises_the_cap() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	input.boost = 1.0
	_step_for(ship, input, 30.0)
	assert_true(ship.speed() > ship.max_speed, "boost exceeds the unboosted cap")
	assert_true(
		ship.speed() <= ship.max_speed * ship.boost_multiplier + 0.01,
		"but stays within the boosted cap"
	)


func _test_retro_thrust_reverses() -> void:
	var ship := _ship()
	var forward := ShipInput.new()
	forward.thrust_forward = 1.0
	_step_for(ship, forward, 2.0)
	var speed_before := ship.velocity.length()
	var retro := ShipInput.new()
	retro.thrust_forward = -1.0
	_step_for(ship, retro, 4.0)
	assert_true(ship.velocity.z > 0.0, "retro thrust reverses velocity")
	assert_true(speed_before > 0.0, "ship was actually moving beforehand")


func _test_yaw_rotates_orthonormally() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.yaw = 1.0
	_step_for(ship, input, 1.0)
	var forward := -ship.basis.z
	assert_true(forward.distance_to(Vector3.FORWARD) > 0.05, "forward vector rotated")
	assert_almost_eq(ship.basis.x.length(), 1.0, 1e-4, "basis stays normalised")
	assert_almost_eq(ship.basis.x.dot(ship.basis.y), 0.0, 1e-4, "basis stays orthogonal")


func _test_yaw_right_turns_right() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.yaw = 1.0
	_step_for(ship, input, 0.5)
	# Facing -Z, a right turn swings the nose toward +X.
	assert_true((-ship.basis.z).x > 0.05, "yaw right turns the nose to the right")


func _test_roll_right_banks_right() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.roll = 1.0
	_step_for(ship, input, 0.5)
	# Banking right drops the right wing, i.e. the right vector gains -Y.
	assert_true(ship.basis.x.y < -0.05, "roll right drops the right wing")


func _test_pitch_up_raises_the_nose() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.pitch = 1.0
	_step_for(ship, input, 0.5)
	assert_true((-ship.basis.z).y > 0.05, "pitch up raises the nose")


func _test_damping_bleeds_velocity() -> void:
	var ship := _ship()
	ship.velocity = Vector3(0.0, 0.0, -100.0)
	_step_for(ship, ShipInput.new(), 1.0)
	assert_true(ship.speed() < 100.0, "damping reduces speed")
	assert_true(ship.speed() > 1.0, "damping does not stop the ship instantly")


func _test_boost_release_bleeds_gradually() -> void:
	var ship := _ship()
	var boosting := ShipInput.new()
	boosting.thrust_forward = 1.0
	boosting.boost = 1.0
	_step_for(ship, boosting, 30.0)
	var boosted_speed := ship.speed()
	assert_true(boosted_speed > ship.max_speed * 2.0, "reaches well past cruise speed")

	# One tick after release the ship must not snap back to the cruise cap.
	ship.step(TICK, ShipInput.new())
	assert_true(
		ship.speed() > ship.max_speed,
		"excess speed is bled off over time, not clamped in one tick"
	)

	_step_for(ship, ShipInput.new(), 40.0)
	assert_true(
		ship.speed() <= ship.max_speed + 0.01,
		"speed eventually returns to the cruise cap"
	)


func _test_local_speed_limit_overrides_default() -> void:
	# Near a planet, FlightRules sets a ceiling below max_speed; near a star
	# in open space it can set one far above it.
	var slow := _ship()
	slow.local_speed_limit = 100.0
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	_step_for(slow, input, 20.0)
	assert_true(slow.speed() <= 100.01, "local limit caps speed below max_speed")
	assert_almost_eq(slow.speed(), 100.0, 0.5, "and is reached")

	var fast := _ship()
	fast.local_speed_limit = 4000.0
	_step_for(fast, input, 60.0)
	assert_true(fast.speed() > fast.max_speed, "a raised local limit exceeds max_speed")

	var fallback := _ship()
	fallback.local_speed_limit = 0.0
	assert_almost_eq(
		fallback.base_speed_limit(), fallback.max_speed, 1e-6, "zero means no local constraint"
	)


func _test_look_is_absolute_not_a_rate() -> void:
	var a := _ship()
	var look := ShipInput.new()
	look.look_pitch = 0.25
	a.step(TICK, look)

	var b := _ship()
	var rate := ShipInput.new()
	rate.pitch = 1.0
	b.step(TICK, rate)

	assert_true(
		not a.basis.is_equal_approx(b.basis),
		"mouse look and key rate produce different rotations"
	)
	var angle := a.basis.z.angle_to(Vector3.BACK)
	assert_almost_eq(angle, 0.25, 1e-3, "look_pitch rotates by exactly that many radians")


func _test_zero_delta_is_safe() -> void:
	var ship := _ship()
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	ship.step(0.0, input)
	assert_almost_eq(ship.velocity.length(), 0.0, 1e-9, "zero delta produces no velocity")
