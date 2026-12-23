class_name VehicleDrive
extends Node3D

# Stable interface for HUD, input, camera and future mission rules.
signal speed_changed(kmh: float)
signal contact_observed(speed_mps: float)

const MPS_TO_KMH: float = 3.6
const SPEED_SIGNAL_EPSILON: float = 0.1

@export var config: VehicleConfig
@export var body: Node3D

# Physics state only. The mesh and any observers read this without touching saves or HUD.
var cargo := preload("res://game/vehicles/cargo_load.gd").new()
var longitudinal_accel_mps2: float = 0.0
var lateral_accel_mps2: float = 0.0

var _throttle: float = 0.0
var _brake: float = 0.0
var _steering: float = 0.0
var _speed_kmh: float = 0.0

func mass_kg() -> float:
	return config.empty_mass_kg + cargo.count() * config.bunch_mass_kg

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
	cargo.reset()
	set_controls(0.0, 0.0, 0.0)
	_speed_kmh = 0.0
	speed_changed.emit(0.0)

func _publish_speed(mps: float) -> void:
	var kmh: float = maxf(0.0, mps * MPS_TO_KMH)
	if absf(kmh - _speed_kmh) >= SPEED_SIGNAL_EPSILON or (is_zero_approx(kmh) and not is_zero_approx(_speed_kmh)):
		_speed_kmh = kmh
		speed_changed.emit(kmh)
