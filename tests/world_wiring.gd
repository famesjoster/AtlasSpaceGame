extends Node
## Integration check: the real world scene must drive the ship's local speed
## limit from FlightRules every tick.
##
## The unit suites construct ShipFlight directly, so a wiring regression (the
## world forgetting to set local_speed_limit, or setting it after the thrust
## step) would leave every one of them green. This boots the actual scene.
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

	var failures: PackedStringArray = PackedStringArray()

	if bodies.is_empty():
		failures.append("world registered no massive bodies")
	else:
		var expected := FlightRules.speed_limit(ship.abs_pos, bodies)
		if ship.local_speed_limit <= 0.0:
			failures.append("local_speed_limit was never set by the world")
		elif absf(ship.local_speed_limit - expected) > 1e-3:
			failures.append(
				"local_speed_limit %.3f does not match FlightRules %.3f"
				% [ship.local_speed_limit, expected]
			)
		# Near the surface the limit must be far below open-space speed,
		# otherwise the rule is wired but not doing anything.
		if expected >= FlightRules.OPEN_SPACE_SPEED:
			failures.append("limit at spawn equals open-space speed; body not constraining")

	if failures.is_empty():
		print("world wiring: limit %.1f m/s at spawn" % ship.local_speed_limit)
		print("RESULT: world wiring PASS")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("world wiring: %s" % failure)
		print("RESULT: world wiring FAIL")
		get_tree().quit(1)
