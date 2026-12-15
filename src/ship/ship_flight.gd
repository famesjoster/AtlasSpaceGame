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

## Multiplier applied to acceleration while boosting.
##
## Boost deliberately does NOT raise the speed ceiling: position is the single
## authority on top speed, so boosting gets you to that ceiling faster instead
## of punching through it. Without this rule the position-based limit could be
## bypassed by holding Shift, which made the HUD's reported limit a lie.
@export var boost_multiplier := 12.0

## Peak rotation rate in rad/s at full input.
@export var rotation_rate := 1.1

## Fraction of velocity shed per second when not thrusting. Space is a
## vacuum, so this is a gameplay convenience, not physics.
@export var linear_damping := 0.15

## Fractional rate (per second) at which excess speed above the ceiling is
## shed. Exponential rather than a fixed m/s^2: with a ceiling that varies from
## 40 m/s at a surface to 50 km/s in open space, a constant deceleration would
## either stop the ship instantly at the top of the range or take minutes to
## slow it at the bottom.
@export var overspeed_decay_rate := 4.0

## Gravitational acceleration at the ship, m/s^2, set by the world each tick.
var gravity: Vector3 = Vector3.ZERO

## When true the engines hold the ship against gravity, so it flies as if
## weightless. Elite-style flight assist: the player never has to trim it out.
@export var gravity_assist := true

## Absolute position of the ship in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## Velocity in m/s, in world axes.
var velocity: Vector3 = Vector3.ZERO

## Speed ceiling imposed by nearby bodies, in m/s, set by the world each tick
## from [FlightRules]. Zero means "no local constraint", falling back to
## [member max_speed].
var local_speed_limit := 0.0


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

	# Gravity is applied unless the assist holds the ship against it. The
	# assist is on by default and always available, so the ship stays put while
	# the pilot leaves the seat.
	if not gravity_assist:
		velocity += gravity * delta
	abs_pos.translate(velocity * delta)


func _apply_rotation(delta: float, input: ShipInput) -> void:
	# Godot rotates counter-clockwise about each local axis, so a positive
	# rotation about +Y yaws left and about +Z rolls left. Input axes are
	# expressed as "positive means right", so yaw and roll are negated here.
	# Mouse look is already in that convention and is applied unnegated.
	var rate := Vector3(input.pitch, -input.yaw, -input.roll) * rotation_rate
	var local_delta := rate * delta + Vector3(input.look_pitch, input.look_yaw, 0.0)
	if local_delta.is_zero_approx():
		return
	basis = (basis * Basis.from_euler(local_delta)).orthonormalized()


func _apply_thrust(delta: float, input: ShipInput) -> void:
	var boost_factor := 1.0 + input.boost * maxf(boost_multiplier - 1.0, 0.0)

	# Acceleration scales with how fast the ship is currently allowed to go.
	# A single fixed value cannot serve both 40 m/s at a surface and 50 km/s in
	# open space: it would either take minutes to reach cruise or be violent
	# near the ground.
	var ceiling := base_speed_limit()
	var accel_scale := clampf(ceiling / 500.0, 1.0, 1.0e15)

	var thrust := (
		-basis.z * input.thrust_forward
		+ basis.x * input.thrust_lateral
		+ basis.y * input.thrust_vertical
	)
	var thrust_length := thrust.length()
	if thrust_length > 0.0:
		velocity += thrust / thrust_length * acceleration * accel_scale * boost_factor * delta
	elif linear_damping > 0.0:
		velocity = velocity.lerp(Vector3.ZERO, clampf(linear_damping * delta, 0.0, 1.0))

	var speed_limit := base_speed_limit()
	var speed := velocity.length()
	if speed > speed_limit:
		# Shed excess speed at a fractional rate rather than clamping, so the
		# ship decelerates from cruise to approach speed over a few seconds
		# instead of teleporting.
		var factor := exp(-overspeed_decay_rate * delta)
		velocity = velocity * (maxf(speed * factor, speed_limit) / speed)


## Current speed in m/s.
func speed() -> float:
	return velocity.length()


## The un-boosted speed ceiling in force right now, m/s.
func base_speed_limit() -> float:
	return local_speed_limit if local_speed_limit > 0.0 else max_speed
