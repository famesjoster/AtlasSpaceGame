class_name ShipInput
extends RefCounted
## A single frame's worth of pilot input for [ShipFlight].
##
## Kept as a plain data object so flight behaviour can be tested headlessly
## without a window, an input device, or the [Input] singleton.

## Forward thrust axis, -1 (retro) .. 1 (main drive).
var thrust_forward: float = 0.0

## Vertical translation axis, -1 (down) .. 1 (up).
var thrust_vertical: float = 0.0

## Lateral translation axis, -1 (left) .. 1 (right).
var thrust_lateral: float = 0.0

## Rotation rates as normalised axes, -1 .. 1.
var pitch: float = 0.0
var yaw: float = 0.0
var roll: float = 0.0

## Mouse-driven look, in radians for this frame (not a rate).
var look_pitch: float = 0.0
var look_yaw: float = 0.0

## Boost axis, 0 .. 1.
var boost: float = 0.0


func is_idle() -> bool:
	return (
		is_zero_approx(thrust_forward)
		and is_zero_approx(thrust_vertical)
		and is_zero_approx(thrust_lateral)
		and is_zero_approx(pitch)
		and is_zero_approx(yaw)
		and is_zero_approx(roll)
		and is_zero_approx(look_pitch)
		and is_zero_approx(look_yaw)
		and is_zero_approx(boost)
	)
