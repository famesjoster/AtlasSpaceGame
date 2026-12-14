extends Node
## Registers gameplay input actions and translates raw input into [ShipInput].
##
## Actions are declared in code rather than in project.godot's InputMap so
## that they stay reviewable text in a diff. Hand-edited InputMap entries are
## serialised as opaque InputEvent resource strings that are easy to corrupt
## and impossible to review.
##
## Mouse look has to survive compositors that refuse pointer constraints
## (notably WSLg/Wayland), so motion is accepted either when the pointer is
## captured or while the right button is held. The right-button path needs no
## capture at all, which makes it a usable fallback rather than a nicety.

## Action name -> physical key codes.
const KEY_BINDINGS := {
	"thrust_forward": [KEY_W],
	"thrust_back": [KEY_S],
	"thrust_up": [KEY_SPACE],
	"thrust_down": [KEY_C],
	"strafe_left": [KEY_A],
	"strafe_right": [KEY_D],
	"pitch_up": [KEY_UP],
	"pitch_down": [KEY_DOWN],
	"yaw_left": [KEY_LEFT],
	"yaw_right": [KEY_RIGHT],
	"roll_left": [KEY_Q],
	"roll_right": [KEY_E],
	"boost": [KEY_SHIFT],
	"toggle_mouse_capture": [KEY_ESCAPE],
	"toggle_pilot": [KEY_F],
}

## Radians of rotation per pixel of mouse movement.
const MOUSE_SENSITIVITY := 0.0022

## Arrow-key look is expressed in the same units as mouse movement so both go
## through one code path: this is how many "pixels" per second a held key is
## worth, which works out at roughly 2.5 rad/s at the sensitivity above.
const KEY_LOOK_PIXELS_PER_SECOND := 1100.0

## Whether pointer capture is *requested*. The platform may refuse it; motion
## is still accepted while the cursor is over the window.
var _mouse_captured := true

var _mouse_delta := Vector2.ZERO


func _ready() -> void:
	for action: String in KEY_BINDINGS:
		_register_action(action, KEY_BINDINGS[action])
	set_mouse_captured(_mouse_captured)


func _register_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key: int in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)


func set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	_mouse_delta = Vector2.ZERO
	Input.mouse_mode = (
		Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	)


func is_mouse_captured() -> bool:
	return _mouse_captured


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _mouse_captured:
			_force_capture()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		# Drop stale motion so the view does not lurch on refocus.
		_mouse_delta = Vector2.ZERO


## Re-applies pointer capture by forcing an actual mode transition.
##
## Assigning MOUSE_MODE_CAPTURED while the engine already believes it holds
## capture is a no-op: the display server early-returns without touching the
## OS-level grab. A pointer released by the window manager on focus loss would
## therefore never be re-grabbed, which is exactly the "mouse escapes the
## window" symptom.
func _force_capture() -> void:
	if not _mouse_captured:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	if _mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mouse_capture"):
		set_mouse_captured(not _mouse_captured)
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			# Clicking back into the window should re-take the pointer.
			if not _mouse_captured:
				set_mouse_captured(true)
		return

	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		# Right button is polled rather than tracked through press/release
		# events: a release delivered while the window is unfocused would
		# otherwise leave a stuck "holding" flag.
		if _mouse_captured or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_mouse_delta += motion.relative


## Reads the current device state into a [ShipInput] for this frame, consuming
## accumulated mouse movement.
func read_ship_input() -> ShipInput:
	var input := ShipInput.new()

	input.thrust_forward = (
		Input.get_action_strength("thrust_forward")
		- Input.get_action_strength("thrust_back")
	)
	input.thrust_vertical = (
		Input.get_action_strength("thrust_up")
		- Input.get_action_strength("thrust_down")
	)
	input.thrust_lateral = (
		Input.get_action_strength("strafe_right")
		- Input.get_action_strength("strafe_left")
	)

	input.pitch = (
		Input.get_action_strength("pitch_up")
		- Input.get_action_strength("pitch_down")
	)
	input.yaw = (
		Input.get_action_strength("yaw_right")
		- Input.get_action_strength("yaw_left")
	)
	input.roll = (
		Input.get_action_strength("roll_right")
		- Input.get_action_strength("roll_left")
	)

	var look := _consume_mouse_delta()
	input.look_yaw = -look.x * MOUSE_SENSITIVITY
	input.look_pitch = -look.y * MOUSE_SENSITIVITY

	input.boost = Input.get_action_strength("boost")
	return input


## Reads movement for the player on foot: local stick axes plus look.
##
## Look comes from the mouse and the arrow keys. Pointer capture is not
## reliable everywhere (WSLg, some Wayland compositors), so arrow keys are a
## first-class way to turn and not a fallback: they are scaled to the same
## radians-per-second the mouse produces.
func read_player_input(delta: float) -> Dictionary:
	var move := Vector2(
		Input.get_action_strength("strafe_right") - Input.get_action_strength("strafe_left"),
		Input.get_action_strength("thrust_forward") - Input.get_action_strength("thrust_back")
	)

	var key_look := Vector2(
		Input.get_action_strength("yaw_right") - Input.get_action_strength("yaw_left"),
		Input.get_action_strength("pitch_down") - Input.get_action_strength("pitch_up")
	)
	var look := _consume_mouse_delta() + key_look * KEY_LOOK_PIXELS_PER_SECOND * delta

	return {
		"move": move,
		"look": look,
		"sprint": Input.is_action_pressed("boost"),
	}


func _consume_mouse_delta() -> Vector2:
	var delta := _mouse_delta
	_mouse_delta = Vector2.ZERO
	return delta
