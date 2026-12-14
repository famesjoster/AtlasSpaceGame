extends Node
## Prints patch counts and rebuild timings for a planet at several altitudes.

func _ready() -> void:
	var radius := 40000.0
	for height: float in [100.0, 1000.0, 8000.0, 30000.0, 200000.0, 1.0e6]:
		var camera := SpacePos.new(0.0, 0.0, radius + height)
		var t0 := Time.get_ticks_msec()
		var patches := PlanetLOD.select_patches(camera, SpacePos.new(), radius)
		var t1 := Time.get_ticks_msec()
		var terrain := PlanetTerrain.new(1, radius, 0.02, 12.0)
		terrain.set_patches(patches)
		var t2 := Time.get_ticks_msec()
		var mesh := PlanetGen.build_mesh(terrain)
		var t3 := Time.get_ticks_msec()
		print(
			"altitude=%8.0f  patches=%4d  select=%3d ms  build=%4d ms  vertices=%6d"
			% [height, patches.size(), t1 - t0, t3 - t2, mesh.surface_get_array_len(0)]
		)
	get_tree().quit(0)
