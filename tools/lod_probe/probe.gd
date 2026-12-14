extends Node
## Measures quadtree LOD cost: how many patches a given altitude needs, and how
## long one patch mesh takes to build. Since patches are separate meshes, the
## cost of crossing a detail boundary is roughly "changed patches x per-patch
## time", not a full-planet rebuild.

func _ready() -> void:
	var radius := 40000.0
	var terrain := PlanetTerrain.new(1, radius, 0.02, 12.0)

	for height: float in [100.0, 1000.0, 8000.0, 30000.0, 200000.0, 1.0e6]:
		var camera := SpacePos.new(0.0, 0.0, radius + height)
		var t0 := Time.get_ticks_msec()
		var patches := PlanetLOD.select_patches(camera, SpacePos.new(), radius)
		var t1 := Time.get_ticks_msec()
		terrain.set_patches(patches)
		print(
			"altitude=%8.0f  patches=%4d  select=%3d ms  maxLevel=%2d"
			% [height, patches.size(), t1 - t0, PlanetLOD.max_level_for(radius)]
		)

	# Per-patch build cost at the finest level.
	terrain.set_patches(PlanetLOD.select_patches(
		SpacePos.new(0.0, 0.0, radius + 100.0), SpacePos.new(), radius
	))
	var deepest: PlanetPatch = null
	for patch: PlanetPatch in terrain.patches:
		if deepest == null or patch.level > deepest.level:
			deepest = patch
	if deepest != null:
		var start := Time.get_ticks_usec()
		var mesh := PlanetGen.build_patch_mesh(terrain, deepest)
		var elapsed := Time.get_ticks_usec() - start
		print(
			"one level-%d patch: %.2f ms, %d vertices"
			% [deepest.level, elapsed / 1000.0, mesh.surface_get_array_len(0)]
		)

	get_tree().quit(0)
