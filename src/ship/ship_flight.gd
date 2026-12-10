class_name ShipFlight
extends Node3D
## Kinematic 6DOF flight model for the player ship.
##
## Deliberately not a [RigidBody3D]: the ship integrates its own motion so
## that behaviour is deterministic, testable without a physics engine, and
## unaffected by the float32 world offsets that a moving [Frame] produces.
## Collision handling (landing, ship interior) is layered on later.
##
## The node's [member Node3D.position] is written by the world controller
## from [member abs_pos] and [Frame]; this script owns only absolute state.

## Thrust acceleration in m/s^2 at full input, no boost.
@export var acceleration := 24.0

## Speed cap in m/s at full input, no boost.
@export var max_speed := 500.0

## Multiplier applied to acceleration and speed cap while boosting.
@export var boost_multiplier := 12.0

## Peak rotation rate in rad/s at full input.
@export var rotation_rate := 1.1

## Fraction of velocity shed per second when not thrusting. Space is a
## vacuum, so this is a gameplay convenience, not physics.
@export var linear_damping := 0.15

## Absolute position of the ship in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## Velocity in m/s, in world axes.
var velocity: Vector3 = Vector3.ZERO


func _init() -> void:
	abs_pos = SpacePos.new()


## Advances the flight model by [param delta] seconds under [param input].
## Pure with respect to scene state: it only mutates this ship's own
## [member basis], [member velocity] and [member abs_pos].
func step(delta: float, input: ShipInput) -> void:
	if delta <= 0.0:
		return
	_apply_rotation(delta, input)
	_apply_thrust(delta, input)
	abs_pos.translate(velocity * delta)


func _apply_rotation(delta: float, input: ShipInput) -> void:
	# Mouse look is an absolute per-frame rotation, key axes are rates.
	var rate := Vector3(input.pitch, input.yaw, input.roll) * rotation_rate
	var local_delta := rate * delta + Vector3(input.look_pitch, input.look_yaw, 0.0)
	if local_delta.is_zero_approx():
		return
	basis = (basis * Basis.from_euler(local_delta)).orthonormalized()


func _apply_thrust(delta: float, input: ShipInput) -> void:
	var boost_factor := 1.0 + input.boost * maxf(boost_multiplier - 1.0, 0.0)

	var thrust := (
		-basis.z * input.thrust_forward
		+ basis.x * input.thrust_lateral
		+ basis.y * input.thrust_vertical
	)
	var thrust_length := thrust.length()
	if thrust_length > 0.0:
		velocity += thrust / thrust_length * acceleration * boost_factor * delta
	elif linear_damping > 0.0:
		velocity = velocity.lerp(Vector3.ZERO, clampf(linear_damping * delta, 0.0, 1.0))

	var speed_limit := max_speed * boost_factor
	if velocity.length() > speed_limit:
		velocity = velocity.limit_length(speed_limit)


## Current speed in m/s.
func speed() -> float:
	return velocity.length()
