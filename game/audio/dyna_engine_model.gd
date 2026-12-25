extends RefCounted
## Shared powertrain state: the chassis advances it; HUD/audio only read it.
## Constants retained for older callers/tests; active values come from the profile.
const RATIOS: Array[float] = [4.313, 2.330, 1.436, 1.000, 0.838]
const REVERSE_RATIO: float = 4.220
const FINAL_DRIVE: float = 3.727
const ROLLING_RADIUS_M: float = 0.327
const IDLE_RPM: float = 780.0
const MAX_RPM: float = 3400.0
const UPSHIFT_RPM: float = 2850.0
const DOWNSHIFT_RPM: float = 1330.0
const MIN_SHIFT_TIME: float = 0.36

var profile: VehiclePhysicalProfile = VehiclePhysicalProfile.new()
var gear: int = 1
var rpm: float = IDLE_RPM
var _shift_wait: float = 0.0

func configure(value: VehiclePhysicalProfile) -> void:
	profile = value
	reset()

func reset() -> void:
	gear = 1
	rpm = profile.idle_rpm
	_shift_wait = 0.0

func advance(speed_mps: float, throttle: float, delta: float) -> void:
	var speed: float = absf(speed_mps)
	_shift_wait = maxf(0.0, _shift_wait - delta)
	var direction: int = -1 if speed_mps < -0.15 else 1
	if direction == -1:
		gear = -1
	elif gear == -1 or speed < 0.35:
		gear = 1
	var coupled_rpm: float = _shaft_rpm(speed, profile.ratio_for_gear(gear))
	if gear > 0 and _shift_wait <= 0.0:
		var up_threshold: float = minf(profile.maximum_rpm, lerpf(profile.upshift_rpm - 200.0, profile.upshift_rpm, clampf(throttle, 0.0, 1.0)))
		if coupled_rpm > up_threshold and gear < profile.forward_ratios.size():
			gear += 1
			_shift_wait = MIN_SHIFT_TIME
		elif coupled_rpm < profile.downshift_rpm and gear > 1:
			gear -= 1
			_shift_wait = MIN_SHIFT_TIME
		coupled_rpm = _shaft_rpm(speed, profile.ratio_for_gear(gear))
	var slip_rpm: float = profile.idle_rpm + 520.0 * clampf(throttle, 0.0, 1.0) * (1.0 - clampf(speed / 3.5, 0.0, 1.0))
	var desired: float = clampf(maxf(coupled_rpm, slip_rpm), profile.idle_rpm, maxf(profile.idle_rpm, profile.maximum_rpm))
	rpm = lerpf(rpm, desired, 1.0 - exp(-10.0 * maxf(0.0, delta)))

func _shaft_rpm(speed_mps: float, gear_ratio: float) -> float:
	return speed_mps * 60.0 / (TAU * maxf(profile.rolling_radius_m, 0.1)) * gear_ratio * profile.final_drive

func load_fraction() -> float:
	return clampf((rpm - profile.idle_rpm) / maxf(profile.maximum_rpm - profile.idle_rpm, 1.0), 0.0, 1.0)

func pitch() -> float:
	return clampf(pow(rpm / maxf(profile.idle_rpm, 1.0), 0.57), 0.90, 2.30)

static func skid_intensity(speed_kmh: float, lateral_accel: float, lateral_limit: float) -> float:
	if speed_kmh < 14.0:
		return 0.0
	var fraction: float = absf(lateral_accel) / maxf(lateral_limit, 0.1)
	return smoothstep(0.55, 0.96, fraction)

static func impact_category(speed_mps: float) -> int:
	if speed_mps < 0.65:
		return -1
	if speed_mps < 3.0:
		return 0
	if speed_mps < 6.0:
		return 1
	return 2
