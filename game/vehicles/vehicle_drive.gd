class_name VehicleDrive
extends Node3D

# Stable interface for HUD, input, camera and future mission rules.
signal speed_changed(kmh: float)
signal contact_observed(speed_mps: float)
signal contact_sound_observed(collider_id: int, point: Vector3, normal: Vector3, normal_mps: float, tangent_mps: float)
signal condition_changed(percent: float)

const MPS_TO_KMH: float = 3.6
const SPEED_SIGNAL_EPSILON: float = 0.1

@export var config: VehicleConfig
@export var body: Node3D

# Physics state only. The mesh and any observers read this without touching saves or HUD.
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")

var cargo := CargoLoad.new()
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

func mass_kg() -> float:
	return config.empty_mass_kg + cargo_mass_kg()

func cargo_mass_kg() -> float:
	return cargo.count() * config.bunch_mass_kg

func cargo_capacity_kg() -> float:
	return CargoLoad.CAPACITY * config.bunch_mass_kg

func cargo_percent() -> float:
	return 100.0 * float(cargo.count()) / float(CargoLoad.CAPACITY)

func condition_percent() -> float:
	return _condition_percent

func engine_condition_factor() -> float:
	return lerpf(config.damaged_engine_min_factor, 1.0, _condition_percent / 100.0)

# Only discrete incoming wall contacts reach here, not floor facets or sustained pushing.
func _record_impact(impact_mps: float) -> void:
	var damage: float = maxf(0.0, impact_mps - config.damage_threshold_mps) * config.damage_percent_per_mps
	var remaining: float = maxf(0.0, _condition_percent - damage)
	if not is_equal_approx(remaining, _condition_percent):
		_condition_percent = remaining
		condition_changed.emit(_condition_percent)

func throttle_input() -> float:
	return _throttle

func brake_input() -> float:
	return _brake

func signed_speed_mps() -> float:
	return (body as CharacterBody3D).get_real_velocity().dot(-body.global_basis.z) if body is CharacterBody3D else 0.0

func is_configured() -> bool:
	return config != null and body != null

func set_controls(throttle: float, brake: float, steering: float) -> void:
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
