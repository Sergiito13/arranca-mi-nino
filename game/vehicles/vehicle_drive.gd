class_name VehicleDrive
extends Node3D

# Stable interface for HUD, input, camera and future mission rules.
signal speed_changed(kmh: float)
signal contact_observed(speed_mps: float)
signal contact_sound_observed(collider_id: int, point: Vector3, normal: Vector3, normal_mps: float, tangent_mps: float)
signal condition_changed(percent: float)
signal engine_telemetry_changed(rpm: float, gear: int)
signal passenger_discomfort(severity: float)
signal doors_changed(open: bool)

const MPS_TO_KMH: float = 3.6
const SPEED_SIGNAL_EPSILON: float = 0.1

@export var config: VehicleConfig
@export var body: Node3D

# Physics state only. The mesh and any observers read this without touching saves or HUD.
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")

var cargo := CargoLoad.new()
var road_state := VehicleRoadState.new()
var surface_override: int = VehicleRoadProfile.Surface.AUTO
var standing_water_m: float = 0.0
var wind_gust_mps: Vector3 = Vector3.ZERO
var current_grade: float = 0.0
var last_surface: int = VehicleRoadProfile.Surface.ASPHALT
var curb_steps: int = 0
var last_curb_rise_m: float = 0.0
var powertrain = preload("res://game/vehicles/vehicle_transmission.gd").new()
var comfort_score: float = 100.0
var doors_open: bool = false
var _comfort_cooldown: float = 0.0
var tyre_pressure_bar: float = 3.5
var tyre_wear: float = 0.0
var road_wetness: float = 0.0
var wind_mps: Vector3 = Vector3.ZERO
var centre_of_mass_m: Vector3 = Vector3.ZERO
var _condition_percent: float = 100.0
var longitudinal_accel_mps2: float = 0.0
var lateral_accel_mps2: float = 0.0
# Passive acoustic telemetry; never used to change handling.
var tyre_demand_ratio: float = 0.0
var tyre_applied_ratio: float = 0.0
var tyre_sound_grounded: bool = false
var tyre_local_velocity: Vector3 = Vector3.ZERO

var _throttle: float = 0.0
var _brake: float = 0.0
var _steering: float = 0.0
var _speed_kmh: float = 0.0

## World-space wind velocity; zero is the default until a weather system sets it.
func set_environment(wetness: float, wind_velocity: Vector3) -> void:
	road_wetness = clampf(wetness, 0.0, 1.0) if is_finite(wetness) else 0.0
	wind_mps = wind_velocity.slide(Vector3.UP).limit_length(40.0) if wind_velocity.is_finite() else Vector3.ZERO

## Weather and surface inputs are explicit; no invented daily weather.
func set_road_conditions(surface: int, water_m: float, gust_mps: Vector3) -> void:
	surface_override = clampi(surface, VehicleRoadProfile.Surface.AUTO, VehicleRoadProfile.Surface.ICE)
	standing_water_m = clampf(water_m, 0.0, 1.5) if is_finite(water_m) else 0.0
	wind_gust_mps = gust_mps.slide(Vector3.UP).limit_length(40.0) if gust_mps.is_finite() else Vector3.ZERO

func attach_trailer(kg: float, braked: bool) -> bool:
	return road_state.attach_trailer(config.physical.road, kg, braked)

## Workshop integration point. Rescue/reset does not repair punctures or clutch.
func service_vehicle() -> void:
	road_state.service()
	_condition_percent = 100.0
	set_tyre_condition(config.physical.initial_pressure_bar, config.physical.initial_wear)
	condition_changed.emit(_condition_percent)

func engine_noise_db() -> float:
	return road_state.noise_db(config.physical.road, _throttle, current_grade, cargo_percent() / 100.0)

func set_tyre_condition(pressure_bar: float, wear: float) -> void:
	tyre_pressure_bar = clampf(pressure_bar, 1.0, 12.0) if is_finite(pressure_bar) else config.physical.nominal_pressure_bar
	tyre_wear = clampf(wear, 0.0, 1.0) if is_finite(wear) else 0.0

func mass_kg() -> float:
	return config.empty_mass_kg + cargo_mass_kg() + road_state.trailer_kg

func cargo_mass_kg() -> float:
	return cargo.count() * config.bunch_mass_kg

func cargo_capacity_kg() -> float:
	return config.load_capacity_units * config.bunch_mass_kg

func cargo_percent() -> float:
	return 100.0 * float(cargo.count()) / maxf(float(config.load_capacity_units), 1.0)

func condition_percent() -> float:
	return _condition_percent

func engine_condition_factor() -> float:
	return lerpf(config.damaged_engine_min_factor, 1.0, _condition_percent / 100.0) * road_state.power_factor(config.physical.road) * config.physical.accessory_power_factor

# Only discrete incoming wall contacts reach here, not floor facets or sustained pushing.
func _record_impact(impact_mps: float) -> void:
	var damage: float = maxf(0.0, impact_mps - config.damage_threshold_mps) * config.damage_percent_per_mps
	_apply_damage(damage)

func _apply_damage(damage: float) -> void:
	var remaining: float = maxf(0.0, _condition_percent - damage)
	if not is_equal_approx(remaining, _condition_percent):
		_condition_percent = remaining
		condition_changed.emit(_condition_percent)

func try_load_count(units: int) -> bool:
	if units < 0 or units > config.load_capacity_units:
		return false
	var p: VehiclePhysicalProfile = config.physical
	var mass: float = config.empty_mass_kg + units * config.bunch_mass_kg
	if config.max_gross_mass_kg > 0.0 and mass > config.max_gross_mass_kg:
		return false
	var occupied := PackedByteArray()
	occupied.resize(config.load_capacity_units)
	for slot: int in range(units):
		occupied[slot] = 1
	var cg: Vector3 = VehicleDynamics.centre(p, config.empty_mass_kg, config.bunch_mass_kg, occupied, Vector3.ZERO, config.load_positions_m)
	var front: float = VehicleDynamics.front_load_fraction(p,cg,0.0) * mass
	if (config.max_front_axle_kg > 0.0 and front > config.max_front_axle_kg) or (config.max_rear_axle_kg > 0.0 and mass - front > config.max_rear_axle_kg):
		return false
	cargo.set_count(units)
	return true

func set_doors(open: bool) -> bool:
	if not config.door_interlock or (open and speed_kmh() > 0.3):
		return false
	doors_open = open
	doors_changed.emit(open)
	return true

func shift_gear(direction: int) -> bool:
	return powertrain.shift(direction)

func advance_comfort(delta: float) -> void:
	if config.load_can_spill or cargo.count() == 0:
		return
	var stress: float = maxf(absf(lateral_accel_mps2), absf(longitudinal_accel_mps2))
	_comfort_cooldown = maxf(0.0, _comfort_cooldown - delta)
	if stress > config.comfort_limit_mps2:
		comfort_score = maxf(0.0, comfort_score - (stress - config.comfort_limit_mps2) * delta)
		if _comfort_cooldown <= 0.0:
			_comfort_cooldown = 2.0
			passenger_discomfort.emit(stress)

func throttle_input() -> float:
	return _throttle

func brake_input() -> float:
	return _brake

func signed_speed_mps() -> float:
	return (body as CharacterBody3D).get_real_velocity().dot(-body.global_basis.z) if body is CharacterBody3D else 0.0

func is_configured() -> bool:
	return config != null and body != null and config.physical != null and config.physical.road != null

func set_controls(throttle: float, brake: float, steering: float) -> void:
	if doors_open:
		throttle = 0.0
		brake = 1.0
		steering = 0.0
	_throttle = clampf(throttle, 0.0, 1.0)
	_brake = clampf(brake, 0.0, 1.0)
	_steering = clampf(steering, -1.0, 1.0)

func vehicle_transform() -> Transform3D:
	return body.global_transform if is_instance_valid(body) else global_transform

func steering_input() -> float:
	return _steering

func display_transform() -> Transform3D:
	return body.get_global_transform_interpolated() if is_instance_valid(body) else global_transform

func inclination_degrees() -> float:
	return rad_to_deg(acos(clampf(vehicle_transform().basis.y.normalized().dot(Vector3.UP),-1.0,1.0)))

func speed_kmh() -> float:
	return _speed_kmh

func reset_to(spawn: Transform3D) -> void:
	if is_instance_valid(body):
		body.global_transform = spawn
		body.reset_physics_interpolation()
	longitudinal_accel_mps2 = 0.0
	lateral_accel_mps2 = 0.0
	tyre_demand_ratio = 0.0
	tyre_applied_ratio = 0.0
	tyre_sound_grounded = false
	tyre_local_velocity = Vector3.ZERO
	cargo.reset()
	comfort_score = 100.0
	_comfort_cooldown = 0.0
	doors_open = false
	road_state.reset_transient()
	curb_steps = 0
	last_curb_rise_m = 0.0
	current_grade = 0.0
	powertrain.configure(config.physical)
	set_tyre_condition(config.physical.initial_pressure_bar, config.physical.initial_wear)
	centre_of_mass_m = VehicleDynamics.centre(config.physical, config.empty_mass_kg, config.bunch_mass_kg, cargo.occupied_slots(), Vector3.ZERO, config.load_positions_m)
	_condition_percent = 100.0
	condition_changed.emit(_condition_percent)
	set_controls(0.0, 0.0, 0.0)
	_speed_kmh = 0.0
	speed_changed.emit(0.0)

func _publish_speed(mps: float) -> void:
	var kmh: float = maxf(0.0, mps * MPS_TO_KMH)
	if absf(kmh - _speed_kmh) >= SPEED_SIGNAL_EPSILON or (is_zero_approx(kmh) and not is_zero_approx(_speed_kmh)):
		_speed_kmh = kmh
		speed_changed.emit(kmh)
