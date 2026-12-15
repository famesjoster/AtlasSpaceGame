extends Node3D
## A procedurally generated cube-sphere planet with quadtree level of detail.
##
## Each selected patch is its own [MeshInstance3D] child. That matters for two
## reasons:
##
## - Rebuilding only creates and frees the patches that actually changed, so
##   crossing a detail boundary no longer regenerates the whole planet.
## - Each patch carries its own bounding box, so the renderer frustum-culls
##   the far side of the planet for free.
##
## The node's position is owned by the world controller, which localises
## [member abs_pos] through the current [Frame] every physics tick. Patch
## meshes are in planet-local coordinates, so children need no transform of
## their own.
##
## [member terrain] is shared with the world's [MassiveBody], so collision
## always matches the patches on screen.

@export var planet_radius := 40000.0
@export var planet_seed := 1234

## Derived from the seed unless set explicitly. Controls palette, relief and
## whether the world has oceans.
var profile: PlanetProfile
@export var displacement := 0.02
@export var noise_frequency := 12.0

## Stars are smooth, emissive spheres rather than rocky terrain.
@export var is_star := false

## How far the camera must move before the patch selection is recomputed.
@export var lod_update_distance := 200.0

## Absolute position of the planet centre in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## The planet's shape and patch selection.
var terrain: PlanetTerrain

var _lod_anchor: SpacePos = null
var _material: Material
var _patch_nodes: Dictionary = {}


func _ready() -> void:
	if is_star:
		# A star should read as a glowing sphere, not a lumpy rock.
		displacement = 0.0
	if profile == null:
		profile = PlanetProfile.from_seed(planet_seed)
	displacement = profile.displacement
	noise_frequency = profile.frequency
	_apply_material()
	terrain = PlanetTerrain.new(
		planet_seed, planet_radius, displacement, noise_frequency, profile
	)
	_build_atmosphere_shell()
	_build_cloud_shell()
	_build_rings()
	_vegetation_root = Node3D.new()
	_vegetation_root.name = "Vegetation"
	add_child(_vegetation_root)


## Additive shell that reads as a glowing atmosphere around the limb.
func _build_atmosphere_shell() -> void:
	if is_star or profile.atmosphere == null or profile.atmosphere.is_vacuum():
		return

	var thickness := clampf(
		profile.atmosphere.scale_height * 3.0 / planet_radius, 0.01, 0.15
	)

	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 48
	mesh.rings = 24

	var material := ShaderMaterial.new()
	material.shader = preload("res://src/env/atmosphere_shell.gdshader")
	material.set_shader_parameter("atmosphere_colour", profile.atmosphere.scatter_colour)
	material.set_shader_parameter(
		"density", clampf(profile.atmosphere.density, 0.0, 1.0) * 0.9
	)
	material.set_shader_parameter("sharpness", 3.0)

	var shell := MeshInstance3D.new()
	shell.name = "AtmosphereShell"
	shell.mesh = mesh
	shell.material_override = material
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.scale = Vector3.ONE * planet_radius * (1.0 + thickness)
	add_child(shell)


## A thin transparent shell of procedural cloud above the surface, visible
## from outside and from within the atmosphere.
func _build_cloud_shell() -> void:
	if is_star or profile == null or profile.atmosphere == null:
		return
	if profile.atmosphere.cloud_cover <= 0.02:
		return

	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 48
	mesh.rings = 24

	var material := ShaderMaterial.new()
	material.shader = preload("res://src/env/cloud_shell.gdshader")
	material.set_shader_parameter("coverage", profile.atmosphere.cloud_cover)
	material.set_shader_parameter("cloud_colour", Color(0.90, 0.92, 0.95))
	material.set_shader_parameter("opacity", 0.85)

	var shell := MeshInstance3D.new()
	shell.name = "CloudShell"
	shell.mesh = mesh
	shell.material_override = material
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Above the highest possible peak, or a high landing site ends up above
	# the cloud shell and sees it as a white veil.
	shell.scale = Vector3.ONE * planet_radius * (1.0 + profile.displacement + 0.02)
	add_child(shell)


# --- vegetation -------------------------------------------------------
var _vegetation_root: Node3D
var _vegetation_center := Vector3.ZERO
var _vegetation_built := false

## Size of a vegetation cell, metres. Trees belong to cells, not to the camera.
const VEGETATION_CELL := 40.0
## How many cells around the camera's surface point are considered.
const VEGETATION_RANGE := 5
## Rebuild when the camera has moved this far (a little over one cell).
const VEGETATION_REFRESH := 30.0


## Rebuilds the tree field around [param camera_local].
##
## Trees are placed per world-space cell, hashed from the cell's coordinates
## and the planet seed. Two cameras near the same cell therefore see the same
## tree in the same place; moving only changes which cells are included.
func update_vegetation(camera_local: Vector3) -> void:
	if _vegetation_root == null or profile == null or not profile.life.has_vegetation():
		return
	if _vegetation_built and camera_local.distance_to(_vegetation_center) < VEGETATION_REFRESH:
		return
	_vegetation_built = true
	_vegetation_center = camera_local
	_rebuild_vegetation(camera_local)


func _rebuild_vegetation(camera_local: Vector3) -> void:
	for child in _vegetation_root.get_children():
		child.queue_free()
	if terrain == null or camera_local.length_squared() < 1e-9:
		return

	var camera_dir := camera_local.normalized()
	var surface_dir := camera_dir
	var base_point := surface_dir * terrain.surface_radius_at(surface_dir)
	var base_cell := Vector3i(
		floori(base_point.x / VEGETATION_CELL),
		floori(base_point.y / VEGETATION_CELL),
		floori(base_point.z / VEGETATION_CELL)
	)

	var transforms: Array = []
	for dx in range(-VEGETATION_RANGE, VEGETATION_RANGE + 1):
		for dy in range(-VEGETATION_RANGE, VEGETATION_RANGE + 1):
			for dz in range(-VEGETATION_RANGE, VEGETATION_RANGE + 1):
				var cell := base_cell + Vector3i(dx, dy, dz)
				# Only cells straddling the surface shell can hold a tree.
				var centre := Vector3(
					float(cell.x) + 0.5, float(cell.y) + 0.5, float(cell.z) + 0.5
				) * VEGETATION_CELL
				var radial := centre.length()
				if absf(radial - planet_radius) > VEGETATION_CELL * 1.2:
					continue

				# Stable per-cell randomness: the same cell always gives the
				# same tree.
				var hash_value := _cell_hash(cell.x, cell.y, cell.z, planet_seed)
				if hash_value < 0.25:
					continue
				var dir := centre.normalized()
				var height := terrain.elevation_at(dir)
				if profile.sea_level >= 0.0 and height <= profile.sea_level * planet_radius * profile.displacement:
					continue

				var surface := terrain.surface_radius_at(dir)
				var point := dir * surface
				var yaw := fposmod(hash_value * 97.0, 1.0) * TAU
				var scale := 0.6 + fposmod(hash_value * 37.0, 1.0) * 0.9
				transforms.append(Transform3D(
					_radial_basis(dir, yaw).scaled(Vector3.ONE * scale), point
				))

	if transforms.is_empty():
		return

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _make_tree_mesh()
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.0

	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vegetation_root.add_child(node)


## Deterministic hash of a cell and the planet seed, in 0..1.
func _cell_hash(x: int, y: int, z: int, seed_value: int) -> float:
	var h := (int(x) * 73856093) ^ (int(y) * 19349663) ^ (int(z) * 83492791) ^ (seed_value * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(absi(h) % 1000000) / 1000000.0


## Basis whose +Y is the local radial direction, yawed around it.
func _radial_basis(up: Vector3, yaw: float) -> Basis:
	var reference := Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT
	var right := up.cross(reference).normalized()
	var forward := right.cross(up).normalized()
	var basis := Basis(right, up, -forward)
	return basis * Basis(Vector3.UP, yaw)


## A low-poly tree: a short trunk with a cone canopy, flat-shaded, one material.
func _make_tree_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var trunk_top := 2.6
	var canopy_base := 2.4
	var canopy_top := 5.6
	var trunk_radius := 0.28
	var canopy_radius := 1.7

	for i in range(sides):
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var p0 := Vector3(cos(a0), 0.0, sin(a0))
		var p1 := Vector3(cos(a1), 0.0, sin(a1))

		_add_quad(surface, p0 * trunk_radius, p1 * trunk_radius,
			p1 * trunk_radius + Vector3.UP * trunk_top, p0 * trunk_radius + Vector3.UP * trunk_top,
			Color(0.30, 0.22, 0.15), p0)
		_add_triangle(surface, p0 * canopy_radius + Vector3.UP * canopy_base,
			p1 * canopy_radius + Vector3.UP * canopy_base, Vector3.UP * canopy_top,
			Color(0.18, 0.38, 0.16), p0)
	return surface.commit()


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color, normal_hint: Vector3) -> void:
	var wound := (b - a).cross(c - a)
	if wound.length_squared() <= 1e-12:
		return
	var normal := wound.normalized()
	if normal.dot(normal_hint) < 0.0:
		normal = -normal
		var swap := b
		b = c
		c = swap
	for vertex in [a, b, c]:
		surface.set_color(colour)
		surface.set_normal(normal)
		surface.add_vertex(vertex)


func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, normal_hint: Vector3) -> void:
	_add_triangle(surface, a, b, c, colour, normal_hint)
	_add_triangle(surface, a, c, d, colour, normal_hint)


## A flat ring system: an annulus of quads, tilted, double-sided and slightly
## transparent. No shader, no particles.
func _build_rings() -> void:
	if is_star or profile == null or not profile.has_rings:
		return

	var segments := 96
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var inner0 := Vector3(cos(a0), 0.0, sin(a0)) * profile.ring_inner * planet_radius
		var inner1 := Vector3(cos(a1), 0.0, sin(a1)) * profile.ring_inner * planet_radius
		var outer0 := Vector3(cos(a0), 0.0, sin(a0)) * profile.ring_outer * planet_radius
		var outer1 := Vector3(cos(a1), 0.0, sin(a1)) * profile.ring_outer * planet_radius
		for v in [inner0, inner1, outer1, inner0, outer1, outer0]:
			surface.set_color(profile.ring_colour)
			surface.set_normal(Vector3.UP)
			surface.add_vertex(v)

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.55)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ring := MeshInstance3D.new()
	ring.name = "Rings"
	ring.mesh = surface.commit()
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation_degrees = Vector3(
		randf_range(-18.0, 18.0), 0.0, randf_range(-18.0, 18.0)
	)
	add_child(ring)


func _apply_material() -> void:
	if is_star:
		var star_material := StandardMaterial3D.new()
		star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		star_material.albedo_color = Color(1.0, 0.86, 0.55)
		star_material.emission_enabled = true
		star_material.emission = Color(1.0, 0.82, 0.48)
		star_material.emission_energy_multiplier = 1.6
		_material = star_material
		return

	# Terrain is a shader rather than a StandardMaterial3D because it samples
	# the cloud noise to darken the ground under the cloud layer.
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://src/planet/planet_surface.gdshader")
	var coverage := 0.0
	if profile != null and profile.atmosphere != null:
		coverage = profile.atmosphere.cloud_cover
	surface.set_shader_parameter("cloud_cover", coverage)
	surface.set_shader_parameter("cloud_scale", 6.0)
	surface.set_shader_parameter("shadow_strength", 0.55)
	_material = surface


## Identifier for a patch. Level fixes the extents, so face + level + origin
## is enough to identify a cell unambiguously.
static func patch_key(patch: PlanetPatch) -> String:
	return "%d:%d:%d:%d" % [
		patch.face, patch.level, roundi(patch.u0 * 1e6), roundi(patch.v0 * 1e6)
	]


## Recomputes the patch selection for a camera position and syncs the child
## mesh nodes. Returns true when anything changed.
##
## [param movement_threshold] lets the caller widen the interval with speed, so
## a fast mover does not trigger a rebuild every tick.
func update_lod(camera_position: SpacePos, movement_threshold: float = -1.0) -> bool:
	if terrain == null:
		return false
	var threshold := lod_update_distance
	if movement_threshold > threshold:
		threshold = movement_threshold
	if _lod_anchor != null and camera_position.distance_to(_lod_anchor) < threshold:
		return false

	_lod_anchor = camera_position.copy()
	var selected := PlanetLOD.select_patches(camera_position, abs_pos, planet_radius)
	if not PlanetLOD.differs(selected, terrain.patches):
		return false

	terrain.set_patches(selected)
	_sync_patch_nodes(selected)
	return true


## Adds meshes for new patches and frees meshes for patches that dropped out.
func _sync_patch_nodes(selected: Array[PlanetPatch]) -> void:
	var wanted: Dictionary = {}
	for patch: PlanetPatch in selected:
		wanted[patch_key(patch)] = patch

	for key: String in _patch_nodes.keys():
		if not wanted.has(key):
			var node: MeshInstance3D = _patch_nodes[key]
			_patch_nodes.erase(key)
			node.queue_free()

	for key: String in wanted:
		if _patch_nodes.has(key):
			continue
		var patch: PlanetPatch = wanted[key]
		var node := MeshInstance3D.new()
		node.name = "Patch_%s" % key.replace(":", "_")
		node.mesh = PlanetGen.build_patch_mesh(terrain, patch)
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_patch_nodes[key] = node


## Number of patch meshes currently attached. Used by tests and the probe.
func patch_node_count() -> int:
	return _patch_nodes.size()


## Radius of the drawn surface along a direction from the centre.
func surface_radius_towards(direction: Vector3) -> float:
	if terrain == null:
		return planet_radius
	return terrain.collision_radius_at(direction)


## Altitude of a point above the mean planetary radius.
func altitude_of(position: SpacePos) -> float:
	return position.distance_to(abs_pos) - planet_radius
