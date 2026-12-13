extends Node
## Integration check: the real world scene must build every body in its system
## and drive the ship's local speed limit from FlightRules each tick.
##
## The unit suites construct these objects directly, so a wiring regression
## (a body never instantiated, a node not positioned, the limit set after the
## thrust step) would leave every one of them green. This boots the actual
## scene.
##
## Run by tools/test.sh.

const WORLD_SCENE := preload("res://src/world/space_world.tscn")


func _ready() -> void:
	var world := WORLD_SCENE.instantiate()
	add_child(world)

	# Let the world run a couple of ticks so anything set in _ready and in
	# _physics_process has happened.
	await get_tree().physics_frame
	await get_tree().physics_frame

	var ship: ShipFlight = world.ship
	var bodies: Array = world.bodies
	var nodes: Array = world.body_nodes

	var failures: PackedStringArray = PackedStringArray()

	if bodies.is_empty():
		failures.append("world registered no massive bodies")
	if nodes.size() != bodies.size():
		failures.append(
			"body_nodes (%d) and bodies (%d) are out of step" % [nodes.size(), bodies.size()]
		)
	if world.system == null or bodies.size() != world.system.bodies.size():
		failures.append("world did not build every body in its system")

	for index in range(mini(nodes.size(), bodies.size())):
		var expected: Vector3 = world.frame.localize(bodies[index].abs_pos)
		var actual: Vector3 = nodes[index].position
		if actual.distance_to(expected) > 1e-3:
			failures.append(
				"body %d node is at %s, expected %s" % [index, actual, expected]
			)

	if not bodies.is_empty():
		var expected_limit := FlightRules.speed_limit(ship.abs_pos, bodies)
		if ship.local_speed_limit <= 0.0:
			failures.append("local_speed_limit was never set by the world")
		elif absf(ship.local_speed_limit - expected_limit) > 1e-3:
			failures.append(
				"local_speed_limit %.3f does not match FlightRules %.3f"
					% [ship.local_speed_limit, expected_limit]
			)
		if expected_limit >= FlightRules.OPEN_SPACE_SPEED:
			failures.append("limit at spawn equals open-space speed; bodies not constraining")

	if failures.is_empty():
		print(
			"world wiring: %d bodies, limit %.1f m/s at spawn"
			% [bodies.size(), ship.local_speed_limit]
		)
		print("RESULT: world wiring PASS")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("world wiring: %s" % failure)
		print("RESULT: world wiring FAIL")
		get_tree().quit(1)
