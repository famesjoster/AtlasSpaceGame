extends TestCase
## Verifies the kinematic flight model without needing a window or physics server.

const TICK := 1.0 / 60.0

var _spawned: Array[ShipFlight] = []


func run() -> void:
	_test_idle_does_not_move()
	_test_forward_thrust_accelerates_along_forward()
	_test_speed_cap_holds()
	_test_boost_accelerates_harder_but_does_not_raise_the_cap()
	_test_retro_thrust_reverses()
	_test_yaw_rotates_orthonormally()
	_test_yaw_right_turns_right()
	_test_roll_right_banks_right()
	_test_pitch_up_raises_the_nose()
	_test_damping_bleeds_velocity()
	_test_local_speed_limit_overrides_default()
	_test_lowering_the_limit_bleeds_rather_than_clamps()
	_test_look_is_absolute_not_a_rate()
	_test_zero_delta_is_safe()
	for ship in _spawned:
		ship.free()


func _ship() -> ShipFlight:
	var ship := ShipFlight.new()
	_spawned.append(ship)
	return ship


func _thrust(boost: float = 0.0) -> ShipInput:
	var input := ShipInput.new()
	input.thrust_forward = 1.0
	input.boost = boost
	return input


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
	_step_for(ship, _thrust(), 1.0)
	assert_true(ship.velocity.z < -1.0, "accelerates along -Z (forward)")
	assert_true(ship.abs_pos.z < 0.0, "absolute position advances along -Z")
	assert_almost_eq(ship.speed(), ship.acceleration, 0.05, "one second of full thrust")


func _test_speed_cap_holds() -> void:
	var ship := _ship()
	_step_for(ship, _thrust(), 30.0)
	assert_true(ship.speed() <= ship.max_speed + 0.01, "speed stays at or below the cap")
	assert_true(ship.speed() > ship.max_speed * 0.99, "and actually reaches the cap")


func _test_boost_accelerates_harder_but_does_not_raise_the_cap() -> void:
	# Position is the single authority on top speed: boost must not punch
	# through the ceiling, or the HUD's reported limit would be a lie.
	var plain := _ship()
	var boosted := _ship()
	_step_for(plain, _thrust(), 2.0)
	_step_for(boosted, _thrust(1.0), 2.0)

	assert_true(boosted.speed() > plain.speed() * 3.0, "boost accelerates much harder")
	assert_true(
		boosted.speed() <= boosted.max_speed + 0.01,
		"boost does not exceed the speed ceiling"
	)

	# Holding boost for a long time must not drift above the ceiling either.
	_step_for(boosted, _thrust(1.0), 30.0)
	assert_true(
		boosted.speed() <= boosted.max_speed + 0.01,
		"sustained boost still respects the ceiling"
	)


func _test_retro_thrust_reverses() -> void:
	var ship := _ship()
	_step_for(ship, _thrust(), 2.0)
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


func _test_local_speed_limit_overrides_default() -> void:
	var slow := _ship()
	slow.local_speed_limit = 100.0
	_step_for(slow, _thrust(), 20.0)
	assert_true(slow.speed() <= 100.01, "local limit caps speed below max_speed")
	assert_almost_eq(slow.speed(), 100.0, 0.5, "and is reached")

	var fast := _ship()
	fast.local_speed_limit = 4000.0
	_step_for(fast, _thrust(1.0), 30.0)
	assert_true(fast.speed() > fast.max_speed, "a raised local limit exceeds max_speed")
	assert_almost_eq(fast.speed(), 4000.0, 1.0, "and the raised limit is actually reached")

	var fallback := _ship()
	fallback.local_speed_limit = 0.0
	assert_almost_eq(
		fallback.base_speed_limit(), fallback.max_speed, 1e-6, "zero means no local constraint"
	)


func _test_lowering_the_limit_bleeds_rather_than_clamps() -> void:
	# Approaching a planet lowers the ceiling from cruise to approach speed.
	# That must decelerate the ship over time, not teleport it down.
	var ship := _ship()
	ship.local_speed_limit = 5000.0
	_step_for(ship, _thrust(1.0), 30.0)
	assert_true(ship.speed() > 4000.0, "at cruise before the ceiling drops")

	ship.local_speed_limit = 40.0
	ship.step(TICK, ShipInput.new())
	assert_true(ship.speed() > 40.0, "does not snap to the new ceiling in one tick")
	assert_true(ship.speed() > 4000.0, "barely slowed after a single tick")

	_step_for(ship, ShipInput.new(), 20.0)
	assert_true(ship.speed() <= 40.01, "eventually settles at the new ceiling")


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
	ship.step(0.0, _thrust())
	assert_almost_eq(ship.velocity.length(), 0.0, 1e-9, "zero delta produces no velocity")
