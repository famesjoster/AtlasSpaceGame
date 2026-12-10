class_name Frame
extends RefCounted
## A local rendering frame: a moving origin that world geometry is drawn
## relative to, so the numbers handed to the GPU stay small and precise.
##
## Rendering always happens in metres relative to [member origin]. Because
## the origin is snapped to a coarse grid, the camera's local position stays
## within [constant SNAP] of zero and float32 precision stays good no matter
## how far from the system origin the player has travelled.
##
## Callers keep absolute positions in [SpacePos] and convert only when
## writing node transforms. See docs/ARCHITECTURE.md.

## Origin snap interval in metres. 2048 m keeps the camera within +/-2048 m,
## where float32 resolution is ~0.25 mm.
const SNAP := 2048.0

## Distance from the origin at which the frame should be rebased.
const REBASE_THRESHOLD := SNAP

var origin: SpacePos


func _init(initial_origin: SpacePos = null) -> void:
	origin = initial_origin if initial_origin != null else SpacePos.new()


## Converts an absolute position into metres relative to this frame's origin.
func localize(p: SpacePos) -> Vector3:
	return Vector3(p.x - origin.x, p.y - origin.y, p.z - origin.z)


## True when [param focus] has drifted far enough that the frame should move.
func should_rebase(focus: SpacePos, threshold: float = REBASE_THRESHOLD) -> bool:
	return localize(focus).length() > threshold


## Moves the frame origin to the grid cell containing [param focus].
## Returns true if the origin actually changed.
func rebase_to(focus: SpacePos, snap: float = SNAP) -> bool:
	var new_origin := SpacePos.new(
		snappedf(focus.x, snap),
		snappedf(focus.y, snap),
		snappedf(focus.z, snap),
	)
	var changed := not new_origin.is_equal_approx(origin)
	origin = new_origin
	return changed
