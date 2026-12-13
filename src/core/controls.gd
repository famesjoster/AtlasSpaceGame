extends Node
## Registers gameplay input actions and translates raw input into [ShipInput].
##
## Actions are declared in code rather than in project.godot's InputMap so
## that they stay reviewable text in a diff. Hand-edited InputMap entries are
## serialised as opaque InputEvent resource strings that are easy to corrupt
## and impossible to review.
##
## Mouse look has two paths because pointer capture is not reliable
## everywhere (notably WSLg, where the compositor may refuse pointer
## constraints): captured mode when it works, and hold-right-button-to-look
## when it does not.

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
}

## Radians of rotation per pixel of mouse movement.
const MOUSE_SENSITIVITY := 0.0022

var _mouse_captured := true
var _drag_look := false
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
	if captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_mouse_captured() -> bool:
	return _mouse_captured


func _notification(what: int) -> void:
	# The window system drops pointer capture when the window loses focus, and
	# does not restore it on focus-in. Re-apply it so the mouse does not
	# "escape" every time you alt-tab.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mouse_capture"):
		set_mouse_captured(not _mouse_captured)
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_drag_look = button.pressed
		elif button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			if not _mouse_captured:
				set_mouse_captured(true)
		return

	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _mouse_captured or _drag_look:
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

	input.look_yaw = -_mouse_delta.x * MOUSE_SENSITIVITY
	input.look_pitch = -_mouse_delta.y * MOUSE_SENSITIVITY
	_mouse_delta = Vector2.ZERO

	input.boost = Input.get_action_strength("boost")
	return input
