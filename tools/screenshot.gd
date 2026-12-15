extends Node
## Renders the game world offscreen and writes a PNG.
##
## Exists so rendering can be verified without a human at a monitor: a shader
## that fails to compile, a black frame, or geometry in the wrong place all
## show up as a wrong image. Run it via tools/screenshot.sh.
##
##   godot --path . res://tools/screenshot.tscn -- --out=/tmp/frame.png --frames=45

const WORLD_SCENE := preload("res://src/world/space_world.tscn")
const DEFAULT_FRAMES := 30

var _frames_waited := 0
var _frames_target := DEFAULT_FRAMES
var _output_path := "user://screenshot.png"
var _land := false
var _on_foot := false
var _far := false
var _look_star := false
var _target_body := ""
var _interstellar := false
var _cabin := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_output_path = argument.trim_prefix("--out=")
		elif argument.begins_with("--frames="):
			_frames_target = maxi(int(argument.trim_prefix("--frames=")), 1)
		elif argument == "--land":
			_land = true
		elif argument == "--on-foot":
			_land = true
			_on_foot = true
		elif argument == "--far":
			_far = true
		elif argument == "--star":
			_look_star = true
		elif argument.begins_with("--body="):
			_target_body = argument.trim_prefix("--body=")
		elif argument == "--interstellar":
			_interstellar = true
		elif argument == "--cabin":
			_cabin = true

	var world := WORLD_SCENE.instantiate()
	add_child(world)
	if _land:
		_place_on_surface(world)
	if _on_foot:
		world.toggle_pilot()
	if _far:
		_place_far(world)
	if _look_star:
		_look_at_star(world)
	if _target_body != "":
		_look_at_body(world, _target_body)
	if _interstellar:
		_go_interstellar(world)
	if _cabin:
		world.toggle_pilot()


## Turns the ship to face the system's star, to check how a star reads from
## orbit and that its impostor is visible at distance.
func _look_at_star(world: Node) -> void:
	var star: SpacePos = world.system.star_position()
	if star == null:
		return
	var ship: ShipFlight = world.ship
	var direction := Vector3(
		star.x - ship.abs_pos.x, star.y - ship.abs_pos.y, star.z - ship.abs_pos.z
	)
	if direction.length_squared() < 1e-6:
		return
	ship.basis = Basis.looking_at(direction.normalized(), Vector3.UP)


## Pushes the ship beyond the system's escape distance so the world switches
## into interstellar mode on the next physics tick.
func _go_interstellar(world: Node) -> void:
	var ship: ShipFlight = world.ship
	ship.abs_pos = SpacePos.new(0.0, 0.0, 5.0e8)
	ship.velocity = Vector3.ZERO


## Places the ship a few radii from a named body, looking at it.
func _look_at_body(world: Node, body_name: String) -> void:
	for body: MassiveBody in world.bodies:
		if body.display_name != body_name:
			continue
		var ship: ShipFlight = world.ship
		var distance := body.radius * 4.0
		ship.abs_pos = SpacePos.new(
			body.abs_pos.x, body.abs_pos.y, body.abs_pos.z + distance
		)
		ship.velocity = Vector3.ZERO
		ship.basis = Basis.looking_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
		return


## Parks the ship well beyond the camera's far plane, to check that a body is
## still visible as a scaled impostor rather than culled away.
func _place_far(world: Node) -> void:
	var primary := _landable(world)
	if primary == null:
		return
	var ship: ShipFlight = world.ship
	ship.abs_pos = SpacePos.new(
		primary.abs_pos.x,
		primary.abs_pos.y,
		primary.abs_pos.z + primary.radius * 6.0
	)
	ship.velocity = Vector3.ZERO
	ship.basis = Basis.IDENTITY


## Puts the ship on the primary's surface, oriented so the camera looks along
## the horizon rather than into the ground. Used to check landing visually when
## nobody is at the controls.
##
## Lands on the sunlit hemisphere: the sun is fixed in world space, so landing
## at a fixed point such as the +Z pole can put the camera on the night side
## where the ground is nearly black.
## First landable body: the star is a body but not somewhere to stand.
func _landable(world: Node) -> MassiveBody:
	for body: MassiveBody in world.bodies:
		if not body.is_star:
			return body
	return null


func _place_on_surface(world: Node) -> void:
	var primary := _landable(world)
	if primary == null:
		return
	var ship: ShipFlight = world.ship

	# Stand on the sunlit side: the direction from the body's centre towards
	# the star, which is also the local up there. Using the sun light's basis
	# is only correct once the world has run a tick and pointed it.
	var star: SpacePos = world.system.star_position()
	var up := Vector3(0.0, 0.0, 1.0)
	if star != null:
		up = Vector3(
			star.x - primary.abs_pos.x,
			star.y - primary.abs_pos.y,
			star.z - primary.abs_pos.z
		).normalized()

	var surface := primary.surface_radius_towards(up)
	ship.abs_pos = SpacePos.new(
		primary.abs_pos.x + up.x * (surface + world.ship_radius),
		primary.abs_pos.y + up.y * (surface + world.ship_radius),
		primary.abs_pos.z + up.z * (surface + world.ship_radius)
	)
	ship.velocity = Vector3.ZERO

	# Camera forward runs tangent to the surface, so the horizon is in view.
	var forward := up.cross(Vector3.UP)
	if forward.length() < 0.01:
		forward = up.cross(Vector3.RIGHT)
	forward = forward.normalized()
	var z_axis := -forward
	var x_axis := up.cross(z_axis).normalized()
	ship.basis = Basis(x_axis, up, z_axis)


func _process(_delta: float) -> void:
	_frames_waited += 1
	if _frames_waited < _frames_target:
		return
	set_process(false)

	# Wait for the frame actually being drawn to reach the framebuffer.
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		printerr("screenshot: viewport produced no image")
		get_tree().quit(1)
		return

	var error := image.save_png(_output_path)
	if error != OK:
		printerr("screenshot: failed to write %s (error %d)" % [_output_path, error])
		get_tree().quit(1)
		return

	print(
		"screenshot: wrote %s (%dx%d)"
		% [_output_path, image.get_width(), image.get_height()]
	)

	# A black or uniform frame usually means the scene failed to draw, or a
	# shader failed to compile. Saving the PNG first keeps it available for
	# inspection while still failing the run.
	# Variance of luminance, not a brightness threshold: an atmospheric haze
	# lifts every pixel above "dark", so a lit/not-lit count reports a flat
	# colour even when the scene is clearly drawn.
	var total_samples := 0
	var sum := 0.0
	var sum_squares := 0.0
	for y in range(0, image.get_height(), 16):
		for x in range(0, image.get_width(), 16):
			var luminance := image.get_pixel(x, y).get_luminance()
			sum += luminance
			sum_squares += luminance * luminance
			total_samples += 1

	var mean := sum / float(maxi(total_samples, 1))
	var variance := sum_squares / float(maxi(total_samples, 1)) - mean * mean

	if mean < 0.001:
		printerr("screenshot: frame is essentially black (mean %.4f)" % mean)
		get_tree().quit(1)
		return
	if variance < 1.0e-5:
		printerr("screenshot: frame is a flat colour (variance %.6f)" % variance)
		get_tree().quit(1)
		return

	print(
		"screenshot: frame has content (mean luminance %.3f, variance %.4f)"
		% [mean, variance]
	)
	get_tree().quit(0)
