extends "res://game/vehicles/vehicle_transmission.gd"
## Bus-only longitudinal model. Positive speed is forward and positive
## grade is uphill. The chassis owns contacts and all changes of pose.
const G: float = 9.81

var service_brake_mps2: float = 0.0
var engine_brake_mps2: float = 0.0
var retarder_mps2: float = 0.0
var drive_force_n: float = 0.0
var shift_remaining_s: float = 0.0
var _pending_gear: int = 1
var _reverse_time_s: float = 0.0
var _reverse: bool = false
var _pedal: float = 0.0

func reset() -> void:
	super.reset()
	_pending_gear = 1
	shift_remaining_s = 0.0
	_reverse_time_s = 0.0
	_reverse = false
	_pedal = 0.0
	_clear_forces()

func _clear_forces() -> void:
	service_brake_mps2 = 0.0
	engine_brake_mps2 = 0.0
	retarder_mps2 = 0.0
	drive_force_n = 0.0

func step(bus: VehicleDrive, speed: float, grip: float, air_drag: float, dt: float, grounded: bool) -> float:
	var cfg := bus.config as TilpConfig
	var state: VehicleRoadState = bus.road_state
	var road: VehicleRoadProfile = profile.road
	var locked: bool = bus.doors_open or state.rollover_side != 0.0
	var brake: float = 1.0 if locked else bus.brake_input()
	var throttle: float = bus.throttle_input() if brake <= 0.0 else 0.0
	_clear_forces()
	# The shared brake pedal requests reverse only after a stationary dwell.
	# Holding it on a steep uphill must arrest rollback without selecting R.
	if locked or (speed >= 0.0 and brake == 0.0):
		_reverse = false
	if grounded and not locked and brake > 0.0 and is_zero_approx(speed) and bus.current_grade <= road.rollback_grade:
		_reverse_time_s += dt
		_reverse = _reverse_time_s > cfg.reverse_delay_s + 0.000001
	else:
		_reverse_time_s = 0.0
	if _reverse:
		throttle = brake
		brake = bus.throttle_input()
		if brake > 0.0:
			throttle = 0.0
	_pedal = move_toward(_pedal, throttle, dt * (2.5 if throttle > _pedal else 8.0))
	if brake > 0.0:
		_pedal = 0.0
	var normal_g: float = G / sqrt(1.0 + bus.current_grade * bus.current_grade)
	var grade_pull: float = normal_g * bus.current_grade
	var roll: float = cfg.rolling_coefficient * normal_g
	var result: float = speed
	var resistance: float = grade_pull + air_drag
	var coupling: float = _gearbox(cfg, bus.mass_kg(), absf(speed), resistance + roll, dt)
	if grounded:
		result = _integrate(bus, cfg, speed, grip * normal_g, resistance, roll, brake, coupling, dt)
		if locked and is_zero_approx(speed):
			result = 0.0
	var average_speed: float = 0.5 * (absf(speed) + absf(result))
	state.advance_thermal(road, dt, bus.mass_kg(), cfg.empty_mass_kg, average_speed,
			service_brake_mps2, _pedal, bus.current_grade if grounded else 0.0, load_fraction())
	bus.engine_telemetry_changed.emit(rpm, gear)
	return result

## Engine torque at the contact patch, before the tyre limit.
func _tractive_force(cfg: TilpConfig, engine_rpm: float, selected: int) -> float:
	var power_cap: float = cfg.rated_power_kw * 60000.0 / (TAU * maxf(engine_rpm, profile.idle_rpm))
	var torque: float = minf(profile.torque_nm(engine_rpm), power_cap)
	var ratio: float = profile.ratio_for_gear(selected) * profile.final_drive
	return torque * ratio * profile.transmission_efficiency / profile.rolling_radius_m

func _gearbox(cfg: TilpConfig, mass: float, speed: float, resistance: float, dt: float) -> float:
	_shift_wait = maxf(0.0, _shift_wait - dt)
	if _reverse or gear < 0 or speed < 0.25:
		gear = -1 if _reverse else 1
		_pending_gear = gear
		shift_remaining_s = 0.0
	elif _shift_wait <= 0.0:
		var shaft: float = _shaft_rpm(speed, profile.ratio_for_gear(gear))
		var up: float = lerpf(profile.upshift_rpm - 180.0, profile.upshift_rpm, _pedal)
		# Overdrive engages for cruise below the 80 km/h limiter.
		if gear == profile.forward_ratios.size() - 1:
			up = minf(up, 1280.0)
		var lower: float = _shaft_rpm(speed, profile.ratio_for_gear(gear - 1))
		var bogging: bool = _pedal > 0.8 and _tractive_force(cfg, shaft, gear) < resistance * mass
		if gear > 1 and (shaft < profile.downshift_rpm or (bogging and lower < profile.upshift_rpm)):
			_pending_gear = gear - 1
		elif gear < profile.forward_ratios.size() and shaft >= up:
			var higher: float = _shaft_rpm(speed, profile.ratio_for_gear(gear + 1))
			if _tractive_force(cfg, higher, gear + 1) > resistance * mass or shaft >= profile.maximum_rpm:
				_pending_gear = gear + 1
		if _pending_gear != gear:
			shift_remaining_s = cfg.shift_time_s
			_shift_wait = cfg.shift_time_s + 0.4
	# Unload clutch, change ratio halfway, then progressively transmit torque.
	shift_remaining_s = maxf(0.0, shift_remaining_s - dt)
	var phase: float = shift_remaining_s / maxf(cfg.shift_time_s, 0.001)
	if phase <= 0.5:
		gear = _pending_gear
	var coupled: float = _shaft_rpm(speed, profile.ratio_for_gear(gear))
	var slip: float = lerpf(profile.idle_rpm, 1200.0, _pedal) if gear <= 1 else profile.idle_rpm
	var target: float = clampf(maxf(coupled, slip), profile.idle_rpm, profile.maximum_rpm)
	rpm = lerpf(rpm, target, 1.0 - exp(-6.0 * dt))
	return 1.0 - sin(PI * phase)

func _integrate(bus: VehicleDrive, cfg: TilpConfig, speed: float, adhesion: float,
		resistance: float, roll: float, brake: float, coupling: float, dt: float) -> float:
	var state: VehicleRoadState = bus.road_state
	var road: VehicleRoadProfile = profile.road
	var mass: float = bus.mass_kg()
	var ratio: float = cfg.empty_mass_kg / mass
	var grade: float = bus.current_grade
	var direction: float = -1.0 if _reverse else 1.0
	var cg: Vector3 = bus.centre_of_mass_m
	var front: float = VehicleDynamics.front_load_fraction(profile, cg, 0.0)
	front = clampf(front - (grade + bus.longitudinal_accel_mps2 / G) * cg.y / profile.wheelbase_m, 0.1, 0.9)
	var driven: float = lerpf(front, 1.0 - front, profile.rear_drive_fraction)
	var uphill: bool = grade * direction > 0.0
	# Four float32 wheel heights can straddle the inclusive grade boundary.
	var max_grade: float = state.max_grade(road, bus.cargo_percent() * 0.01)
	var can_climb: bool = not uphill or absf(grade) < max_grade or is_equal_approx(absf(grade), max_grade)
	if can_climb and _pedal > 0.0:
		var shaft: float = _shaft_rpm(absf(speed), profile.ratio_for_gear(gear))
		var governor: float = 1.0 - smoothstep(profile.maximum_rpm - 80.0, profile.maximum_rpm, shaft)
		var effort: float = _pedal * coupling * governor * bus.engine_condition_factor()
		effort *= state.wade_factor(road, bus.standing_water_m)
		var available: float = _tractive_force(cfg, maxf(shaft, rpm), gear) * effort
		# Limit net acceleration by available traction and the arcade ceiling.
		# The pedal selects torque, never a target speed.
		var ceiling: float = cfg.reverse_acceleration_mps2 if _reverse else cfg.acceleration_mps2
		var force_limit: float = mass * maxf(0.0, ceiling * ratio + roll + direction * resistance)
		drive_force_n = minf(available, minf(adhesion * driven * mass, force_limit))
	# Rollback on a failed hill start. A moving vehicle keeps its momentum.
	if grade > road.rollback_grade and speed <= 0.0 and brake <= 0.0 and not _reverse and drive_force_n == 0.0:
		return state.rollback_velocity(road, grade, speed, dt)
	var passive: float = 1.0 - smoothstep(0.0, 0.15, _pedal)
	if passive > 0.0 and not is_zero_approx(speed):
		# Lift-off activates the engine brake and then a speed-dependent
		# retarder. Both work through the rear tyres, without disc heating.
		var limit: float = passive * minf(adhesion * driven, cfg.coast_mps2 * ratio)
		var drag: float = VehicleDynamics.engine_drag(profile, rpm, gear, mass)
		engine_brake_mps2 = minf(limit, passive * coupling * drag)
		var retard: float = cfg.retarder_force_n / mass * smoothstep(0.0, 6.0, absf(speed))
		retarder_mps2 = minf(limit - engine_brake_mps2, passive * retard)
	var auxiliary: float = engine_brake_mps2 + retarder_mps2
	if brake > 0.0:
		# Blend in friction braking to the pedal demand. ABS can reallocate
		# unused axle adhesion. Only friction work goes into brake temperature.
		var requested: float = maxf(0.0, brake * cfg.braking_mps2 * ratio - auxiliary)
		requested *= state.brake_factor(road)
		var bias: float = profile.front_brake_fraction
		var front_limit: float = adhesion * front
		var rear_limit: float = maxf(0.0, adhesion * (1.0 - front) - auxiliary)
		var front_brake: float = minf(requested * bias, front_limit)
		var rear_brake: float = minf(requested * (1.0 - bias), rear_limit)
		service_brake_mps2 = front_brake + rear_brake
		if profile.arcade_abs and service_brake_mps2 < requested:
			var spare: float = front_limit + rear_limit - service_brake_mps2
			service_brake_mps2 = minf(requested, service_brake_mps2 + 0.85 * spare)
	var next: float = speed + (direction * drive_force_n / mass - resistance) * dt
	next = move_toward(next, 0.0, (auxiliary + service_brake_mps2 + roll) * dt)
	# At rest, the arcade rollback threshold also holds a gentle incline
	# while the pedal and clutch take up. Do not lose momentum mid-climb.
	if speed >= 0.0 and next < 0.0 and not _reverse and grade <= road.rollback_grade:
		next = 0.0
	var vmax: float = state.limit_kmh(road, cfg.max_forward_kmh) / 3.6
	var reverse_max: float = state.limit_kmh(road, cfg.max_reverse_kmh) / 3.6
	return clampf(next, -reverse_max, vmax)
