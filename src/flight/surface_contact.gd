class_name SurfaceContact
extends RefCounted
## Resolves the ship against solid ground.
##
## The ship is kinematic and does not participate in Godot's physics server:
## its absolute position lives in [SpacePos], far outside what float32 physics
## can represent, and the flight model is deliberately deterministic. Landing
## is therefore an explicit geometric query against each body's
## [PlanetTerrain] rather than a collision shape.
##
## Contact does three things: push the ship back out of the ground, remove the
## velocity component driving it into the ground, and apply ground friction to
## what remains. Tangential motion is preserved, so skimming a surface works.

## How quickly ground friction bleeds off tangential velocity, per second.
const GROUND_FRICTION := 2.5

## Speed below which a touching ship is considered settled rather than sliding.
const RESTING_SPEED := 1.5

## Distance within which a ship counts as touching even without penetration.
##
## Required: once pushed exactly onto the surface, the next tick shows zero
## penetration, so a strict test would report "in flight" on alternate frames
## and the landed state would flicker.
const CONTACT_TOLERANCE := 0.25


## Resolves [param ship] against every body in [param bodies].
##
## Returns the body the ship ended up touching, or null when it is clear of
## all of them. Mutates the ship's absolute position and velocity only.
static func resolve(
	ship: ShipFlight,
	bodies: Array,
	ship_radius: float,
	delta: float
) -> MassiveBody:
	var touching: MassiveBody = null

	for body: MassiveBody in bodies:
		var dx := ship.abs_pos.x - body.abs_pos.x
		var dy := ship.abs_pos.y - body.abs_pos.y
		var dz := ship.abs_pos.z - body.abs_pos.z
		var distance := sqrt(dx * dx + dy * dy + dz * dz)
		if distance <= 0.0:
			continue

		var inverse := 1.0 / distance
		# Up: pointing from the body's centre to the ship.
		var up := Vector3(dx * inverse, dy * inverse, dz * inverse)
		var surface := body.surface_radius_towards(up)
		var minimum_distance := surface + ship_radius
		if distance > minimum_distance + CONTACT_TOLERANCE:
			continue

		# Push the ship back to the surface along the surface normal. Within
		# the tolerance band it is already resting, so only correct real
		# penetration.
		if distance < minimum_distance:
			var correction := minimum_distance - distance
			ship.abs_pos.x += up.x * correction
			ship.abs_pos.y += up.y * correction
			ship.abs_pos.z += up.z * correction

		# Absorb the component driving into the ground; keep the rest.
		var radial := ship.velocity.dot(up)
		if radial < 0.0:
			ship.velocity -= up * radial

		# Ground friction on whatever tangential motion is left.
		var tangential := ship.velocity - up * ship.velocity.dot(up)
		if not tangential.is_zero_approx():
			ship.velocity -= tangential * clampf(GROUND_FRICTION * delta, 0.0, 1.0)

		touching = body

	return touching


## True when the ship is touching something and moving slowly enough to count
## as landed rather than sliding across the surface.
static func is_resting(ship: ShipFlight, touching: MassiveBody) -> bool:
	return touching != null and ship.speed() <= RESTING_SPEED
