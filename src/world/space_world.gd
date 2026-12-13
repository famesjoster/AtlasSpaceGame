extends Node3D
## Owner of the simulation: holds the [Frame], steps the ship, and remaps
## absolute positions into the current local frame once per physics tick.
##
## This is the "captain's chair" of the runtime: every object that lives at
## planetary distances carries an absolute [SpacePos] and is given a node
## transform here, each tick, relative to a floating origin.

## Starting altitude above the mean planetary radius, in metres.
@export var start_altitude := 6000.0

## How far out the planet constrains ship speed, in metres.
@export var planet_influence_radius := 40000.0

@onready var ship: ShipFlight = $Ship
@onready var planet = $Planet
@onready var starfield: MeshInstance3D = $Starfield
@onready var readout: Label = $HUD/Readout

var frame := Frame.new()

## Bodies that govern local flight rules.
var bodies: Array[MassiveBody] = []


func _ready() -> void:
	# Light from just off the camera axis, so the planet reads as a lit
	# world rather than a thin crescent against black.
	$Sun.rotation_degrees = Vector3(-32.0, 118.0, 0.0)

	var planet_radius: float = planet.planet_radius
	planet.abs_pos = SpacePos.new()
	bodies = [MassiveBody.new(planet.abs_pos, planet_radius, planet_influence_radius)]

	ship.abs_pos = SpacePos.new(0.0, 0.0, planet_radius + start_altitude)
	ship.velocity = Vector3.ZERO

	frame.rebase_to(ship.abs_pos)
	_sync_transforms()


func _physics_process(delta: float) -> void:
	var ship_input := Controls.read_ship_input()

	# The speed ceiling follows the ship, so it must be recomputed before the
	# thrust step, not after.
	ship.local_speed_limit = FlightRules.speed_limit(ship.abs_pos, bodies)

	ship.step(delta, ship_input)

	if frame.should_rebase(ship.abs_pos):
		frame.rebase_to(ship.abs_pos)

	_sync_transforms()


func _sync_transforms() -> void:
	ship.position = frame.localize(ship.abs_pos)
	planet.position = frame.localize(planet.abs_pos)
	# The starfield always surrounds the camera; stars do not parallax.
	starfield.position = ship.position


func _process(_delta: float) -> void:
	if readout == null:
		return
	var altitude: float = ship.abs_pos.distance_to(planet.abs_pos) - planet.planet_radius
	readout.text = "SPEED  %6.0f / %6.0f m/s\nALT    %6.0f m\nORIGIN %s" % [
		ship.speed(),
		ship.base_speed_limit(),
		altitude,
		frame.origin.to_string(),
	]


## Absolute distance from the planet centre to the ship, in metres.
func ship_distance_from_planet() -> float:
	return ship.abs_pos.distance_to(planet.abs_pos)
