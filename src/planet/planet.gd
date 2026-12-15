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
var _material: StandardMaterial3D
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


func _apply_material() -> void:
	_material = StandardMaterial3D.new()
	if is_star:
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.albedo_color = Color(1.0, 0.86, 0.55)
		_material.emission_enabled = true
		_material.emission = Color(1.0, 0.82, 0.48)
		_material.emission_energy_multiplier = 1.6
		return
	_material.vertex_color_use_as_albedo = true
	_material.roughness = 1.0
	_material.metallic_specular = 0.0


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
