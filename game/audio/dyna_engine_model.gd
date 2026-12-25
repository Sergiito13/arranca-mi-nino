extends RefCounted
## Sound-only estimate of the real five-speed Dyna 150 powertrain.
## It observes the arcade speed; it never commands the vehicle's physics.
## Toyota Dyna 100/150 specification, p. 7:
## https://toyotamendrisio.ch/schede/Dyna_Lisitno.pdf#page=7
const RATIOS: Array[float] = [4.313, 2.330, 1.436, 1.000, 0.838]
const REVERSE_RATIO: float = 4.220
const FINAL_DRIVE: float = 3.727
const ROLLING_RADIUS_M: float = 0.327 # 195/70 R15C, independent of stylized mesh
const IDLE_RPM: float = 780.0
const MAX_RPM: float = 3400.0
const UPSHIFT_RPM: float = 2850.0
const DOWNSHIFT_RPM: float = 1330.0
const MIN_SHIFT_TIME: float = 0.36

var gear: int = 1 # -1 = reverse, 1..5 = forward
var rpm: float = IDLE_RPM
var _shift_wait: float = 0.0

func advance(speed_mps: float, throttle: float, delta: float) -> void:
	var speed: float = absf(speed_mps)
	_shift_wait = maxf(0.0, _shift_wait - delta)
	var direction: int = -1 if speed_mps < -0.15 else 1
	if direction == -1:
		gear = -1
	elif gear == -1 or speed < 0.35:
		gear = 1
	var ratio: float = REVERSE_RATIO if gear < 0 else RATIOS[gear - 1]
	var coupled_rpm: float = _shaft_rpm(speed, ratio)
	if gear > 0 and _shift_wait <= 0.0:
		# Hysteresis prevents audible hunting between adjacent gears.
		var up_threshold: float = lerpf(UPSHIFT_RPM - 200.0, UPSHIFT_RPM, clampf(throttle, 0.0, 1.0))
		if coupled_rpm > up_threshold and gear < RATIOS.size():
			gear += 1
			_shift_wait = MIN_SHIFT_TIME
		elif coupled_rpm < DOWNSHIFT_RPM and gear > 1:
			gear -= 1
			_shift_wait = MIN_SHIFT_TIME
		coupled_rpm = _shaft_rpm(speed, RATIOS[gear - 1])
	# Clutch slip during pull-away; the idle floor avoids impossible RPM.
	var slip_rpm: float = IDLE_RPM + 520.0 * clampf(throttle, 0.0, 1.0) * (1.0 - clampf(speed / 3.5, 0.0, 1.0))
	var desired: float = clampf(maxf(coupled_rpm, slip_rpm), IDLE_RPM, MAX_RPM)
	rpm = lerpf(rpm, desired, 1.0 - exp(-10.0 * maxf(0.0, delta)))

func _shaft_rpm(speed_mps: float, gear_ratio: float) -> float:
	return speed_mps * 60.0 / (TAU * ROLLING_RADIUS_M) * gear_ratio * FINAL_DRIVE

func load_fraction() -> float:
	return clampf((rpm - IDLE_RPM) / (MAX_RPM - IDLE_RPM), 0.0, 1.0)

func pitch() -> float:
	return clampf(pow(rpm / IDLE_RPM, 0.57), 0.90, 2.30)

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
