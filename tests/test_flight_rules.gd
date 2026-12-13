extends TestCase
## Verifies the position-dependent speed ceiling (Elite Dangerous-style
## flight rules): fast in open space, slow near a planet, never discontinuous.

const RADIUS := 1000.0
const INFLUENCE := 100000.0


func run() -> void:
	_test_open_space_is_unconstrained()
	_test_surface_speed_is_the_floor()
	_test_limit_rises_monotonically_with_distance()
	_test_limit_is_continuous_at_the_influence_boundary()
	_test_most_restrictive_body_wins()
	_test_dominant_body()
	_test_inside_the_body_is_clamped()


func _planet() -> MassiveBody:
	return MassiveBody.new(SpacePos.new(), RADIUS, INFLUENCE)


func _at_distance(distance: float) -> SpacePos:
	return SpacePos.new(0.0, 0.0, distance)


func _test_open_space_is_unconstrained() -> void:
	var limit := FlightRules.speed_limit(_at_distance(INFLUENCE * 10.0), [_planet()])
	assert_almost_eq(limit, FlightRules.OPEN_SPACE_SPEED, 1e-3, "no constraint far away")


func _test_surface_speed_is_the_floor() -> void:
	var planet := _planet()
	var at_surface := FlightRules.speed_limit(_at_distance(RADIUS), [planet])
	assert_almost_eq(at_surface, FlightRules.SURFACE_SPEED, 1e-3, "surface speed at the surface")
	var below_surface := FlightRules.speed_limit(_at_distance(RADIUS * 0.5), [planet])
	assert_almost_eq(
		below_surface, FlightRules.SURFACE_SPEED, 1e-3, "never slower than the floor"
	)


func _test_limit_rises_monotonically_with_distance() -> void:
	var planet := _planet()
	var distances := [2000.0, 5000.0, 10000.0, 25000.0, 50000.0, 90000.0]
	var previous := -1.0
	for distance: float in distances:
		var limit := FlightRules.speed_limit(_at_distance(distance), [planet])
		if limit < previous:
			assert_true(false, "limit fell at %.0f m (%.1f after %.1f)" % [distance, limit, previous])
			return
		if limit <= previous:
			assert_true(false, "limit did not rise at %.0f m" % distance)
			return
		previous = limit
	assert_true(previous > FlightRules.SURFACE_SPEED, "limit rises with distance")


func _test_limit_is_continuous_at_the_influence_boundary() -> void:
	var planet := _planet()
	var just_inside := FlightRules.speed_limit(_at_distance(INFLUENCE - 1.0), [planet])
	assert_almost_eq(
		just_inside,
		FlightRules.OPEN_SPACE_SPEED,
		1.0,
		"no cliff when crossing into a body's influence"
	)


func _test_most_restrictive_body_wins() -> void:
	# Close to a small moon, far from a planet that would otherwise allow more.
	var moon := MassiveBody.new(SpacePos.new(0.0, 0.0, 5000.0), 500.0, 20000.0)
	var planet := _planet()
	var position := SpacePos.new(0.0, 0.0, 6000.0)

	var with_both := FlightRules.speed_limit(position, [planet, moon])
	var moon_only := FlightRules.speed_limit(position, [moon])
	var planet_only := FlightRules.speed_limit(position, [planet])

	assert_almost_eq(with_both, minf(moon_only, planet_only), 1e-3, "takes the minimum")
	assert_true(with_both <= moon_only + 1e-3, "never exceeds either single-body limit")


func _test_dominant_body() -> void:
	var near := MassiveBody.new(SpacePos.new(0.0, 0.0, 5000.0), 500.0, 20000.0)
	var far := MassiveBody.new(SpacePos.new(), RADIUS, INFLUENCE)
	assert_eq(
		FlightRules.dominant_body(SpacePos.new(0.0, 0.0, 6000.0), [far, near]),
		near,
		"picks the nearer body"
	)
	assert_eq(
		FlightRules.dominant_body(SpacePos.new(0.0, 0.0, 10.0e6), [far, near]),
		null,
		"returns null in open space"
	)


func _test_inside_the_body_is_clamped() -> void:
	# A ship below the surface during a crash or a debug teleport must not
	# produce a negative or zero ceiling.
	var limit := FlightRules.speed_limit(SpacePos.new(), [_planet()])
	assert_almost_eq(limit, FlightRules.SURFACE_SPEED, 1e-3, "centre of the body is clamped")
