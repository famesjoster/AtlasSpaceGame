extends Node3D
## Owner of the simulation: holds the [Frame], steps the ship, and remaps
## absolute positions into the current local frame once per physics tick.
##
## The world is described by a [StarSystem], which may contain zero bodies,
## one, or many. Nothing here may assume a single planet: body visuals are
## instantiated from the system's definitions, and their absolute positions
## live in [member bodies] so flight rules and surface contact can consult
## all of them.

const PLANET_SCENE := preload("res://src/planet/planet.tscn")

## Seed for the demo system. Changing it moves the companion bodies.
@export var system_seed := 2026

## Collision radius of the ship, metres.
@export var ship_radius := 12.0

@onready var ship: ShipFlight = $Ship
@onready var readout: Label = $HUD/Readout

var frame := Frame.new()

## The system being simulated.
var system: StarSystem

## Runtime handles for every body, parallel to [member body_nodes].
var bodies: Array[MassiveBody] = []

## Visual nodes for every body, parallel to [member bodies].
var body_nodes: Array[Node3D] = []

## Body the ship is currently touching, or null when flying free.
var touching_body: MassiveBody = null

## True when touching and slow: the ship has landed.
var grounded := false


func _ready() -> void:
	# A DirectionalLight3D shines along -Z of its basis, so a surface facing
	# +Z (which is what a camera at +Z sees) is lit when the light's basis.z
	# points at the camera. That is close to identity - the Y=148 that used to
	# live here was back-lighting the *inside* of the far hemisphere, and was
	# only correct while planet meshes were wound inside out.
	$Sun.rotation_degrees = Vector3(-20.0, 25.0, 0.0)

	system = StarSystem.demo_system(system_seed)
	_apply_sky()
	_build_bodies()

	ship.abs_pos = system.spawn_position.copy()
	ship.velocity = Vector3.ZERO

	frame.rebase_to(ship.abs_pos)
	_sync_transforms()


## Replaces the environment's flat background with a generated star panorama.
## Done in code because the texture depends on the system seed.
func _apply_sky() -> void:
	var sky := Sky.new()
	var material := PanoramaSkyMaterial.new()
	material.panorama = StarfieldTexture.generate(system.system_seed)
	sky.sky_material = material

	var environment: Environment = $WorldEnvironment.environment
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY


func _build_bodies() -> void:
	for definition: CelestialBodyDef in system.bodies:
		var node = PLANET_SCENE.instantiate()
		# Set properties before adding to the tree so the planet builds its
		# mesh from the right parameters the first time.
		node.planet_radius = definition.radius
		node.planet_seed = definition.body_seed
		node.abs_pos = definition.abs_pos
		add_child(node)

		# Share the very terrain instance the mesh was built from, so landing
		# uses exactly the surface that is drawn.
		var body := definition.to_massive_body()
		body.terrain = node.terrain

		body_nodes.append(node)
		bodies.append(body)


func _physics_process(delta: float) -> void:
	var ship_input := Controls.read_ship_input()

	# The speed ceiling follows the ship, so it must be recomputed before the
	# thrust step, not after.
	ship.local_speed_limit = FlightRules.speed_limit(ship.abs_pos, bodies)

	ship.step(delta, ship_input)

	touching_body = SurfaceContact.resolve(ship, bodies, ship_radius, delta)
	grounded = SurfaceContact.is_resting(ship, touching_body)

	if frame.should_rebase(ship.abs_pos):
		frame.rebase_to(ship.abs_pos)

	_sync_transforms()


func _sync_transforms() -> void:
	ship.position = frame.localize(ship.abs_pos)
	for index in range(body_nodes.size()):
		body_nodes[index].position = frame.localize(bodies[index].abs_pos)


func _process(_delta: float) -> void:
	if readout == null:
		return

	var nearest := nearest_body()
	var status := "SPEED  %6.0f / %6.0f m/s" % [ship.speed(), ship.base_speed_limit()]
	if nearest != null:
		status += "\nNEAR   %s  %6.0f m" % [
			nearest.display_name, nearest.altitude_of(ship.abs_pos)
		]
	else:
		status += "\nNEAR   deep space"

	if grounded:
		status += "\nSTATE  LANDED"
	elif touching_body != null:
		status += "\nSTATE  SURFACE CONTACT"
	else:
		status += "\nSTATE  FLIGHT"

	status += "\nORIGIN %s" % frame.origin.to_string()
	readout.text = status


## The body currently governing flight rules, or null in open space.
func nearest_body() -> MassiveBody:
	return FlightRules.dominant_body(ship.abs_pos, bodies)
