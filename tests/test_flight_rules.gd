extends TestCase
## Verifies the position-dependent speed ceiling (Elite Dangerous-style
## flight rules): fast in open space, slow near a planet, smooth in between,
## and governed by the most restrictive body rather than the nearest one.

const RADIUS := 1000.0
const INFLUENCE := 100000.0


func run() -> void:
	_test_open_space_is_unconstrained()
	_test_surface_speed_is_the_floor()
	_test_limit_rises_monotonically_with_distance()
	_test_curve_is_smoothstep_not_a_linear_ramp()
	_test_no_cliff_at_the_influence_boundary()
	_test_most_restrictive_body_wins_not_the_nearest()
	_test_dominant_body_is_the_constraining_body()
	_test_degenerate_influence_radius_still_floors_at_the_surface()


func _planet() -> MassiveBody:
	return MassiveBody.new(SpacePos.new(), RADIUS, INFLUENCE)


func _at_distance(distance: float) -> SpacePos:
	return SpacePos.new(0.0, 0.0, distance)


func _limit_at(distance: float) -> float:
	return FlightRules.speed_limit(_at_distance(distance), [_planet()])


func _test_open_space_is_unconstrained() -> void:
	assert_almost_eq(_limit_at(INFLUENCE * 10.0), FlightRules.OPEN_SPACE_SPEED, 1e-3, "open space")


func _test_surface_speed_is_the_floor() -> void:
	assert_almost_eq(_limit_at(RADIUS), FlightRules.SURFACE_SPEED, 1e-3, "at the surface")
	assert_almost_eq(_limit_at(0.0), FlightRules.SURFACE_SPEED, 1e-3, "inside the body")
	assert_true(_limit_at(RADIUS * 2.0) > FlightRules.SURFACE_SPEED, "above the surface is faster")


func _test_limit_rises_monotonically_with_distance() -> void:
	var previous := -1.0
	for distance: float in [2000.0, 5000.0, 10000.0, 25000.0, 50000.0, 90000.0]:
		var limit := _limit_at(distance)
		if limit <= previous:
			assert_true(false, "limit did not rise at %.0f m (%.1f after %.1f)" % [distance, limit, previous])
			return
		previous = limit
	assert_true(previous > FlightRules.SURFACE_SPEED, "limit rises with distance")


func _test_curve_is_smoothstep_not_a_linear_ramp() -> void:
	# At t = 0.25 smoothstep gives 0.15625 while a linear ramp gives 0.25.
	# On this body that is 815 m/s versus 1280 m/s, far outside any tolerance,
	# so this pins the easing actually used.
	var quarter_distance := RADIUS + 0.25 * (INFLUENCE - RADIUS)
	var smoothstep_value := FlightRules.SURFACE_SPEED \
		+ (FlightRules.OPEN_SPACE_SPEED - FlightRules.SURFACE_SPEED) * 0.15625
	var linear_value := FlightRules.SURFACE_SPEED \
		+ (FlightRules.OPEN_SPACE_SPEED - FlightRules.SURFACE_SPEED) * 0.25
	var actual := _limit_at(quarter_distance)
	assert_almost_eq(actual, smoothstep_value, 2.0, "quarter point follows smoothstep")
	assert_true(absf(actual - linear_value) > 100.0, "quarter point is not a linear ramp")


func _test_no_cliff_at_the_influence_boundary() -> void:
	var just_inside := _limit_at(INFLUENCE - 1.0)
	assert_almost_eq(just_inside, FlightRules.OPEN_SPACE_SPEED, 1.0, "continuous at the boundary")
	var outside := _limit_at(INFLUENCE + 1.0)
	assert_almost_eq(outside, FlightRules.OPEN_SPACE_SPEED, 1.0, "unchanged just outside")


func _test_most_restrictive_body_wins_not_the_nearest() -> void:
	# A close, weak body allows 2482 m/s; a distant planet allows only 518.
	# The planet must win even though it is four times further away.
	var planet := _planet()
	var moon := MassiveBody.new(SpacePos.new(0.0, 0.0, 15000.0), 100.0, 10000.0)
	var position := SpacePos.new(0.0, 0.0, 20000.0)

	var planet_only := FlightRules.speed_limit(position, [planet])
	var moon_only := FlightRules.speed_limit(position, [moon])
	var both := FlightRules.speed_limit(position, [planet, moon])

	# Expected values derive from the smoothstep easing and the current speed
	# constants, so tuning the constants does not invalidate the test.
	var span_planet := INFLUENCE - RADIUS
	var t_planet := (20000.0 - RADIUS) / span_planet
	var smooth_planet := t_planet * t_planet * (3.0 - 2.0 * t_planet)
	var expected_planet := lerpf(FlightRules.SURFACE_SPEED, FlightRules.OPEN_SPACE_SPEED, smooth_planet)

	var t_moon := (5000.0 - 100.0) / (10000.0 - 100.0)
	var smooth_moon := t_moon * t_moon * (3.0 - 2.0 * t_moon)
	var expected_moon := lerpf(FlightRules.SURFACE_SPEED, FlightRules.OPEN_SPACE_SPEED, smooth_moon)

	assert_almost_eq(planet_only, expected_planet, 3.0, "planet limit at 20 km")
	assert_almost_eq(moon_only, expected_moon, 3.0, "moon limit at 5 km")
	assert_true(
		moon_only > planet_only, "the nearer body is the less restrictive one here"
	)
	assert_almost_eq(both, planet_only, 1e-6, "the more restrictive body wins")


func _test_dominant_body_is_the_constraining_body() -> void:
	var planet := _planet()
	var moon := MassiveBody.new(SpacePos.new(0.0, 0.0, 15000.0), 100.0, 10000.0)
	var position := SpacePos.new(0.0, 0.0, 20000.0)
	assert_eq(
		FlightRules.dominant_body(position, [planet, moon]),
		planet,
		"reports the body setting the lowest limit, not the nearest"
	)
	assert_eq(
		FlightRules.dominant_body(SpacePos.new(0.0, 0.0, 10.0e6), [planet, moon]),
		null,
		"null in open space"
	)


func _test_degenerate_influence_radius_still_floors_at_the_surface() -> void:
	# A body whose influence equals its radius would otherwise step straight
	# from 40 m/s to 5000 m/s with no taper at all.
	var degenerate := MassiveBody.new(SpacePos.new(), RADIUS, RADIUS)
	assert_true(degenerate.influence_radius > degenerate.radius, "influence is widened")
	assert_almost_eq(
		FlightRules.speed_limit(_at_distance(RADIUS), [degenerate]),
		FlightRules.SURFACE_SPEED,
		1e-3,
		"surface speed is preserved"
	)
