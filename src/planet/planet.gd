extends MeshInstance3D
## A procedurally generated cube-sphere planet.
##
## The node's position is owned by the world controller, which localises
## [member abs_pos] through the current [Frame] every physics tick.
##
## [member terrain] is both the mesh source and the collision surface. It is
## reconfigured in place as the level of detail changes, so the world's
## [MassiveBody] handle - which shares this instance - always collides with
## the mesh that is actually drawn.

@export var planet_radius := 3000.0
@export var planet_seed := 1234
@export var displacement := 0.02
@export var noise_frequency := 1.6

## Absolute position of the planet centre in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## The planet's shape. Shared with the world's [MassiveBody] for collision.
var terrain: PlanetTerrain


func _ready() -> void:
	_apply_material()
	terrain = PlanetTerrain.new(
		planet_seed, planet_radius, displacement, noise_frequency, PlanetGen.MIN_RESOLUTION
	)
	rebuild()


func _apply_material() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material_override = material


## Regenerates the mesh at the terrain's current resolution.
func rebuild() -> void:
	if terrain == null:
		return
	mesh = PlanetGen.build_mesh(terrain)


## Selects a subdivision level for the given altitude and rebuilds if it
## changed. Called by the world; cheap when nothing changes.
##
## Returns true if the mesh was rebuilt.
func update_lod(altitude: float) -> bool:
	if terrain == null:
		return false
	var wanted := PlanetGen.resolution_for_altitude(altitude, planet_radius)
	if wanted == terrain.resolution:
		return false
	# Reconfigure rather than replace, so anything holding this terrain (the
	# body's collision handle) follows the change.
	terrain.reconfigure(
		planet_seed, planet_radius, displacement, noise_frequency, wanted
	)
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
