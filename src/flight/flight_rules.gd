class_name FlightRules
extends RefCounted
## Speed policy: how fast the ship may travel at a given point in space.
##
## We deliberately do not simulate relativistic effects. The ship is a
## kinematic object moving through a static world, so "faster than light"
## would either need a full relativistic simulation (no gameplay benefit) or
## a clock hack that breaks determinism. Instead we take the Elite Dangerous
## approach: the speed ceiling is a function of position, set by nearby
## massive bodies. Deep space is fast, approaching a planet is slow.
##
## The result is still a single, testable rule with no special cases, and it
## keeps the door open for an explicit jump-drive later.

## Speed ceiling in open space, far from any body, in m/s.
const OPEN_SPACE_SPEED := 5000.0

## Speed ceiling at a body's mean surface, in m/s.
const SURFACE_SPEED := 40.0


## Speed ceiling at [param position], given the [param bodies] in range.
##
## Takes the most restrictive body: being near two planets means obeying the
## closer one's limit, not their sum.
static func speed_limit(position: SpacePos, bodies: Array) -> float:
	var limit := OPEN_SPACE_SPEED
	for body: MassiveBody in bodies:
		var distance := body.distance_from(position)
		if distance >= body.influence_radius:
			continue
		var span := body.influence_radius - body.radius
		var t := 0.0
		if span > 0.0:
			t = clampf((distance - body.radius) / span, 0.0, 1.0)
		# Smoothstep gives zero gradient at both ends, so the ceiling does not
		# jump abruptly as you cross the influence boundary or touch down.
		var body_limit := lerpf(SURFACE_SPEED, OPEN_SPACE_SPEED, smoothstep(0.0, 1.0, t))
		limit = minf(limit, body_limit)
	return limit


## The body most strongly constraining [param position], or null in open space.
## Uses the same influence test as [method speed_limit].
static func dominant_body(position: SpacePos, bodies: Array) -> MassiveBody:
	var closest: MassiveBody = null
	var closest_distance := INF
	for body: MassiveBody in bodies:
		var distance := body.distance_from(position)
		if distance >= body.influence_radius:
			continue
		if distance < closest_distance:
			closest = body
			closest_distance = distance
	return closest
