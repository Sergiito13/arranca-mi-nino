extends RefCounted
## Passive sound decisions. VehicleDrive and cargo are never written here.
enum Act { SILENT, BRUSH, TAP, DENT, CRASH }
enum Zone { CHASSIS, CAB, BED }

const ONSET_S: float = 0.14
const RELEASE_S: float = 0.10
const REARM_S: float = 0.32

var sliding: bool = false
var slip_angle_deg: float = 0.0
var slip_volume: float = 0.0
var _onset: float = 0.0
var _release: float = 0.0
var _rearm: float = 0.0
var _last_collider: int = 0
var _since_contact: float = INF

func advance(delta: float, local_velocity: Vector3, grounded: bool, demand: float, grip: float) -> void:
	_since_contact += delta
	_rearm = maxf(0.0, _rearm - delta)
	var lateral := absf(local_velocity.x)
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	# Measure against the longitudinal axis in either direction. At full
	# lock and 61 km/h the chassis reaches about 1 m/s of slip (~3.4 deg).
	slip_angle_deg = rad_to_deg(atan2(lateral, absf(local_velocity.z)))
	var entering := grounded and speed >= 7.8 and demand >= 1.02 and grip >= 0.80 \
			and lateral >= 0.76 and slip_angle_deg >= 2.7
	var holding := grounded and speed >= 6.7 and demand >= 0.86 and grip >= 0.60 \
			and lateral >= 0.56 and slip_angle_deg >= 2.0
	if not sliding:
		_onset = _onset + delta if entering and _rearm <= 0.0 else 0.0
		if _onset >= ONSET_S:
			sliding = true
			_release = 0.0
	else:
		_release = 0.0 if holding else _release + delta
		if _release >= RELEASE_S or not grounded:
			sliding = false
			_onset = 0.0
			_rearm = REARM_S
	var target := 0.0
	if sliding and holding:
		var angle_weight := smoothstep(1.9, 6.0, slip_angle_deg)
		var speed_weight := smoothstep(6.7, 17.0, speed)
		target = sqrt(angle_weight * speed_weight) * smoothstep(0.50, 1.04, lateral)
	var rate := 15.0 if target > slip_volume else 10.0
	slip_volume = lerpf(slip_volume, target, 1.0 - exp(-rate * delta))

func accept_contact(collider_id: int) -> bool:
	# A brief separation at a wall seam is not a second collision.
	if _since_contact < (0.50 if _last_collider == collider_id else 0.20):
		return false
	_last_collider = collider_id
	_since_contact = 0.0
	return true

static func act(normal_mps: float, tangent_mps: float, damage_threshold: float) -> Act:
	if normal_mps >= damage_threshold:
		return Act.CRASH
	if normal_mps > 0.15 and normal_mps < 3.0 and tangent_mps > maxf(1.6, normal_mps * 1.8):
		return Act.BRUSH
	if normal_mps < 0.65:
		return Act.SILENT
	return Act.TAP if normal_mps < 3.0 else Act.DENT

static func zone(point: Vector3) -> Zone:
	# Chassis coordinates are in metres, nose at -Z and ground at Y=0.
	if point.z >= 0.20 and point.y >= 1.15:
		return Zone.BED
	if point.z < 0.10 and point.y >= 0.44:
		return Zone.CAB
	return Zone.CHASSIS

static func glass_relevant(kind: Act, point: Vector3, normal: Vector3, speed: float) -> bool:
	if kind != Act.CRASH or point.z >= 0.10:
		return false
	# Direct window strikes and severe frontal compression rattle the glass.
	var window := point.y >= 1.12 and (absf(normal.x) > 0.55 or normal.z > 0.55)
	var frontal := point.z < -1.15 and normal.z > 0.75 and speed >= 8.0
	return window or frontal

static func gain(kind: Act, normal_mps: float, tangent_mps: float) -> float:
	match kind:
		Act.BRUSH:
			return lerpf(0.055, 0.15, smoothstep(1.6, 14.0, tangent_mps))
		Act.TAP:
			return lerpf(0.10, 0.20, smoothstep(0.65, 3.0, normal_mps))
		Act.DENT:
			return lerpf(0.22, 0.36, smoothstep(3.0, 6.0, normal_mps))
		Act.CRASH:
			return lerpf(0.40, 0.65, smoothstep(6.0, 15.0, normal_mps))
	return 0.0
