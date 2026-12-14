class_name GravityField
extends RefCounted
## Sums the gravitational acceleration of every body in range.
##
## Bodies contribute nothing beyond their influence radius, so a ship in deep
## space is weightless and a planet nearby dominates.

## Gravitational acceleration at [param position], in m/s^2, in world axes.
static func acceleration_at(position: SpacePos, bodies: Array) -> Vector3:
	var total := Vector3.ZERO
	for body: MassiveBody in bodies:
		total += body.gravity_at(position)
	return total


## Direction of "up" at [param position]: opposite to gravity, or +Y when
## weightless.
static func up_at(position: SpacePos, bodies: Array) -> Vector3:
	var gravity := acceleration_at(position, bodies)
	if gravity.length_squared() < 1e-9:
		return Vector3.UP
	return -gravity.normalized()
