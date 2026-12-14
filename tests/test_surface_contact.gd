extends TestCase
## Verifies landing: penetration is resolved against the real terrain surface,
## inward motion is absorbed, tangential motion survives, and the ship is only
## "landed" when it is both touching and slow.

const TICK := 1.0 / 60.0
const RADIUS := 1000.0
const SHIP_RADIUS := 10.0

var _spawned: Array[ShipFlight] = []


func run() -> void:
	_test_no_contact_in_open_space()
	_test_penetrating_ship_is_pushed_to_the_surface()
	_test_inward_velocity_is_absorbed()
	_test_outward_velocity_is_preserved()
	_test_tangential_velocity_is_damped_not_killed()
	_test_contact_uses_the_terrain_surface()
	_test_multiple_bodies()
	_test_resting_detection()
	for ship in _spawned:
		ship.free()


func _ship() -> ShipFlight:
	var ship := ShipFlight.new()
	_spawned.append(ship)
	return ship


func _body(radius: float = RADIUS, terrain: PlanetTerrain = null) -> MassiveBody:
	var body := MassiveBody.new(SpacePos.new(), radius, radius * 13.0, "Test Body")
	body.terrain = terrain
	return body


func _test_no_contact_in_open_space() -> void:
	var ship := _ship()
	var start := SpacePos.new(0.0, 0.0, RADIUS * 3.0)
	ship.abs_pos = start.copy()
	ship.velocity = Vector3(0.0, 0.0, -50.0)

	var touching := SurfaceContact.resolve(ship, [_body()], SHIP_RADIUS, TICK)
	assert_eq(touching, null, "no contact far from the surface")
	assert_almost_eq(ship.abs_pos.distance_to(start), 0.0, 1e-9, "position untouched")
	assert_almost_eq(ship.velocity.z, -50.0, 1e-6, "velocity untouched")


func _test_penetrating_ship_is_pushed_to_the_surface() -> void:
	var ship := _ship()
	var body := _body()
	# 5 m below the mean surface, with the mean surface as the collision shape.
	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS - 5.0)

	var touching := SurfaceContact.resolve(ship, [body], SHIP_RADIUS, TICK)
	assert_eq(touching, body, "reports the body it touched")
	assert_almost_eq(
		ship.abs_pos.distance_to(body.abs_pos),
		RADIUS + SHIP_RADIUS,
		1e-3,
		"pushed out to the surface plus the ship radius"
	)


func _test_inward_velocity_is_absorbed() -> void:
	var ship := _ship()
	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS - 5.0)
	ship.velocity = Vector3(0.0, 0.0, -40.0)

	SurfaceContact.resolve(ship, [_body()], SHIP_RADIUS, TICK)
	assert_almost_eq(ship.velocity.z, 0.0, 1e-3, "downward motion is absorbed")


func _test_outward_velocity_is_preserved() -> void:
	var ship := _ship()
	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS - 5.0)
	ship.velocity = Vector3(0.0, 0.0, 40.0)

	SurfaceContact.resolve(ship, [_body()], SHIP_RADIUS, TICK)
	assert_true(ship.velocity.z > 0.0, "upward motion is not cancelled")


func _test_tangential_velocity_is_damped_not_killed() -> void:
	var ship := _ship()
	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS - 5.0)
	ship.velocity = Vector3(30.0, 0.0, -20.0)

	SurfaceContact.resolve(ship, [_body()], SHIP_RADIUS, TICK)
	assert_almost_eq(ship.velocity.z, 0.0, 1e-3, "inward component removed")
	assert_true(ship.velocity.x < 30.0, "ground friction slows the slide")
	assert_true(ship.velocity.x > 25.0, "but does not stop it dead in one tick")


func _test_contact_uses_the_terrain_surface() -> void:
	# A terrain with real relief: collision must follow the noise, not the
	# mean radius, or the ship would float above or sink into the ground.
	var terrain := PlanetTerrain.new(4242, RADIUS, 0.06, 1.6, 64, 32)
	var body := _body(RADIUS, terrain)
	var ship := _ship()

	# Start at the mean radius, which is below the peaks and above the basins.
	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS)
	var up := Vector3(0.0, 0.0, 1.0)
	var expected := terrain.collision_radius_at(up) + SHIP_RADIUS

	SurfaceContact.resolve(ship, [body], SHIP_RADIUS, TICK)
	assert_almost_eq(
		ship.abs_pos.distance_to(body.abs_pos),
		expected,
		1e-3,
		"rests on the terrain surface, not the mean radius"
	)


func _test_multiple_bodies() -> void:
	var ship := _ship()
	var far_body := MassiveBody.new(SpacePos.new(0.0, 0.0, -50000.0), 500.0, 6500.0, "Far")
	var near_body := _body()

	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS - 5.0)
	ship.velocity = Vector3(0.0, 0.0, -10.0)

	var touching := SurfaceContact.resolve(ship, [far_body, near_body], SHIP_RADIUS, TICK)
	assert_eq(touching, near_body, "resolves against the body actually being touched")


func _test_resting_detection() -> void:
	var ship := _ship()
	var body := _body()

	ship.abs_pos = SpacePos.new(0.0, 0.0, RADIUS + SHIP_RADIUS)
	ship.velocity = Vector3(0.5, 0.0, 0.0)
	assert_true(SurfaceContact.is_resting(ship, body), "slow and touching counts as landed")

	ship.velocity = Vector3(40.0, 0.0, 0.0)
	assert_false(SurfaceContact.is_resting(ship, body), "fast contact is not landed")

	ship.velocity = Vector3(0.1, 0.0, 0.0)
	assert_false(SurfaceContact.is_resting(ship, null), "no contact is not landed")
