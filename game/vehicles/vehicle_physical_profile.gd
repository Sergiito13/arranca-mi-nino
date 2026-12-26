class_name VehiclePhysicalProfile
extends Resource

@export var road: VehicleRoadProfile = VehicleRoadProfile.new()
## SI units except pressure (bar); coefficients are dimensionless arcade calibration.

@export_group("Engine")
@export var torque_curve_nm := PackedVector2Array([Vector2(780, 170), Vector2(1200, 300), Vector2(3200, 300), Vector2(3400, 298)])
@export_range(300, 2000, 1) var idle_rpm: float = 780.0
@export_range(1000, 9000, 1) var maximum_rpm: float = 3400.0
@export_range(0, 700, 1) var engine_braking_nm: float = 48.0
@export_range(0.5, 1, 0.01) var accessory_power_factor: float = 1.0
@export_range(0.1, 4, 0.05) var arcade_power_assist: float = 1.65

@export_group("Transmission")
@export var forward_ratios := PackedFloat32Array([4.313, 2.330, 1.436, 1.0, 0.838])
@export_range(0.1, 12, 0.001) var reverse_ratio: float = 4.220
@export_range(0.1, 12, 0.001) var final_drive: float = 3.727
@export_range(0, 1, 0.01) var rear_drive_fraction: float = 1.0
@export_range(0.1, 1, 0.001) var rolling_radius_m: float = 0.327
@export_range(0.1, 1, 0.01) var transmission_efficiency: float = 0.90
@export_range(1000, 8000, 1) var upshift_rpm: float = 2850.0
@export_range(500, 8000, 1) var downshift_rpm: float = 1330.0
@export var manual_sequential: bool = false
@export_range(0, 1, 0.05) var differential_lock: float = 0.0
@export_range(0, 1, 0.05) var stability_assist: float = 0.0
@export_range(0, 0.35, 0.01) var oversteer_gain: float = 0.0
@export_range(0, 3, 0.1) var hill_hold_s: float = 0.0

@export_group("Tyres")
## Vector2(longitudinal, lateral), relative to proven dry arcade grip.
@export var dry_grip := Vector2(1.0, 1.0)
@export var wet_grip := Vector2(0.68, 0.64)
@export var dirt_grip := Vector2(0.78, 0.72)
@export_range(1, 12, 0.1) var nominal_pressure_bar: float = 3.5
@export_range(1, 12, 0.1) var initial_pressure_bar: float = 3.5
@export_range(0, 1, 0.01) var initial_wear: float = 0.0
@export_range(0, 0.01, 0.000001) var wear_per_km: float = 0.0002

@export_group("Body")
# Coordinates follow the scene: +Y up, +Z towards tailgate.
@export var empty_centre_m := Vector3(0, 0.83, -0.12)
@export_range(100, 60000, 1) var yaw_inertia_kg_m2: float = 2100.0
@export_range(0.05, 0.7, 0.01) var clearance_m: float = 0.35
@export_range(0.5, 15, 0.1) var frontal_area_m2: float = 3.5
@export_range(0.5, 60, 0.1) var side_area_m2: float = 5.2
@export_range(0.1, 2, 0.01) var drag_coefficient: float = 0.68
@export_range(0.1, 2, 0.01) var side_drag_coefficient: float = 1.0

@export_group("Suspension")
@export_range(10000, 750000, 1000) var front_spring_n_m: float = 65000.0
@export_range(10000, 750000, 1000) var rear_spring_n_m: float = 78000.0
@export_range(0.01, 0.4, 0.005) var front_travel_m: float = 0.095
@export_range(0.01, 0.4, 0.005) var rear_travel_m: float = 0.095
@export_range(0.1, 3, 0.05) var roll_compliance: float = 1.0

@export_group("Braking")
@export_range(0.1, 0.9, 0.01) var front_brake_fraction: float = 0.64
@export var arcade_abs: bool = true

@export_group("Cargo")
@export var cargo_centre_m := Vector3(0, 1.65, 0.72)
@export var cargo_slot_spacing_m := Vector2(0.40, 0.42)
@export_range(0, 0.35, 0.01) var cargo_shift_m: float = 0.10

@export_group("Steering")
@export_range(0.3, 8, 0.01) var wheelbase_m: float = 1.43
@export var axle_midpoint_z_m: float = 0.095
@export_range(1, 20, 0.1) var minimum_turn_radius_m: float = 2.8
@export_range(5, 65, 0.5) var max_wheel_angle_degrees: float = 28.0

func torque_nm(rpm: float) -> float:
	if torque_curve_nm.is_empty():
		return 0.0
	if rpm <= torque_curve_nm[0].x:
		return maxf(0.0, torque_curve_nm[0].y)
	for i: int in range(1, torque_curve_nm.size()):
		var low: Vector2 = torque_curve_nm[i - 1]
		var high: Vector2 = torque_curve_nm[i]
		if rpm <= high.x:
			return maxf(0.0, lerpf(low.y, high.y, clampf((rpm - low.x) / maxf(high.x - low.x, 1.0), 0.0, 1.0)))
	return maxf(0.0, torque_curve_nm[-1].y)

func ratio_for_gear(gear: int) -> float:
	if gear < 0:
		return reverse_ratio
	if forward_ratios.is_empty():
		return 1.0
	return maxf(0.01, forward_ratios[clampi(gear - 1, 0, forward_ratios.size() - 1)])

func speed_limit_mps(gear: int) -> float:
	return maximum_rpm * TAU * rolling_radius_m / (60.0 * maxf(ratio_for_gear(gear) * final_drive, 0.01))

func steering_radius_m() -> float:
	return maxf(minimum_turn_radius_m, wheelbase_m / tan(deg_to_rad(max_wheel_angle_degrees)))
