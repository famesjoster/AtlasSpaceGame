extends TestCase
## Verifies the on-foot controller: gravity pulls it down, input walks it,
## friction stops it, and it cannot stand inside the ground.

const TICK := 1.0 / 60.0

var _spawned: Array[PlayerController] = []


func run() -> void:
	_test_gravity_pulls_down()
	_test_walking_moves_along_forward()
	_test_friction_brings_it_to_rest()
	_test_contact_stops_a_falling_player()
	_test_up_follows_gravity()
	for player in _spawned:
		player.free()


func _player() -> PlayerController:
	var player := PlayerController.new()
	_spawned.append(player)
	return player


func _run(player: PlayerController, seconds: float, move: Vector2 = Vector2.ZERO) -> void:
	var ticks := int(round(seconds / TICK))
	for i in range(ticks):
		player.step(TICK, move, Vector2.ZERO, false)


func _test_gravity_pulls_down() -> void:
	var player := _player()
	player.gravity = Vector3(0.0, -9.8, 0.0)
	_run(player, 1.0)
	assert_true(player.velocity.y < -9.0, "gravity accelerates downward")
	assert_true(player.abs_pos.y < -4.0, "and the player falls")


func _test_walking_moves_along_forward() -> void:
	var player := _player()
	player.grounded = true
	_run(player, 1.0, Vector2(0.0, 1.0))
	assert_true(player.abs_pos.z < -1.0, "forward input moves along -Z")
	assert_true(player.speed() > 1.0, "and reaches walking speed")


func _test_friction_brings_it_to_rest() -> void:
	var player := _player()
	player.grounded = true
	_run(player, 1.0, Vector2(0.0, 1.0))
	var moving := player.speed()
	assert_true(moving > 1.0, "was moving")
	_run(player, 2.0)
	assert_true(player.speed() < moving * 0.1, "friction brings it to rest")


func _test_contact_stops_a_falling_player() -> void:
	var body := MassiveBody.new(SpacePos.new(), 1000.0, 13000.0, "Ground")
	var player := _player()
	player.abs_pos = SpacePos.new(0.0, 0.0, 1000.0 + PlayerController.RADIUS - 0.5)
	player.gravity = Vector3(0.0, 0.0, -9.8)

	SurfaceContact.resolve(player, [body], PlayerController.RADIUS, TICK)
	var distance := player.abs_pos.distance_to(body.abs_pos)
	assert_almost_eq(
		distance, 1000.0 + PlayerController.RADIUS, 1e-2, "pushed out to standing on the surface"
	)
	assert_true(player.velocity.z >= -1e-3, "inward velocity absorbed")


func _test_up_follows_gravity() -> void:
	var player := _player()
	player.gravity = Vector3(0.0, 0.0, -9.8)
	_run(player, 0.5)
	# Gravity pulls along -Z, so up becomes +Z.
	assert_true(player.up.z > 0.9, "up reorients to oppose gravity (got %s)" % player.up)
