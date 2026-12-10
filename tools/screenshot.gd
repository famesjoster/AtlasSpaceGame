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


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_output_path = argument.trim_prefix("--out=")
		elif argument.begins_with("--frames="):
			_frames_target = maxi(int(argument.trim_prefix("--frames=")), 1)
	add_child(WORLD_SCENE.instantiate())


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
	get_tree().quit(0)
