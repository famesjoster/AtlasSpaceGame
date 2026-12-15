class_name DistanceLOD
extends RefCounted
## Scaled-space rendering for distant bodies.
##
## Once a body is far enough away it is useless to draw at its true position:
## it falls outside the camera's far plane, and even inside it, a sphere of
## radius 1200 m at 500 km is a couple of pixels of geometry that costs a full
## mesh to submit.
##
## Instead the body is replaced by a proxy parked at a fixed distance in front
## of the camera and scaled so its *apparent* size matches the real body. The
## proxy then stays visible at any range - which is what lets a planet remain
## a landmark after you have flown away from it, and what will later let a star
## be a destination you can point at.

## Transform for a unit-radius impostor standing in for a body.
##
## [param to_body] is the body's offset from the camera, in the same space the
## transform will be used in. The result is camera-relative: the caller adds
## the camera position. The proxy keeps the body's direction and its angular
## radius exactly, so swapping between real mesh and proxy does not change how
## large the body looks.
static func impostor_transform(to_body: Vector3, body_radius: float, view_distance: float) -> Transform3D:
	var distance := to_body.length()
	if distance <= 0.0 or body_radius <= 0.0 or view_distance <= 0.0:
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)

	# A sphere of radius r at distance D subtends asin(r/D). An impostor at
	# view_distance subtends asin(s/view_distance), so s = view_distance *
	# (r/D) reproduces the angle exactly. Using tan here instead would make
	# the proxy slightly too large, which shows as a visible pop when the swap
	# happens.
	var ratio := clampf(body_radius / distance, 0.0, 0.999999)
	var proxy_radius := view_distance * ratio
	var direction := to_body / distance

	return Transform3D(
		Basis().scaled(Vector3(proxy_radius, proxy_radius, proxy_radius)),
		direction * view_distance
	)


## Whether a body at [param distance] should be drawn as an impostor.
##
## Two independent reasons to switch:
##
## - The body is small in view (`distance > max(threshold, radius * 8)`).
## - The body is beyond the camera's far plane. The far plane follows the
##   nearest body's horizon and can be as small as 60 km, while `radius * 8`
##   for a 40 km planet is 320 km, so a body between those two distances was
##   handed its real mesh back and then clipped: the "planet disappears when
##   you fly away" bug.
##
## The second test uses the distance to the body's *surface* (distance -
## radius), not to its centre. Using the centre made a planet you are standing
## on an impostor: its centre is a whole radius away, which exceeds 0.6x a
## 60 km far plane, so the ground vanished and collision kept using the real
## terrain underneath - landing appeared to fail and the altimeter went
## negative.
static func should_use_impostor(
	distance: float, body_radius: float, threshold: float, far_plane: float = 0.0
) -> bool:
	if far_plane > 0.0 and distance - body_radius > far_plane * 0.8:
		return true
	return distance > maxf(threshold, body_radius * 8.0)
