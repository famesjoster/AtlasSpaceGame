extends MeshInstance3D
## A procedurally generated cube-sphere planet with quadtree level of detail.
##
## The node's position is owned by the world controller, which localises
## [member abs_pos] through the current [Frame] every physics tick.
##
## [member terrain] is both the mesh source and the collision surface. It holds
## the patch selection, and is reconfigured in place, so the world's
## [MassiveBody] handle - which shares this instance - always collides with the
## mesh that is actually drawn.

@export var planet_radius := 3000.0
@export var planet_seed := 1234
@export var displacement := 0.02
@export var noise_frequency := 12.0

## How far the camera must move before the patch selection is recomputed.
## Recomputing every tick would be wasteful; not recomputing at all would leave
## coarse patches under the player as they cross the surface.
@export var lod_update_distance := 25.0

## Absolute position of the planet centre in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## The planet's shape and patch selection.
var terrain: PlanetTerrain

var _lod_anchor: SpacePos = null


func _ready() -> void:
	_apply_material()
	terrain = PlanetTerrain.new(
		planet_seed, planet_radius, displacement, noise_frequency
	)
	rebuild()


func _apply_material() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material_override = material


## Regenerates the mesh from the terrain's current patches.
func rebuild() -> void:
	if terrain == null:
		return
	mesh = PlanetGen.build_mesh(terrain)


## Recomputes the patch selection for a camera position and rebuilds if it
## changed. Returns true when the mesh was rebuilt.
func update_lod(camera_position: SpacePos) -> bool:
	if terrain == null:
		return false
	if _lod_anchor != null and camera_position.distance_to(_lod_anchor) < lod_update_distance:
		return false

	_lod_anchor = camera_position.copy()
	var selected := PlanetLOD.select_patches(camera_position, abs_pos, planet_radius)
	if not PlanetLOD.differs(selected, terrain.patches):
		return false

	terrain.set_patches(selected)
	rebuild()
	return true


## Radius of the drawn surface along a direction from the centre.
func surface_radius_towards(direction: Vector3) -> float:
	if terrain == null:
		return planet_radius
	return terrain.collision_radius_at(direction)


## Altitude of a point above the mean planetary radius.
func altitude_of(position: SpacePos) -> float:
	return position.distance_to(abs_pos) - planet_radius
