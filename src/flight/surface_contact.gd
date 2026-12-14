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
## what remains.

## How quickly ground friction bleeds off tangential velocity, per second.
## Deliberately gentle: this is a landing gear contact, not sandpaper.
const GROUND_FRICTION := 0.9

## Speed below which a touching ship is considered settled rather than sliding.
const RESTING_SPEED := 1.5

## Distance within which a ship counts as touching even without penetration.
##
## Required: once pushed exactly onto the surface, the next tick shows zero
## penetration, so a strict test would report "in flight" on alternate frames
## and the landed state would flicker.
const CONTACT_TOLERANCE := 0.25


## Resolves [param ship] against [param bodies].
##
## Only the body with the least clearance is resolved. Resolving several in
## sequence can push the ship out of one body and into another, which does not
## converge; correcting the deepest contact and letting the next tick handle
## the remainder is stable and, with non-overlapping bodies, equivalent.
##
## [param mover] is anything with an `abs_pos: SpacePos` and a
## `velocity: Vector3` - the ship, or a player on foot.
##
## Returns the body it ended up touching, or null when clear of all of them.
## Mutates the mover's absolute position and velocity only.
static func resolve(
	mover,
	bodies: Array,
	mover_radius: float,
	delta: float
) -> MassiveBody:
	var contact: MassiveBody = null
	var contact_clearance := INF
	var contact_up := Vector3.ZERO

	for body: MassiveBody in bodies:
		var dx: float = mover.abs_pos.x - body.abs_pos.x
		var dy: float = mover.abs_pos.y - body.abs_pos.y
		var dz: float = mover.abs_pos.z - body.abs_pos.z
		var distance := sqrt(dx * dx + dy * dy + dz * dz)
		if distance <= 0.0:
			continue

		var inverse := 1.0 / distance
		# Up: pointing from the body's centre to the ship.
		var up := Vector3(dx * inverse, dy * inverse, dz * inverse)
		var clearance := distance - body.surface_radius_towards(up) - mover_radius
		if clearance > CONTACT_TOLERANCE:
			continue
		if clearance < contact_clearance:
			contact = body
			contact_clearance = clearance
			contact_up = up

	if contact == null:
		return null

	# Push the ship back to the surface along the surface normal. Within the
	# tolerance band it is already resting, so only correct real penetration.
	if contact_clearance < 0.0:
		var correction := -contact_clearance
		mover.abs_pos.x += contact_up.x * correction
		mover.abs_pos.y += contact_up.y * correction
		mover.abs_pos.z += contact_up.z * correction

	# Absorb the component driving into the ground; keep the rest.
	var radial: float = mover.velocity.dot(contact_up)
	if radial < 0.0:
		mover.velocity -= contact_up * radial

	# Ground friction on whatever tangential motion is left.
	var tangential: Vector3 = mover.velocity - contact_up * mover.velocity.dot(contact_up)
	if not tangential.is_zero_approx():
		mover.velocity -= tangential * clampf(GROUND_FRICTION * delta, 0.0, 1.0)

	return contact


## True when the ship is touching something and moving slowly enough to count
## as landed rather than sliding across the surface.
static func is_resting(mover, touching: MassiveBody) -> bool:
	return touching != null and mover.speed() <= RESTING_SPEED
