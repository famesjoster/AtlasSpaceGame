extends Node
## Renders a sphere whose near hemisphere is red and far hemisphere is blue.
## If the centre pixel comes back blue, front faces are being culled and we
## are looking at the inside of the far side.

func _ready() -> void:
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 3000)
	camera.far = 20000.0
	add_child(camera)

	var terrain := PlanetTerrain.new(7, 1000.0, 0.0, 1.6, 32, 16)
	var mesh := PlanetGen.build_mesh(terrain)
	var arrays := mesh.surface_get_arrays(0)

	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours := PackedColorArray()
	for vertex in vertices:
		colours.append(Color.RED if vertex.z > 0.0 else Color.BLUE)
	arrays[Mesh.ARRAY_COLOR] = colours

	var rebuilt := ArrayMesh.new()
	rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var instance := MeshInstance3D.new()
	instance.mesh = rebuilt
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_BACK
	instance.material_override = material
	add_child(instance)

	for i in range(8):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	image.save_png("/tmp/winding-probe.png")
	var centre := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
	print("centre pixel: ", centre)
	if centre.r > centre.b:
		print("RESULT: NEAR hemisphere visible (winding is correct for cull_back)")
	else:
		print("RESULT: FAR hemisphere visible (front faces are culled: mesh is inside out)")
	get_tree().quit()
