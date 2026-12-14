extends MeshInstance3D
## A procedurally generated low-poly planet.
##
## The node's position is owned by the world controller, which localises
## [member abs_pos] through the current [Frame] every physics tick.
##
## [member terrain] is both the mesh source and the collision surface. It is
## built once in [method _ready] so that rendering and landing agree exactly.

@export var planet_radius := 3000.0
@export var planet_seed := 1234
@export var segments := 64
@export var rings := 32
@export var displacement := 0.02

## Absolute position of the planet centre in world coordinates.
var abs_pos: SpacePos = SpacePos.new()

## The planet's shape. Shared with the world's [MassiveBody] for collision.
var terrain: PlanetTerrain


func _ready() -> void:
	_rebuild_terrain()
	_apply_material()
	rebuild()


func _rebuild_terrain() -> void:
	if terrain == null:
		terrain = PlanetTerrain.new(
			planet_seed, planet_radius, displacement, 1.6, segments, rings
		)
	else:
		# Reconfigure in place: the world shares this instance with the body's
		# collision handle, so replacing it would leave landing following a
		# planet that is no longer drawn.
		terrain.reconfigure(planet_seed, planet_radius, displacement, 1.6, segments, rings)


func _apply_material() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material_override = material


## Regenerates the mesh from the current parameters. Cheap enough to call
## while tuning the seed in the inspector.
func rebuild() -> void:
	_rebuild_terrain()
	mesh = PlanetGen.build_mesh(terrain)


## Radius of the drawn surface along a direction from the centre.
func surface_radius_towards(direction: Vector3) -> float:
	if terrain == null:
		return planet_radius
	return terrain.collision_radius_at(direction)


## Altitude of a point above the mean planetary radius.
func altitude_of(position: SpacePos) -> float:
	return position.distance_to(abs_pos) - planet_radius
