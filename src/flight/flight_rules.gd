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
const OPEN_SPACE_SPEED := 100000.0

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
		limit = minf(limit, _limit_for_body(body, distance))
	return limit


## The body whose limit is lowest at [param position], or null in open space.
## This is not simply the nearest body: a close, weak body can allow more speed
## than one further away.
static func dominant_body(position: SpacePos, bodies: Array) -> MassiveBody:
	var best: MassiveBody = null
	var best_limit := OPEN_SPACE_SPEED
	var best_distance := INF
	for body: MassiveBody in bodies:
		var distance := body.distance_from(position)
		if distance >= body.influence_radius:
			continue
		var limit := _limit_for_body(body, distance)
		if limit < best_limit or (is_equal_approx(limit, best_limit) and distance < best_distance):
			best = body
			best_limit = limit
			best_distance = distance
	return best


static func _limit_for_body(body: MassiveBody, distance: float) -> float:
	var span := body.influence_radius - body.radius
	if span <= 0.0:
		return SURFACE_SPEED
	var t := clampf((distance - body.radius) / span, 0.0, 1.0)
	# Smoothstep gives zero gradient at both ends, so the ceiling does not
	# jump abruptly as you cross the influence boundary or touch down.
	return lerpf(SURFACE_SPEED, OPEN_SPACE_SPEED, smoothstep(0.0, 1.0, t))
