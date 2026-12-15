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
		# Collision must follow the drawn mesh: same terrain instance, or the
		# ship lands on a planet nobody can see.
		if bodies[index].terrain != nodes[index].terrain:
			failures.append(
				"body %d does not share its node's terrain instance" % index
			)
		var expected: Vector3 = world.frame.localize(bodies[index].abs_pos)
		var actual: Vector3 = nodes[index].position
		if actual.distance_to(expected) > 1e-3:
			failures.append(
				"body %d node is at %s, expected %s" % [index, actual, expected]
			)

	var spawn_limit := ship.local_speed_limit

	if not bodies.is_empty():
		# The world's limit is RuleRules' body limit, raised by the escape ramp
		# that grows exponentially with distance from the star.
		var body_limit := FlightRules.speed_limit(ship.abs_pos, bodies)
		var expected_limit := body_limit
		var star_position: SpacePos = world.system.bodies[world.system.star_index].abs_pos
		var star_distance := ship.abs_pos.distance_to(star_position)
		if body_limit >= FlightRules.OPEN_SPACE_SPEED and star_distance > world.ESCAPE_START:
			var ramp: float = world.ESCAPE_BASE_SPEED * exp(
				(star_distance - world.ESCAPE_START) / world.ESCAPE_SCALE
			)
			expected_limit = maxf(body_limit, minf(ramp, world.INTERSTELLAR_SPEED))
		if ship.local_speed_limit <= 0.0:
			failures.append("local_speed_limit was never set by the world")
		elif absf(ship.local_speed_limit - expected_limit) > 1e-3:
			failures.append(
				"local_speed_limit %.3f does not match FlightRules %.3f"
					% [ship.local_speed_limit, expected_limit]
			)
		if FlightRules.speed_limit(ship.abs_pos, bodies) >= FlightRules.OPEN_SPACE_SPEED:
			failures.append("limit at spawn equals open-space speed; bodies not constraining")

	if failures.is_empty():
		await _check_landing(world, ship, bodies, failures)

	if failures.is_empty():
		await _check_visibility(world, ship, bodies, failures)

	if failures.is_empty():
		await _check_landed_visibility(world, ship, bodies, failures)

	if failures.is_empty():
		# The meshes on screen and the patch set collision uses must be the
		# same set, or the player lands on a planet nobody can see.
		for index in range(bodies.size()):
			# Bodies drawn as impostors are deliberately not patched at all.
			if world.impostors[index].visible:
				continue
			var node = nodes[index]
			var terrain: PlanetTerrain = bodies[index].terrain
			if terrain.patches.is_empty():
				failures.append("body %d has no selected patches" % index)
				continue
			if node.patch_node_count() != terrain.patches.size():
				failures.append(
					"body %d renders %d patch meshes for %d selected patches"
						% [index, node.patch_node_count(), terrain.patches.size()]
				)

	if failures.is_empty():
		print(
			"world wiring: %d bodies, limit %.1f m/s at spawn, ship landed on the primary"
			% [bodies.size(), spawn_limit]
		)
		print("RESULT: world wiring PASS")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("world wiring: %s" % failure)
		print("RESULT: world wiring FAIL")
		get_tree().quit(1)


## Index of the first rocky body - the star, when present, is not landable.
func _planet_index(bodies: Array) -> int:
	for index in range(bodies.size()):
		var body: MassiveBody = bodies[index]
		if not body.is_star:
			return index
	return 0


## Standing on a planet, that planet must be drawn as its real mesh. The
## impostor rule once compared the camera-to-centre distance against the far
## plane, which made the planet underfoot an impostor: the ground vanished and
## collision kept using terrain that was no longer drawn.
func _check_landed_visibility(
	world: Node, ship: ShipFlight, bodies: Array, failures: PackedStringArray
) -> void:
	var primary: MassiveBody = bodies[_planet_index(bodies)]
	var up := Vector3(0.0, 0.0, 1.0)
	var altitude := 100.0
	ship.abs_pos = SpacePos.new(
		primary.abs_pos.x,
		primary.abs_pos.y,
		primary.abs_pos.z + primary.surface_radius_towards(up) + altitude
	)
	ship.velocity = Vector3.ZERO
	for _frame in range(4):
		await get_tree().physics_frame

	var index := _planet_index(bodies)
	if world.impostors[index].visible:
		failures.append("the planet underfoot is drawn as an impostor")
	if not world.body_nodes[index].visible:
		failures.append("the planet underfoot is not drawn at all")


## Moves the ship through a range of distances and checks that every body is
## always drawable: either its real mesh, within the camera's far plane, or a
## visible impostor.
##
## This is the regression test for bodies vanishing when the impostor switch
## sat beyond the far plane: they were given their real mesh back and clipped.
func _check_visibility(
	world: Node, ship: ShipFlight, bodies: Array, failures: PackedStringArray
) -> void:
	var primary: MassiveBody = bodies[_planet_index(bodies)]
	var away := Vector3(primary.abs_pos.x, primary.abs_pos.y, primary.abs_pos.z)
	if away.length_squared() < 1e-6:
		away = Vector3(0.0, 0.0, 1.0)
	away = away.normalized()

	for distance: float in [80000.0, 150000.0, 400000.0, 1000000.0, 3000000.0]:
		ship.abs_pos = SpacePos.new(
			primary.abs_pos.x + away.x * distance,
			primary.abs_pos.y + away.y * distance,
			primary.abs_pos.z + away.z * distance
		)
		ship.velocity = Vector3.ZERO
		for _frame in range(3):
			await get_tree().physics_frame

		var far: float = world.ship_camera.far
		for index in range(bodies.size()):
			var node_visible: bool = world.body_nodes[index].visible
			var impostor_visible: bool = world.impostors[index].visible

			if not node_visible and not impostor_visible:
				failures.append(
					"body %d is invisible at %.0f m from the primary" % [index, distance]
				)
			if node_visible:
				var body_distance: float = bodies[index].distance_from(ship.abs_pos)
				if body_distance > far:
					failures.append(
						"body %d real mesh at %.0f m is beyond the far plane %.0f m"
							% [index, body_distance, far]
					)
			if impostor_visible:
				var impostor_distance: float = world.impostor_distance
				if impostor_distance > far:
					failures.append(
						"body %d impostor at %.0f m is beyond the far plane %.0f m"
							% [index, impostor_distance, far]
					)


## Drops the ship onto the primary and checks it actually stops on the
## surface rather than sinking through or hovering above it.
func _check_landing(
	world: Node, ship: ShipFlight, bodies: Array, failures: PackedStringArray
) -> void:
	var primary: MassiveBody = bodies[_planet_index(bodies)]
	var up := Vector3(0.0, 0.0, 1.0)
	var start := primary.surface_radius_towards(up) + 60.0

	ship.abs_pos = SpacePos.new(primary.abs_pos.x, primary.abs_pos.y, primary.abs_pos.z + start)
	ship.velocity = Vector3(0.0, 0.0, -60.0)

	for _frame in range(240):
		await get_tree().physics_frame

	if not world.grounded:
		failures.append("ship never came to rest on the surface")
		return

	var dx := ship.abs_pos.x - primary.abs_pos.x
	var dy := ship.abs_pos.y - primary.abs_pos.y
	var dz := ship.abs_pos.z - primary.abs_pos.z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	var direction := Vector3(dx, dy, dz) / distance
	var expected: float = primary.surface_radius_towards(direction) + world.ship_radius

	if distance < expected - 0.5:
		failures.append(
			"ship sank below the surface: %.2f m, expected at least %.2f m"
				% [distance, expected]
		)
	if distance > expected + 1.0:
		failures.append(
			"ship floated above the surface: %.2f m, expected near %.2f m"
				% [distance, expected]
		)
	if ship.speed() > SurfaceContact.RESTING_SPEED:
		failures.append("ship still moving at %.2f m/s after landing" % ship.speed())

