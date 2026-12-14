class_name Navigation
extends RefCounted
## Small geometry helpers for telling the pilot where things are.
##
## Exists because bodies disappear past the draw distance: without some
## indication of direction, flying away from a planet loses it entirely. A
## proper distance LOD impostor is the real fix; this is the cheap half that
## works at any range.

## Horizontal bearing of [param to_target] relative to a viewpoint, in
## degrees: 0 straight ahead, +90 to the right, +/-180 directly behind.
##
## [param forward] and [param right] must be a horizontal-aligned pair from
## the viewer's basis.
static func horizontal_bearing(forward: Vector3, right: Vector3, to_target: Vector3) -> float:
	if to_target.length_squared() < 1e-12:
		return 0.0
	var target := to_target.normalized()
	return rad_to_deg(atan2(target.dot(right.normalized()), target.dot(forward.normalized())))


## Coarse verbal direction for a bearing, for a text HUD.
static func describe(bearing_degrees: float) -> String:
	if absf(bearing_degrees) < 20.0:
		return "ahead"
	if absf(bearing_degrees) > 160.0:
		return "behind"
	return "right" if bearing_degrees > 0.0 else "left"


## Human-readable distance: metres, kilometres, or megametres.
static func format_distance(metres: float) -> String:
	if metres >= 1.0e9:
		return "%.2f Gm" % (metres / 1.0e9)
	if metres >= 1.0e6:
		return "%.2f Mm" % (metres / 1.0e6)
	if metres >= 1000.0:
		return "%.1f km" % (metres / 1000.0)
	return "%.0f m" % metres
