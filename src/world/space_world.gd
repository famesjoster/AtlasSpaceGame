extends Node3D
## Owner of the simulation: holds the [Frame], steps the ship or the player,
## and remaps absolute positions into the current local frame each tick.
##
## The world is described by a [StarSystem], which may contain zero bodies,
## one, or many. Nothing here may assume a single planet.

const PLANET_SCENE := preload("res://src/planet/planet.tscn")

## Seed for the demo system. Changing it moves the companion bodies.
@export var system_seed := 2026

## Life prevalence multiplier. 1.0 is the intended world (most worlds barren);
## raised while developing so interesting worlds are common. Override per run
## with --life=N.
@export var life_abundance := 1.0

## Collision radius of the ship, metres.
@export var ship_radius := 12.0

## Beyond this distance a body is drawn as a scaled impostor instead of its
## real mesh, so it stays visible past the camera's far plane.
@export var impostor_threshold := 30000.0

## Distance at which impostors are parked, in front of the camera. Must stay
## comfortably inside the camera's far plane.
@export var impostor_distance := 40000.0

@onready var ship: ShipFlight = $Ship
@onready var player: PlayerController = $Player
@onready var ship_camera: Camera3D = $Ship/Camera3D
@onready var interior: Node3D = $Ship/Interior
@onready var readout: Label = $HUD/Readout
@onready var haze: ColorRect = $HUD/Haze

var frame := Frame.new()

var system: StarSystem

## Runtime handles for every body, parallel to [member body_nodes].
var bodies: Array[MassiveBody] = []

## Visual nodes for every body, parallel to [member bodies].
var body_nodes: Array[Node3D] = []

## Scaled proxies for distant bodies, parallel to [member bodies].
var impostors: Array[MeshInstance3D] = []

## Body the active entity is touching, or null when clear of everything.
var touching_body: MassiveBody = null

## True when the active entity is resting on a surface.
var grounded := false

## True while the pilot is in the seat; false when on foot.
var piloting := true

enum Mode { SYSTEM, INTERSTELLAR }

## Whether the ship is inside a star system or in interstellar space.
var mode := Mode.SYSTEM

## True while the pilot is walking around inside the ship rather than flying
## it or standing on a surface.
var in_cabin := false
var cabin_local := Vector3.ZERO
var cabin_yaw := 0.0
var cabin_pitch := 0.0

## Arrival is armed only once the ship has left the star it departed from;
## otherwise entering interstellar space immediately "arrives" back at it.
var _arrival_armed := false

## The seeded galaxy of reachable stars.
var galaxy: Galaxy

## Index into [member galaxy] of the system currently loaded.
var current_system_index := 0

## Markers drawn for galaxy stars while in interstellar mode.
var star_markers: Array[MeshInstance3D] = []

## Distance from the star at which the ship leaves the system.
const ESCAPE_DISTANCE := 2.0e8

## Exponential speed ramp as the ship leaves a system. It only begins beyond
## ESCAPE_START - the outermost orbit - and is suppressed while any body is
## still constraining speed, so a planet's gravity well still slows you down.
## With base 100 km/s and a 1e6 m scale the ramp reaches the interstellar
## ceiling about ten seconds after it starts.
const ESCAPE_BASE_SPEED := 1.0e5
const ESCAPE_SCALE := 1.0e6
const ESCAPE_START := 4.0e6

## Speed ceiling in interstellar space.
const INTERSTELLAR_SPEED := 5.0e15

## Distance at which arriving at a star loads its system.
const ARRIVAL_DISTANCE := 2.0e14

signal system_changed


func _ready() -> void:
	# User args live after "--", but tools/run.sh forwards its arguments
	# straight to Godot, so check the raw command line too.
	for argument in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if argument.begins_with("--life="):
			life_abundance = float(argument.trim_prefix("--life="))
	LifeProfile.abundance = life_abundance

	galaxy = Galaxy.generate(500, system_seed)
	_build_star_markers()
	_load_system(0)
	_apply_sky()

	ship.abs_pos = system.spawn_position.copy()
	ship.velocity = Vector3.ZERO
	if not system.spawn_facing.is_zero_approx():
		ship.basis = Basis.looking_at(system.spawn_facing.normalized(), Vector3.UP)
	player.abs_pos = ship.abs_pos.copy()

	frame.rebase_to(ship.abs_pos)
	_sync_transforms()

	ship_camera.current = true
	player.camera.current = false
	# The cockpit camera sits inside the cabin; draw the room only when the
	# pilot is on foot.
	interior.visible = false


## Loads galaxy star [param index] as the current system.
func _load_system(index: int) -> void:
	current_system_index = index
	var star := galaxy.stars[index]
	system = StarSystem.demo_system(star.system_seed)
	_build_bodies()
	ship.abs_pos = system.spawn_position.copy()
	ship.velocity = Vector3.ZERO
	if not system.spawn_facing.is_zero_approx():
		ship.basis = Basis.looking_at(system.spawn_facing.normalized(), Vector3.UP)
	player.abs_pos = ship.abs_pos.copy()
	player.velocity = Vector3.ZERO
	frame.rebase_to(ship.abs_pos)


## Clears the previous system's visuals and rebuilds for the current one.
func _build_bodies() -> void:
	for node in body_nodes:
		node.queue_free()
	for impostor in impostors:
		impostor.queue_free()
	body_nodes.clear()
	bodies.clear()
	impostors.clear()
	for definition: CelestialBodyDef in system.bodies:
		var node = PLANET_SCENE.instantiate()
		node.planet_radius = definition.radius
		node.planet_seed = definition.body_seed
		node.is_star = definition.body_type == CelestialBodyDef.BodyType.STAR
		node.abs_pos = definition.abs_pos
		add_child(node)
		var body := definition.to_massive_body()
		body.terrain = node.terrain
		body_nodes.append(node)
		bodies.append(body)
		impostors.append(_build_impostor(definition))


func _build_star_markers() -> void:
	for star in galaxy.stars:
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 8
		mesh.rings = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = star.colour
		material.emission_enabled = true
		material.emission = star.colour
		var marker := MeshInstance3D.new()
		marker.mesh = mesh
		marker.material_override = material
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.visible = false
		add_child(marker)
		star_markers.append(marker)


## Leaves the current system for the galactic map, keeping the ship's offset
## from the system's star so the transition has no jump in position.
func _enter_interstellar() -> void:
	if mode == Mode.INTERSTELLAR:
		return
	mode = Mode.INTERSTELLAR
	_arrival_armed = false
	# Strong damping in warp space: at 5e15 m/s the ship would otherwise never
	# slow down in any usable time (linear_damping 0.15/s takes ~15 s just to
	# fall to 1/e). In-system braking stays as it was.
	ship.linear_damping = 0.8
	var origin := galaxy.stars[current_system_index].position
	ship.abs_pos = ship.abs_pos.moved_by(origin)
	player.abs_pos = ship.abs_pos.copy()
	frame.rebase_to(ship.abs_pos)

	for node in body_nodes:
		node.visible = false
	for impostor in impostors:
		impostor.visible = false
	for marker in star_markers:
		marker.visible = true
	# Hide the decorative sky in interstellar space so the galaxy stars are
	# the only stars you see - what you see is what you can fly to.
	var environment: Environment = $WorldEnvironment.environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.sky = null


## Arrives at galaxy star [param index] and loads its system.
func _enter_system(index: int) -> void:
	mode = Mode.SYSTEM
	ship.linear_damping = 0.15
	for marker in star_markers:
		marker.visible = false
	_load_system(index)
	_apply_sky()
	system_changed.emit()


func _apply_sky() -> void:
	var sky := Sky.new()
	var material := PanoramaSkyMaterial.new()
	# The sky is the galaxy catalogue seen from this system's star, so what you
	# see is what you can jump to.
	material.panorama = StarfieldTexture.from_galaxy(
		galaxy, galaxy.stars[current_system_index].position
	)
	sky.sky_material = material

	var environment: Environment = $WorldEnvironment.environment
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY


## A unit-radius sphere that stands in for a body at range. Coloured from the
## planet palette so the swap is not a jarring change of hue.
func _build_impostor(definition: CelestialBodyDef) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12

	var material := StandardMaterial3D.new()
	if definition.body_type == CelestialBodyDef.BodyType.STAR:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.86, 0.55)
		material.emission_enabled = true
		material.emission = Color(1.0, 0.82, 0.48)
		material.emission_energy_multiplier = 1.6
	else:
		# Match the body's own palette so the impostor reads as the same world.
		var profile := PlanetProfile.from_seed(definition.body_seed)
		material.albedo_color = profile.average_colour()
		material.roughness = 1.0
		material.metallic_specular = 0.0

	var impostor := MeshInstance3D.new()
	impostor.name = "Impostor_%s" % definition.display_name.replace(" ", "")
	impostor.mesh = mesh
	impostor.material_override = material
	impostor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	impostor.visible = false
	add_child(impostor)
	return impostor


func _physics_process(delta: float) -> void:
	ship.gravity = GravityField.acceleration_at(ship.abs_pos, bodies)

	if Input.is_action_just_pressed("toggle_pilot"):
		toggle_pilot()

	if piloting:
		var ship_input := Controls.read_ship_input()
		if mode == Mode.SYSTEM:
			var body_limit := FlightRules.speed_limit(ship.abs_pos, bodies)
			ship.local_speed_limit = body_limit
			# In open space, past the outermost orbit, the ceiling ramps up
			# exponentially with distance from the star. Suppressed whenever a
			# body is constraining flight, so planets still slow you down.
			var star_position: SpacePos = system.bodies[system.star_index].abs_pos
			var star_distance := ship.abs_pos.distance_to(star_position)
			if (
				body_limit >= FlightRules.OPEN_SPACE_SPEED
				and star_distance > ESCAPE_START
			):
				var ramp := ESCAPE_BASE_SPEED * exp(
					(star_distance - ESCAPE_START) / ESCAPE_SCALE
				)
				ship.local_speed_limit = maxf(body_limit, minf(ramp, INTERSTELLAR_SPEED))
		else:
			ship.local_speed_limit = INTERSTELLAR_SPEED

		ship.step(delta, ship_input)
		if mode == Mode.SYSTEM:
			touching_body = SurfaceContact.resolve(ship, bodies, ship_radius, delta)
			grounded = SurfaceContact.is_resting(ship, touching_body)
		else:
			touching_body = null
			grounded = false
	elif in_cabin:
		_update_cabin_walk(delta)
	else:
		player.gravity = GravityField.acceleration_at(player.abs_pos, bodies)
		player.up = GravityField.up_at(player.abs_pos, bodies)
		var player_input := Controls.read_player_input(delta)
		player.step(
			delta,
			player_input["move"],
			player_input["look"],
			player_input["sprint"]
		)
		touching_body = SurfaceContact.resolve(player, bodies, PlayerController.RADIUS, delta)
		grounded = SurfaceContact.is_resting(player, touching_body)
		player.grounded = grounded
		player.sync_camera()

	_update_mode(delta)
	_update_sun()
	_update_camera_range()
	_update_detail_levels()

	if frame.should_rebase(active_position()):
		frame.rebase_to(active_position())

	_sync_transforms()


## Widens the camera's far plane to cover the horizon of whatever body is
## nearest, and parks impostors just inside it.
##
## A fixed 60 km far plane works on a 3 km rock. On a 40 km planet seen from
## 8 km up the horizon is 25 km away, and from 100 km up it is 90 km - without
## this the terrain simply ends in mid-air.
## Points the sunlight from the star towards the active entity, so orbiting to
## the far side of a planet actually leaves you in its shadow.
## Handles the warp transition and interstellar arrival.
func _update_mode(_delta: float) -> void:
	if mode == Mode.SYSTEM:
		if ship.abs_pos.distance_to(SpacePos.new()) > ESCAPE_DISTANCE:
			_enter_interstellar()
		return

	# Galaxy stars are drawn at a fixed distance in front of the camera,
	# scaled by their true distance: this keeps every coordinate small (no
	# huge camera range, which used to blow up the renderer's light culler)
	# while preserving each star's direction and relative brightness.
	var view_distance := ship_camera.far * 0.45
	for index in range(galaxy.stars.size()):
		var star: Galaxy.Star = galaxy.stars[index]
		var to_star := Vector3(
			star.position.x - ship.abs_pos.x,
			star.position.y - ship.abs_pos.y,
			star.position.z - ship.abs_pos.z
		)
		var marker := star_markers[index]
		if to_star.length_squared() < 1e-6:
			marker.visible = false
			continue
		marker.visible = true
		# Anchor to whoever is looking. Using the player node here white-screened
		# the ship's view: the player is left behind in warp space, so every
		# marker sat at the player's position instead of the camera's.
		var viewer := ship.position if piloting else player.position
		marker.position = viewer + to_star.normalized() * view_distance
		# A point of light: fixed angular size, so it does not grow to a wall
		# as you approach.
		var angular := 0.0035
		marker.scale = Vector3.ONE * (view_distance * angular)

	if not _arrival_armed:
		if ship.abs_pos.distance_to(galaxy.stars[current_system_index].position) > ARRIVAL_DISTANCE * 2.0:
			_arrival_armed = true
		return

	for index in range(galaxy.stars.size()):
		if ship.abs_pos.distance_to(galaxy.stars[index].position) < ARRIVAL_DISTANCE:
			_enter_system(index)
			return


func _update_sun() -> void:
	if system == null:
		return
	var star := system.star_position()
	if star == null:
		return
	var position := active_position()
	var direction := Vector3(
		position.x - star.x, position.y - star.y, position.z - star.z
	)
	if direction.length_squared() < 1e-6:
		return
	# A DirectionalLight3D shines along -Z of its basis, so looking_at a
	# direction makes it travel that way.
	$Sun.transform = Transform3D(Basis.looking_at(direction.normalized(), Vector3.UP), Vector3.ZERO)


func _update_camera_range() -> void:
	var position := active_position()
	var body := FlightRules.dominant_body(position, bodies)

	var far := 60000.0
	var near := 0.5
	if mode == Mode.INTERSTELLAR:
		# Markers are drawn in scaled space at 0.45x far, so the camera range
		# stays ordinary and all coordinates stay small.
		far = 60000.0
		near = 0.5
	elif body != null:
		var altitude := maxf(body.altitude_of(position), 1.0)
		var horizon := sqrt(2.0 * body.radius * altitude)
		far = clampf(maxf(60000.0, horizon * 4.0), 60000.0, 4000000.0)
		# Keep the near/far ratio around 50000:1, which a 24-bit depth buffer
		# handles without obvious z-fighting.
		near = clampf(far * 2.0e-5, 0.25, 200.0)

	ship_camera.far = far
	ship_camera.near = near
	if player.camera != null:
		player.camera.far = far
		# Inside the cabin the walls are a few metres away; a near plane derived
		# from altitude (up to 200 m) clips them out of view.
		player.camera.near = 0.05 if in_cabin else near

	impostor_distance = far * 0.45


## Rebuilds a body's mesh when the viewer crosses an altitude band. Skipped
## for bodies currently drawn as impostors, where the mesh is not visible.
func _update_detail_levels() -> void:
	var viewer := active_position()
	# Faster movement means a wider rebuild interval: at cruise speed the
	# camera crosses hundreds of metres per tick and fine detail is invisible
	# anyway, so rebuilding every tick would freeze the game for no gain.
	var speed := ship.speed() if piloting else player.speed()
	var threshold := speed * 0.75

	for index in range(bodies.size()):
		if impostors[index].visible:
			continue
		body_nodes[index].update_lod(viewer, threshold)
		body_nodes[index].update_vegetation(
			frame.localize(viewer) - body_nodes[index].position
		)


func active_position() -> SpacePos:
	return ship.abs_pos if piloting else player.abs_pos


func _near_surface() -> bool:
	var body := FlightRules.dominant_body(ship.abs_pos, bodies)
	if body == null:
		return false
	return body.altitude_above_surface(ship.abs_pos) < 200.0


func _enter_cabin() -> void:
	in_cabin = true
	interior.visible = true
	cabin_local = Vector3(0.0, -1.4, 2.0)
	cabin_yaw = 0.0
	cabin_pitch = 0.0
	player.camera.current = true
	ship_camera.current = false


func _update_cabin_walk(delta: float) -> void:
	var input := Controls.read_player_input(delta)
	var move: Vector2 = input["move"]
	var look: Vector2 = input["look"]
	cabin_yaw -= look.x * 0.0022
	cabin_pitch = clampf(cabin_pitch - look.y * 0.0022, -1.2, 1.2)

	var local_basis := Basis(Vector3.UP, cabin_yaw)
	cabin_local += local_basis * Vector3(move.x, 0.0, -move.y) * 6.0 * delta
	cabin_local.x = clampf(cabin_local.x, -2.6, 2.6)
	cabin_local.z = clampf(cabin_local.z, -5.2, 5.2)
	cabin_local.y = -1.4

	player.abs_pos = ship.abs_pos.translated(ship.basis * cabin_local)
	player.basis = ship.basis * local_basis
	player.up = ship.basis.y
	player.aim_at(cabin_pitch)
	player.sync_camera()


func toggle_pilot() -> void:
	in_cabin = false
	piloting = not piloting
	if piloting:
		ship_camera.current = true
		player.camera.current = false
		interior.visible = false
		return

	if not _near_surface():
		_enter_cabin()
		return

	# Step out beside the ship, facing the way the ship faces. If the ship is
	# on or near a surface, stand the player on that surface rather than
	# dropping them from just above the hull.
	var up := GravityField.up_at(ship.abs_pos, bodies)
	var forward := -ship.basis.z
	var exit_position := ship.abs_pos.translated(up * (ship_radius + PlayerController.RADIUS + 1.0))

	var body := FlightRules.dominant_body(ship.abs_pos, bodies)
	if body != null:
		var dx := ship.abs_pos.x - body.abs_pos.x
		var dy := ship.abs_pos.y - body.abs_pos.y
		var dz := ship.abs_pos.z - body.abs_pos.z
		var distance := sqrt(dx * dx + dy * dy + dz * dz)
		if distance > 0.0:
			var inverse := 1.0 / distance
			var radial := Vector3(dx * inverse, dy * inverse, dz * inverse)
			var surface := body.surface_radius_towards(radial)
			var altitude := distance - surface - ship_radius
			if altitude < 200.0:
				var stand := surface + PlayerController.RADIUS + 0.2
				exit_position = SpacePos.new(
					body.abs_pos.x + radial.x * stand,
					body.abs_pos.y + radial.y * stand,
					body.abs_pos.z + radial.z * stand
				)
				up = radial

	interior.visible = true
	player.place(exit_position, Vector3.ZERO, up, forward)
	player.gravity = GravityField.acceleration_at(player.abs_pos, bodies)
	player.grounded = false
	player.sync_camera()
	player.camera.current = true
	ship_camera.current = false


func _sync_transforms() -> void:
	ship.position = frame.localize(ship.abs_pos)
	player.position = frame.localize(player.abs_pos)
	for index in range(body_nodes.size()):
		body_nodes[index].position = frame.localize(bodies[index].abs_pos)
	_update_impostors()


## Swaps each body between its real mesh and a scaled proxy, and keeps the
## proxy pointed at the body's true bearing.
func _update_impostors() -> void:
	var viewer := frame.localize(active_position())

	for index in range(bodies.size()):
		var body := bodies[index]
		var to_body := frame.localize(body.abs_pos) - viewer
		var distance := to_body.length()
		var use_impostor := DistanceLOD.should_use_impostor(
			distance, body.radius, impostor_threshold, ship_camera.far
		)

		impostors[index].visible = use_impostor
		body_nodes[index].visible = not use_impostor

		if use_impostor:
			var proxy := DistanceLOD.impostor_transform(
				to_body, body.radius, impostor_distance
			)
			impostors[index].transform = Transform3D(proxy.basis, proxy.origin + viewer)


func _process(_delta: float) -> void:
	if readout == null:
		return

	var position := active_position()
	var nearest := FlightRules.dominant_body(position, bodies)

	_update_atmosphere(position, nearest)

	var status := ""
	if piloting:
		status = "SPEED  %6.0f / %6.0f m/s" % [ship.speed(), ship.base_speed_limit()]
	else:
		status = "SPEED  %6.1f m/s (on foot)" % player.speed()

	if nearest != null:
		status += "\nNEAR   %s [%s]  %6.0f m" % [
			nearest.display_name, nearest.kind, nearest.altitude_above_surface(position)
		]
	else:
		status += "\nNEAR   deep space"

	if mode == Mode.INTERSTELLAR:
		var closest := galaxy.nearest(ship.abs_pos)
		status += "\nSTATE  INTERSTELLAR"
		if closest["star"] != null:
			status += "\nTARGET %s  %s" % [
				closest["star"].display_name,
				Navigation.format_distance(closest["distance"]),
			]
	elif not piloting and in_cabin:
		status += "\nSTATE  IN CABIN"
	elif not piloting:
		status += "\nSTATE  ON FOOT"
	elif grounded:
		status += "\nSTATE  LANDED"
	elif touching_body != null:
		status += "\nSTATE  SURFACE CONTACT"
	else:
		status += "\nSTATE  FLIGHT"

	if nearest != null and nearest.life != null and not nearest.is_star:
		status += "\nLIFE   %s" % nearest.life.stage_name()
	status += _navigation_lines(position)
	status += "\nORIGIN %s" % frame.origin.to_string()
	readout.text = status


## In warp space the system's bodies are meaningless; list the nearest galaxy
## stars instead so NAV actually helps navigate.
func _galaxy_navigation_lines(position: SpacePos) -> String:
	var entries: Array = []
	for star: Galaxy.Star in galaxy.stars:
		entries.append({"star": star, "distance": position.distance_to(star.position)})
	entries.sort_custom(func(a, b): return a["distance"] < b["distance"])

	var orientation := ship.basis if piloting else player.basis
	var forward := -orientation.z
	var right := orientation.x

	var text := "\nNAV"
	for index in range(mini(3, entries.size())):
		var entry: Dictionary = entries[index]
		var star: Galaxy.Star = entry["star"]
		var to_star := Vector3(
			star.position.x - position.x,
			star.position.y - position.y,
			star.position.z - position.z
		)
		var bearing := Navigation.horizontal_bearing(forward, right, to_star)
		text += "\n  %-12s %9s  %s" % [
			star.display_name,
			Navigation.format_distance(entry["distance"]),
			Navigation.describe(bearing),
		]
	return text


## A short list of the nearest bodies with distance and rough direction, so
## bodies that have been culled past the draw distance can still be found.
func _navigation_lines(position: SpacePos) -> String:
	if mode == Mode.INTERSTELLAR and galaxy != null:
		return _galaxy_navigation_lines(position)
	if bodies.is_empty():
		return "\nNAV    deep space"

	var entries: Array = []
	for body: MassiveBody in bodies:
		entries.append({"body": body, "distance": body.distance_from(position)})
	entries.sort_custom(func(a, b): return a["distance"] < b["distance"])

	var orientation := ship.basis if piloting else player.basis
	var forward := -orientation.z
	var right := orientation.x

	var text := "\nNAV"
	for index in range(mini(3, entries.size())):
		var entry: Dictionary = entries[index]
		var body: MassiveBody = entry["body"]
		var dx := body.abs_pos.x - position.x
		var dy := body.abs_pos.y - position.y
		var dz := body.abs_pos.z - position.z
		var bearing := Navigation.horizontal_bearing(forward, right, Vector3(dx, dy, dz))
		text += "\n  %-10s %9s  %s" % [
			body.display_name,
			Navigation.format_distance(entry["distance"]),
			Navigation.describe(bearing),
		]
	return text


## Tints the whole view by the atmosphere of the body the camera is inside.
##
## The tint colour comes from the gas mixture and the alpha from the column
## density at the current altitude, so flying down through an atmosphere
## blends its colour in gradually rather than switching a skybox.
func _update_atmosphere(position: SpacePos, nearest: MassiveBody) -> void:
	if haze == null:
		return
	var material := haze.material as ShaderMaterial
	if material == null:
		return
	if nearest == null or nearest.atmosphere == null or nearest.atmosphere.is_vacuum():
		material.set_shader_parameter("strength", 0.0)
		return

	var altitude := nearest.altitude_above_surface(position)
	var tint := nearest.atmosphere.tint_at(altitude)
	material.set_shader_parameter("haze_colour", Color(tint.r, tint.g, tint.b))
	material.set_shader_parameter("strength", tint.a)

	# Pitch drives the gradient: looking up thins the tint, looking down (or at
	# the horizon) keeps it at full strength.
	var orientation := ship.basis if piloting else player.basis
	var forward := -orientation.z
	var up := GravityField.up_at(position, bodies)
	material.set_shader_parameter("pitch", forward.dot(up))


## The body currently governing flight rules, or null in open space.
func nearest_body() -> MassiveBody:
	return FlightRules.dominant_body(active_position(), bodies)
