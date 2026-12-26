extends "res://game/audio/dyna_engine_model.gd"
## Preserve the existing Dyna automatic model and expose sequential selection
## exclusively for vehicle profiles requesting it; no audio implementation.
var _manual_gear: int = 1

func reset() -> void:
	super.reset()
	_manual_gear = 1

func shift(direction: int) -> bool:
	if not profile.manual_sequential or direction == 0 or gear < 0:
		return false
	var next: int = clampi(_manual_gear + signi(direction), 1, maxi(1, profile.forward_ratios.size()))
	if next == _manual_gear:
		return false
	_manual_gear = next
	gear = next
	return true

func advance(speed_mps: float, throttle: float, delta: float) -> void:
	if not profile.manual_sequential:
		super.advance(speed_mps, throttle, delta)
		return
	var speed: float = absf(speed_mps)
	gear = -1 if speed_mps < -0.15 else _manual_gear
	var coupled: float = _shaft_rpm(speed, profile.ratio_for_gear(gear))
	var slip: float = profile.idle_rpm + 750.0 * clampf(throttle, 0.0, 1.0) * (1.0 - clampf(speed / 4.0, 0.0, 1.0))
	var desired: float = clampf(maxf(coupled, slip), profile.idle_rpm, profile.maximum_rpm)
	rpm = lerpf(rpm, desired, 1.0 - exp(-10.0 * maxf(0.0, delta)))
