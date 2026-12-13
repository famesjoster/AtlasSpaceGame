class_name CelestialBodyDef
extends RefCounted
## A description of one massive body in a system.
##
## Deliberately separate from [MassiveBody]: this is the *definition* (what the
## system says exists), while [MassiveBody] is the runtime handle the flight
## rules and simulation use. Keeping them apart means a system can be described,
## serialised, seeded and tested without instantiating any nodes.

var display_name := "Body"
var body_seed := 0
var radius := 1000.0

## Absolute position of the centre, metres.
var abs_pos: SpacePos = SpacePos.new()

## Distance out to which this body constrains ship speed, metres.
var influence_radius := 13000.0


func to_massive_body() -> MassiveBody:
	return MassiveBody.new(abs_pos, radius, influence_radius, display_name)
