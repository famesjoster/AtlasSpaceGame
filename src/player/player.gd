class_name PlayerController
extends Node3D
## The pilot on foot.
##
## Like the ship, this is kinematic and lives outside Godot's physics server:
## position is kept in [SpacePos] and ground contact is resolved by
## [SurfaceContact]. That keeps walking on a planet consistent with landing on
## one, and avoids float32 physics breaking down far from the origin.
##
## "Up" is not world +Y: it follows gravity, so the player can walk around the
## whole surface of a body without the controls changing meaning.

## Collision radius, metres.
const RADIUS := 1.0

## Camera height above the player's feet, metres.
const EYE_HEIGHT := 1.7

const WALK_SPEED := 14.0
const RUN_SPEED := 30.0
const ACCELERATION := 70.0
const GROUND_FRICTION := 10.0
const AIR_CONTROL := 0.2
const LOOK_SENSITIVITY := 0.0022
const PITCH_LIMIT := deg_to_rad(85.0)

var abs_pos: SpacePos = SpacePos.new()
var velocity: Vector3 = Vector3.ZERO

## Up direction at the player's position, following gravity.
var up: Vector3 = Vector3.UP

## Gravitational acceleration at the player, set by the world each tick.
var gravity: Vector3 = Vector3.ZERO

var grounded := false

var _pitch := 0.0

@onready var camera: Camera3D = $Camera3D


## Places the player at an absolute position, facing along the ship's heading.
func place(new_pos: SpacePos, initial_velocity: Vector3, up_hint: Vector3, forward_hint: Vector3) -> void:
	abs_pos = new_pos.copy()
	velocity = initial_velocity
	_pitch = 0.0
	_align(up_hint, forward_hint)


## Rebuilds orientation from an up vector and a preferred forward direction.
func _align(up_hint: Vector3, forward_hint: Vector3) -> void:
	up = up_hint.normalized()
	var forward := forward_hint - up * forward_hint.dot(up)
	if forward.length_squared() < 1e-6:
		forward = up.cross(Vector3.RIGHT)
		if forward.length_squared() < 1e-6:
			forward = up.cross(Vector3.FORWARD)
	forward = forward.normalized()
	var right := up.cross(forward).normalized()
	basis = Basis(right, up, -forward)


## Advances the player by [param delta].
##
## [param move] is (strafe, forward) in the range -1..1, [param look] is mouse
## movement in pixels for this frame.
func step(delta: float, move: Vector2, look: Vector2, sprint: bool) -> void:
	if delta <= 0.0:
		return

	if not look.is_zero_approx():
		basis = (basis * Basis(Vector3.UP, -look.x * LOOK_SENSITIVITY)).orthonormalized()
		_pitch = clampf(_pitch - look.y * LOOK_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)

	_apply_gravity_turn()

	var wish := basis * Vector3(move.x, 0.0, -move.y)
	wish -= up * wish.dot(up)
	if wish.length_squared() > 0.0:
		wish = wish.normalized()

	var top_speed := RUN_SPEED if sprint else WALK_SPEED
	var horizontal := velocity - up * velocity.dot(up)
	if wish.length_squared() > 0.0:
		var control := 1.0 if grounded else AIR_CONTROL
		horizontal += wish * ACCELERATION * control * delta
		horizontal = horizontal.limit_length(top_speed)
	elif grounded:
		horizontal = horizontal.lerp(Vector3.ZERO, clampf(GROUND_FRICTION * delta, 0.0, 1.0))

	velocity = horizontal + up * velocity.dot(up)
	velocity += gravity * delta
	abs_pos.translate(velocity * delta)


## Keeps the body upright as gravity bends around a planet.
func _apply_gravity_turn() -> void:
	if gravity.length_squared() < 1e-9:
		return
	var target_up := -gravity.normalized()
	if target_up.dot(up) > 0.99999:
		return
	var rotation := Quaternion(up, target_up)
	var forward := -basis.z
	basis = (Basis(rotation) * basis).orthonormalized()
	up = target_up
	# Widely spaced ticks around a small body can rotate the frame a long way;
	# re-level the basis so it stays orthonormal.
	var leveled := forward - up * forward.dot(up)
	if leveled.length_squared() > 1e-6:
		leveled = leveled.normalized()
		basis = Basis(up.cross(leveled).normalized(), up, -leveled)


func aim_at(pitch: float) -> void:
	_pitch = clampf(pitch, -PITCH_LIMIT, PITCH_LIMIT)


func camera_pitch() -> float:
	return _pitch


func forward() -> Vector3:
	return -basis.z


func speed() -> float:
	return velocity.length()


## Positions the camera for this frame. Called by the world after the camera
## has been made current.
func sync_camera() -> void:
	if camera == null:
		return
	camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	camera.rotation = Vector3(_pitch, 0.0, 0.0)
