class_name CelestialBodyDef
extends RefCounted
## A description of one massive body in a system.
##
## Deliberately separate from [MassiveBody]: this is the *definition* (what the
## system says exists), while [MassiveBody] is the runtime handle the flight
## rules and simulation use. Keeping them apart means a system can be described,
## serialised, seeded and tested without instantiating any nodes.

enum BodyType { PLANET, MOON, STAR }

var display_name := "Body"
var body_type: int = BodyType.PLANET
var body_seed := 0
var radius := 1000.0

## Gravitational acceleration at the mean surface, m/s^2. Zero means "derive
## it from the planet profile and radius".
var surface_gravity := 0.0

## Static orbital placement, relative to [member orbit_parent].
##
## Orbits are not simulated - positions are resolved once when the system is
## built. What matters now is that the system has a shape and a centre, not
## that it moves. Dynamic orbits are a later problem, and the [Frame] already
## handles bodies that change position.
var orbit_parent := -1
var orbit_radius := 0.0
var orbit_phase := 0.0
var orbit_inclination := 0.0

## Absolute position of the centre, metres.
var abs_pos: SpacePos = SpacePos.new()

## Distance out to which this body constrains ship speed, metres.
var influence_radius := 13000.0


func to_massive_body() -> MassiveBody:
	var body := MassiveBody.new(abs_pos, radius, influence_radius, display_name)
	body.surface_gravity = surface_gravity
	body.is_star = body_type == BodyType.STAR
	if body.is_star:
		body.kind = "Star"
		return body

	# Gravity and atmosphere come from the same profile as the surface, so
	# what you see, what holds you down and what tints the sky all agree.
	var profile := PlanetProfile.from_seed(body_seed)
	body.atmosphere = profile.atmosphere
	body.life = profile.life
	if body.surface_gravity <= 0.0:
		body.surface_gravity = profile.surface_gravity_for(radius)
	if body_type == BodyType.MOON:
		body.kind = "Moon"
	else:
		body.kind = "%s planet" % profile.type_name
	return body
