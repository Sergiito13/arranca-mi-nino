class_name VehicleRoadState
extends RefCounted
## Per instance; profiles remain immutable. No random events or wall-clock input.
enum Zone { FRONT, SIDE, UNDERBODY, BED }
const Surface = VehicleRoadProfile.Surface
const G: float = 9.81
const NORMAL_ENGINE_C: float = 85.0
const AMBIENT_C: float = 20.0

var brake_c: float = AMBIENT_C
var engine_c: float = NORMAL_ENGINE_C
var clutch_wear: float = 0.0
var zone_damage := Vector4.ZERO
var puncture_mask: int = 0
var trailer_kg: float = 0.0
var trailer_braked: bool = false
var rollover_side: float = 0.0
var load_drift_m: float = 0.0
var elapsed_s: float = 0.0
var _roll_seconds: float = 0.0
var _roll_direction: float = 0.0
var _drift_seconds: float = 0.0

func reset_transient() -> void:
	brake_c = AMBIENT_C
	engine_c = NORMAL_ENGINE_C
	elapsed_s = 0.0
	rollover_side = 0.0
	load_drift_m = 0.0
	_roll_seconds = 0.0
	_roll_direction = 0.0
	_drift_seconds = 0.0
	# Existing rescue resets crash condition; tyre/clutch service is explicit.
	zone_damage = Vector4.ZERO

func service() -> void:
	puncture_mask = 0
	clutch_wear = 0.0
	reset_transient()

func attach_trailer(p: VehicleRoadProfile, kg: float, braked: bool) -> bool:
	if not is_finite(kg) or kg < 0.0 or kg > (p.tow_braked_kg if braked else p.tow_unbraked_kg):
		return false
	trailer_kg = kg
	trailer_braked = braked and kg > 0
	return true

func grip(p: VehicleRoadProfile, base: VehiclePhysicalProfile, surface: int, wet: float, water_m: float, speed_kmh: float, pressure: float, wear: float) -> Vector2:
	var result: Vector2 = VehicleDynamics.grip(base, surface == Surface.DIRT, wet, pressure, wear)
	var tyre_condition: Vector2 = VehicleDynamics.grip(base, false, 0, pressure, wear) / base.dry_grip.clamp(Vector2(0.1, 0.1), Vector2(2, 2))
	match surface:
		Surface.GRAVEL: result = p.gravel_grip * tyre_condition * lerpf(1.0, 0.85, wet)
		Surface.PICON: result = p.picon_grip * tyre_condition * lerpf(1.0, 0.80, wet)
		Surface.ICE: result = p.ice_grip * tyre_condition
	if surface == Surface.ASPHALT and wet > 0.0 and water_m >= p.aquaplaning_depth_m:
		var onset: float = p.aquaplaning_kmh * clampf(sqrt(pressure / maxf(base.nominal_pressure_bar, 0.1)), 0.65, 1.3)
		var loss: float = smoothstep(onset, onset + 15.0, speed_kmh) * wet
		result *= lerpf(1.0, p.aquaplaning_grip, loss)
	if puncture_mask != 0:
		result *= p.puncture_grip
	result.y *= lerpf(1.0, 0.72, zone_damage[Zone.SIDE] / 100.0)
	return result.clamp(Vector2(0.05, 0.05), Vector2(2.0, 2.0))

func gust(p: VehicleRoadProfile, steady: Vector3, peak: Vector3) -> Vector3:
	var wave: float = 0.5 + 0.5 * sin(TAU * elapsed_s / maxf(p.gust_period_s, 0.2))
	return (steady + peak * wave * p.gust_response).limit_length(40.0)

func brake_factor(p: VehicleRoadProfile) -> float:
	return lerpf(1.0, 0.48, smoothstep(p.brake_fade_start_c, maxf(p.brake_fade_start_c + 1, p.brake_fade_full_c), brake_c))

func power_factor(p: VehicleRoadProfile) -> float:
	var heat: float = lerpf(1.0, 0.55, smoothstep(p.engine_derate_start_c, maxf(p.engine_derate_start_c + 1, p.engine_derate_full_c), engine_c))
	return heat * lerpf(1.0, 0.65, clutch_wear) * lerpf(1.0, 0.8, zone_damage[Zone.FRONT] / 100.0) * lerpf(1.0, 0.85, zone_damage[Zone.UNDERBODY] / 100.0)

func advance_thermal(p: VehicleRoadProfile, dt: float, mass: float, empty_mass: float, speed: float, brake_accel: float, throttle: float, grade: float, rpm_factor: float) -> void:
	elapsed_s += dt
	var airflow: float = 1.0 + absf(speed) * 0.035
	var brake_power: float = mass * maxf(0.0, brake_accel) * absf(speed)
	brake_c = clampf(brake_c + (brake_power / p.brake_heat_capacity_j_c - (brake_c - AMBIENT_C) * p.brake_cooling_rate * airflow) * dt, AMBIENT_C, 650.0)
	var effort: float = throttle * (0.25 + 0.75 * rpm_factor) * (1.0 + maxf(0.0, grade) * 3.0) * mass / maxf(empty_mass, 1.0)
	engine_c = clampf(engine_c + (p.engine_heat_c_s * effort - (engine_c - NORMAL_ENGINE_C) * p.engine_cooling_rate * airflow) * dt, NORMAL_ENGINE_C, 175.0)
	# Clutch slip during a hill start; not an invented penalty at cruising speed.
	if absf(speed) < 2.0 and grade > p.rollback_grade and throttle > 0.25:
		clutch_wear = minf(1.0, clutch_wear + p.clutch_wear_per_s * throttle * grade / p.rollback_grade * mass / maxf(empty_mass, 1.0) * dt)

## Insufficient braking on a descent permits acceleration, not a fictional hold.
static func braking_speed(speed: float, brake_accel: float, slope_pull: float, dt: float, limit_mps: float) -> float:
	var net: float = brake_accel + slope_pull
	if net >= 0.0:
		return move_toward(speed, 0.0, net * dt)
	return minf(limit_mps, speed - net * dt)

func rollback_velocity(p: VehicleRoadProfile, grade: float, speed: float, dt: float, forced: bool = false) -> float:
	if not forced and grade <= p.rollback_grade:
		return speed
	return move_toward(speed, -3.0, p.rollback_accel * maxf(0.0, grade) * dt)

func tow_resistance(p: VehicleRoadProfile, empty_mass: float) -> float:
	return p.tow_drag_mps2 * trailer_kg / maxf(empty_mass, 1.0)

func max_grade(p: VehicleRoadProfile, fill: float) -> float:
	return lerpf(p.maximum_grade_empty, p.maximum_grade_loaded, clampf(fill, 0.0, 1.0))

func slope_allowed(p: VehicleRoadProfile, grade: float, reversing: bool, fill: float) -> bool:
	var angle: float = rad_to_deg(atan(absf(grade)))
	return (p.geometry_angles_are_transition_limits or angle <= (p.departure_degrees if reversing else p.approach_degrees)) and absf(grade) <= max_grade(p, fill)

func wade_factor(p: VehicleRoadProfile, water_m: float) -> float:
	return lerpf(1.0, 0.0, smoothstep(p.wading_depth_m * 0.5, maxf(0.01, p.wading_depth_m), water_m))

func advance_load(p: VehicleRoadProfile, dt: float, lateral_accel: float, side_degrees: float, cg_height: float, has_cargo: bool, reference_cg_height: float = 0.94) -> void:
	var direction: float = signf(lateral_accel)
	if has_cargo and absf(lateral_accel) > 3.5:
		if signf(_drift_seconds) != direction:
			_drift_seconds = 0.0
		_drift_seconds += direction * dt
		if absf(_drift_seconds) >= p.cargo_drift_delay_s:
			load_drift_m = clampf(load_drift_m - direction * p.cargo_drift_rate_m_s * (1.0 + zone_damage[Zone.BED] / 100.0) * dt, -p.cargo_drift_limit_m, p.cargo_drift_limit_m)
	else:
		_drift_seconds = 0.0
		if not has_cargo:
			load_drift_m = 0.0
	var effective: float = side_degrees + rad_to_deg(atan(lateral_accel / G)) * p.rollover_lateral_weight
	var limit: float = p.rollover_degrees * clampf(reference_cg_height / maxf(cg_height, 0.3), 0.72, 1.15)
	if absf(effective) > limit:
		if _roll_direction != signf(effective):
			_roll_seconds = 0.0
			_roll_direction = signf(effective)
		_roll_seconds += dt
	else:
		_roll_seconds = 0.0
	if _roll_seconds >= p.rollover_dwell_s and rollover_side == 0.0:
		rollover_side = signf(effective)

static func zone(point: Vector3, normal: Vector3, clearance: float) -> int:
	if point.y < clearance and absf(normal.y) > 0.35:
		return Zone.UNDERBODY
	if point.z < -0.75:
		return Zone.FRONT
	if point.z > 0.35 and point.y > clearance:
		return Zone.BED
	return Zone.SIDE

func record_damage(p: VehicleRoadProfile, zone_id: int, amount: float) -> void:
	zone_damage[zone_id] = clampf(zone_damage[zone_id] + maxf(0.0, amount) * p.zone_damage_scale[zone_id], 0.0, 100.0)

func puncture(p: VehicleRoadProfile, wheel: int, shock_mps: float) -> bool:
	if shock_mps < p.puncture_impact_mps or wheel < 0 or wheel > 3:
		return false
	puncture_mask |= 1 << wheel
	return true

func limit_kmh(p: VehicleRoadProfile, normal_limit: float) -> float:
	return minf(normal_limit, p.puncture_max_kmh) if puncture_mask else normal_limit

static func fog_density(baseline: float, strength: float, altitude: float, start_y: float) -> float:
	return lerpf(baseline, 0.025, clampf(strength, 0.0, 1.0) * smoothstep(start_y, start_y + 80.0, altitude))

func noise_db(p: VehicleRoadProfile, throttle: float, grade: float, fill: float) -> float:
	return p.engine_noise_offset_db + p.load_noise_db * throttle * maxf(0.0, grade) * clampf(fill, 0.0, 1.0)
