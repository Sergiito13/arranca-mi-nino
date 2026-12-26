class_name VehicleDynamics
extends RefCounted
## Pure, bounded simcade calculations. CharacterBody owns contacts and position.
const AIR_DENSITY: float = 1.225
const G: float = 9.81
const REFERENCE_INERTIA: float = 2100.0
const REFERENCE_FRONT_SPRING: float = 65000.0
const REFERENCE_REAR_SPRING: float = 78000.0

static func grip(p: VehiclePhysicalProfile, dirt: bool, wetness: float, pressure: float, wear: float) -> Vector2:
	var surface: Vector2 = p.dirt_grip if dirt else p.dry_grip.lerp(p.wet_grip, clampf(wetness, 0.0, 1.0))
	if dirt:
		surface *= lerpf(1.0, 0.82, clampf(wetness, 0.0, 1.0))
	var pressure_factor: float = clampf(1.0 - 0.35 * absf(pressure / maxf(p.nominal_pressure_bar, 0.1) - 1.0), 0.55, 1.0)
	return surface.clamp(Vector2(0.1, 0.1), Vector2(2.0, 2.0)) * pressure_factor * lerpf(1.0, 0.65, clampf(wear, 0.0, 1.0))

static func centre(p: VehiclePhysicalProfile, empty_mass: float, bunch_mass: float, occupied: PackedByteArray, shift: Vector3 = Vector3.ZERO, positions: PackedVector3Array = PackedVector3Array()) -> Vector3:
	var moment: Vector3 = p.empty_centre_m * empty_mass
	var mass: float = empty_mass
	for slot: int in range(occupied.size()):
		if not occupied[slot]:
			continue
		var placement := p.cargo_centre_m + Vector3((float(slot % 2) - 0.5) * 2.0 * p.cargo_slot_spacing_m.x, 0, (floorf(float(slot) / 2.0) - 1.0) * p.cargo_slot_spacing_m.y)
		if slot < positions.size():
			placement = positions[slot]
		moment += (placement + shift) * bunch_mass
		mass += bunch_mass
	return moment / maxf(mass, 1.0)

static func front_load_fraction(p: VehiclePhysicalProfile, cg: Vector3, acceleration: float) -> float:
	var static_front: float = 0.5 + (p.axle_midpoint_z_m - cg.z) / maxf(p.wheelbase_m, 0.3)
	# A deliberately softened transfer: avoid wheel lift in the arcade solver.
	var transfer: float = -acceleration * cg.y / (G * maxf(p.wheelbase_m, 0.3)) * 0.12
	return clampf(static_front + transfer, 0.15, 0.85)

static func drive_accel(p: VehiclePhysicalProfile, rpm: float, gear: int, mass: float, grip_long: float, front_load: float) -> float:
	var torque: float = p.torque_nm(rpm) * p.ratio_for_gear(gear) * p.final_drive * p.transmission_efficiency
	var traction: float = lerpf(front_load, 1.0 - front_load, p.rear_drive_fraction)
	traction = minf(1.0, traction + p.differential_lock * (1.0 - traction) * 0.10)
	var tyre_limit: float = G * grip_long * traction * 2.0
	return maxf(0.0, minf(torque / maxf(p.rolling_radius_m * mass, 1.0) * p.arcade_power_assist, tyre_limit))

static func brake_accel(p: VehiclePhysicalProfile, desired: float, grip_long: float, front_load: float) -> float:
	var capacity: float = desired * 1.20 * grip_long
	var front: float = desired * p.front_brake_fraction
	var rear: float = desired - front
	var delivered: float = minf(front, capacity * front_load) + minf(rear, capacity * (1.0 - front_load))
	if p.arcade_abs:
		# Arcade ABS redistributes unused capacity instead of locking an axle.
		return minf(desired, delivered + maxf(0.0, capacity - delivered) * 0.85)
	return delivered * (0.78 if delivered < desired - 0.001 else 1.0)

static func engine_drag(p: VehiclePhysicalProfile, rpm: float, gear: int, mass: float) -> float:
	return p.engine_braking_nm * clampf((rpm - p.idle_rpm) / maxf(p.maximum_rpm - p.idle_rpm, 1.0), 0.0, 1.0) * p.ratio_for_gear(gear) * p.final_drive / maxf(p.rolling_radius_m * mass, 1.0)

static func aerodynamic_accel(p: VehiclePhysicalProfile, local_air_mps: Vector3, mass: float) -> Vector3:
	return Vector3(
		0.5 * AIR_DENSITY * p.side_drag_coefficient * p.side_area_m2 * local_air_mps.x * absf(local_air_mps.x),
		0.0,
		0.5 * AIR_DENSITY * p.drag_coefficient * p.frontal_area_m2 * local_air_mps.z * absf(local_air_mps.z)
	) / maxf(mass, 1.0)

static func yaw_response(p: VehiclePhysicalProfile, empty_mass: float, cargo_mass: float, cg: Vector3) -> float:
	var loaded_inertia: float = p.yaw_inertia_kg_m2 + cargo_mass * (p.cargo_centre_m - cg).length_squared()
	return clampf(REFERENCE_INERTIA / maxf(loaded_inertia, 100.0) * (empty_mass + cargo_mass) / maxf(empty_mass, 1.0), 0.45, 1.35)

static func suspension_target(p: VehiclePhysicalProfile, cg: Vector3, longitudinal: float, lateral: float) -> Vector2:
	var stiffness: float = (REFERENCE_FRONT_SPRING + REFERENCE_REAR_SPRING) / maxf(p.front_spring_n_m + p.rear_spring_n_m, 1.0)
	var height: float = cg.y / 0.94
	return Vector2(longitudinal, lateral * p.roll_compliance) / G * stiffness * height

static func compression_m(p: VehiclePhysicalProfile, cargo_mass: float, front_fraction: float) -> float:
	var front: float = minf(p.front_travel_m, cargo_mass * G * front_fraction / maxf(p.front_spring_n_m, 1.0))
	var rear: float = minf(p.rear_travel_m, cargo_mass * G * (1.0 - front_fraction) / maxf(p.rear_spring_n_m, 1.0))
	return minf((front + rear) * 0.5, maxf(0.0, p.clearance_m - 0.04))
