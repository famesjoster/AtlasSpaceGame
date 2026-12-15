class_name MassiveBody
extends RefCounted
## A body whose gravity governs local flight rules: a planet, moon or star.
##
## Bodies contribute a speed ceiling that falls off as you approach them,
## which is what makes crossing a system fast in open space and manoeuvring
## near a planet slow. See [FlightRules].

## Absolute position of the body's centre.
var abs_pos: SpacePos

## Mean radius in metres.
var radius: float

## Distance out to which this body constrains ship speed. Beyond it, flight
## is unconstrained by this body.
var influence_radius: float

## Human-readable name, for the HUD. May be empty.
var display_name: String

## The body's actual shape, shared with its visual mesh so that the surface
## the player sees is the surface they land on. When null, the body is
## treated as a smooth sphere of [member radius].
var terrain: PlanetTerrain

## Gravitational acceleration at the mean surface, in m/s^2.
var surface_gravity: float = 9.8

## Whether this body is a star. Stars are drawn emissive and host orbits.
var is_star := false

## Short description for the HUD: "Star", "Rocky planet", "Moon", ...
var kind := "Body"

## The body's atmosphere, derived from the planet profile. Null or vacuum for
## airless bodies.
var atmosphere: AtmosphereProfile

## The body's life, derived from the planet profile.
var life: LifeProfile


func _init(
	p_abs_pos: SpacePos,
	p_radius: float,
	p_influence_radius: float,
	p_display_name: String = ""
) -> void:
	abs_pos = p_abs_pos
	radius = p_radius
	display_name = p_display_name
	# The influence radius must exceed the radius, otherwise there is no band
	# over which the speed ceiling can taper and it would step straight from
	# SURFACE_SPEED to OPEN_SPACE_SPEED.
	influence_radius = maxf(p_influence_radius, p_radius * 1.01)


## Distance from the body's centre to [param position], in metres.
func distance_from(position: SpacePos) -> float:
	return position.distance_to(abs_pos)


## Height above the mean surface of [param position], in metres.
func altitude_of(position: SpacePos) -> float:
	return distance_from(position) - radius


## Height above the surface actually drawn at [param position], in metres.
##
## Unlike [method altitude_of] this accounts for terrain and sea level, so a
## ship resting on the ground reads about ship_radius rather than a negative
## number whenever it is standing in a basin below the mean radius.
func altitude_above_surface(position: SpacePos) -> float:
	var dx := position.x - abs_pos.x
	var dy := position.y - abs_pos.y
	var dz := position.z - abs_pos.z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	if distance <= 0.0:
		return -surface_radius_towards(Vector3.UP)
	var direction := Vector3(dx / distance, dy / distance, dz / distance)
	return distance - surface_radius_towards(direction)


## Gravitational acceleration at [param position], pointing toward the
## body's centre. Inverse-square, measured against the mean radius, and zero
## beyond the influence radius so distant bodies cannot tug the ship.
func gravity_at(position: SpacePos) -> Vector3:
	var dx := abs_pos.x - position.x
	var dy := abs_pos.y - position.y
	var dz := abs_pos.z - position.z
	var distance := sqrt(dx * dx + dy * dy + dz * dz)
	if distance <= 0.0 or distance >= influence_radius:
		return Vector3.ZERO
	var ratio := radius / distance
	var magnitude := surface_gravity * ratio * ratio
	var inverse := 1.0 / distance
	return Vector3(dx * inverse, dy * inverse, dz * inverse) * magnitude


## Radius of the drawn surface along [param direction] from the centre.
## Falls back to the mean radius for bodies with no terrain.
func surface_radius_towards(direction: Vector3) -> float:
	if terrain != null:
		return terrain.collision_radius_at(direction)
	return radius
