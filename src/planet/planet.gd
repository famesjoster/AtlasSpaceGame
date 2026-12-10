extends MeshInstance3D
## A procedurally generated low-poly planet.
##
## The node's position is owned by the world controller, which localises
## [member abs_pos] through the current [Frame] every physics tick.

@export var planet_radius := 3000.0
@export var planet_seed := 1234
@export var segments := 64
@export var rings := 32
@export var displacement := 0.02

## Absolute position of the planet centre in world coordinates.
var abs_pos: SpacePos = SpacePos.new()


func _ready() -> void:
	_apply_material()
	rebuild()


func _apply_material() -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	material_override = material


## Regenerates the mesh from the current parameters. Cheap enough to call
## while tuning the seed in the inspector.
func rebuild() -> void:
	mesh = PlanetGen.build_mesh(
		planet_radius, planet_seed, segments, rings, displacement
	)


## Altitude of a point above the mean planetary radius.
func altitude_of(position: SpacePos) -> float:
	return position.distance_to(abs_pos) - planet_radius
