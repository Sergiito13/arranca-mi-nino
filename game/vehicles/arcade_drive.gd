extends VehicleDrive

const MAX_GRAVITY_FALL_MPS: float = 30.0
const CONTACT_EPSILON_MPS: float = 0.15

var _chassis: CharacterBody3D
var _speed: float = 0.0
var _wheel: float = 0.0
var _reverse_wait: float = 0.0
var _touching_wall: bool = false
var _sound_contact_point: Vector3
var _sound_contact_normal: Vector3
var _sound_contact_id: int
var _sound_contact_tangent: float
var _grip := Vector2.ONE
var _air_accel := Vector3.ZERO
var _cargo_shift := Vector3.ZERO
var _grade_sine: float = 0.0
var _applied_brake: float = 0.0
var _crest_blocked: bool = false
var _crest_tick: int = 0
var _step_collider: Object
var _curb_probe := PhysicsRayQueryParameters3D.new()
var _curb_contact_id: int = 0
var _rolling_back: bool = false
var _hill_hold: float = 0.0

func is_configured() -> bool:
	return super.is_configured() and body is CharacterBody3D

func _ready() -> void:
	_chassis = body as CharacterBody3D
	if is_configured():
		powertrain.configure(config.physical)
		cargo.configure(config.load_capacity_units, config.default_load_units)
		set_tyre_condition(config.physical.initial_pressure_bar, config.physical.initial_wear)
	set_physics_process(is_configured())

func reset_to(spawn: Transform3D) -> void:
	super.reset_to(spawn)
	_speed = 0.0
	_wheel = 0.0
	_reverse_wait = 0.0
	_touching_wall = false
	_cargo_shift = Vector3.ZERO
	_grip = Vector2.ONE
	_crest_blocked = false
	_crest_tick = 0
	_grade_sine = 0.0
	_curb_contact_id = 0
	_rolling_back = false
	_hill_hold = 0.0
	if _chassis != null:
		_chassis.velocity = Vector3.ZERO

func steering_input() -> float:
	return _wheel

func _physics_process(delta: float) -> void:
	var grounded: bool = _chassis.is_on_floor()
	var mass_ratio: float = config.empty_mass_kg / mass_kg()
	var previous_speed: float = _speed
	var previous: Vector3 = _chassis.velocity.slide(Vector3.UP)
	var p: VehiclePhysicalProfile = config.physical
	var road: VehicleRoadProfile = p.road
	if grounded:
		last_surface = _ground_surface() if surface_override == VehicleRoadProfile.Surface.AUTO else surface_override
		_grade_sine = clampf(_chassis.get_floor_normal().dot(_chassis.global_basis.z), -0.85, 0.85)
		current_grade = _grade_sine / sqrt(1.0 - _grade_sine * _grade_sine)
		_crest_tick = (_crest_tick + 1) % 6
		if _crest_tick == 0:
			_crest_blocked = absf(_speed) > 0.5 and VehicleTerrain.crest_under_body(_chassis, p, road, _speed < 0.0)
	var wet: float = maxf(road_wetness, 1.0 if standing_water_m >= road.aquaplaning_depth_m else 0.0)
	_grip = road_state.grip(road, p, last_surface, wet, standing_water_m, absf(_speed) * MPS_TO_KMH, tyre_pressure_bar, tyre_wear)
	_applied_brake = 0.0
	var desired_shift := Vector3(-lateral_accel_mps2, 0, longitudinal_accel_mps2) / 9.81 * p.cargo_shift_m
	_cargo_shift = _cargo_shift.lerp(desired_shift.limit_length(p.cargo_shift_m), 1.0 - exp(-5.0 * delta))
	centre_of_mass_m = VehicleDynamics.centre(p, config.empty_mass_kg, config.bunch_mass_kg, cargo.occupied_slots(), _cargo_shift + Vector3.RIGHT * road_state.load_drift_m, config.load_positions_m)
	_air_accel = VehicleDynamics.aerodynamic_accel(p, _chassis.global_basis.inverse() * (road_state.gust(road, wind_mps, wind_gust_mps) - previous), mass_kg())
	powertrain.advance(_speed, _brake if _speed < -0.10 else _throttle, delta)
	engine_telemetry_changed.emit(powertrain.rpm, powertrain.gear)
	var response: float = config.steering_response * VehicleDynamics.yaw_response(p, config.empty_mass_kg, cargo_mass_kg(), centre_of_mass_m)
	_wheel = lerpf(_wheel, _steering, 1.0 - exp(-response * delta))
	if grounded:
		if doors_open:
			_speed = move_toward(_speed, 0.0, 9.0 * delta)
			_wheel = 0.0
		elif road_state.rollover_side != 0.0:
			_speed = move_toward(_speed, 0.0, 8.0 * delta)
			_wheel = 0.0
		else:
			_integrate_speed(delta, mass_ratio)
			_steer(delta, mass_ratio)
	var forward: Vector3 = -_chassis.global_basis.z
	var right: Vector3 = _chassis.global_basis.x
	# Carry lateral momentum through each heading change. Grip only damps
	# the sideways component, so the brakes control the stopping distance.
	var horizontal: Vector3 = previous
	if grounded:
		var slip: float = previous.dot(right) * exp(-config.grip_per_second * mass_ratio * _grip.y * delta)
		# Stationary tyres hold the truck; rolling tyres can be displaced by crosswind.
		if absf(_speed) > 0.3:
			slip += _air_accel.x * delta
		horizontal = forward * _speed + right * slip
		_chassis.velocity.y = 0.0
		# On a sustained steep descent, follow the measured floor tangent.
		# The small downward bias is collision-resolved, not a position warp.
		if _grade_sine < -0.07:
			var floor_normal: Vector3 = _chassis.get_floor_normal()
			_chassis.velocity.y = minf(0.0, -floor_normal.dot(horizontal) / maxf(floor_normal.y, 0.1) - 0.08)
	else:
		_chassis.velocity.y = clampf(_chassis.velocity.y - config.gravity_mps2 * delta, -MAX_GRAVITY_FALL_MPS, 0.0)
	if grounded and road_state.rollover_side == 0.0:
		var curb: Dictionary = VehicleTerrain.curb_ahead(_chassis, horizontal * delta, p, _curb_probe)
		if curb.is_empty():
			_curb_contact_id = 0
		else:
			var curb_id: int = curb.id
			var height: float = curb.height
			var approach_kmh: float = absf(_speed) * MPS_TO_KMH
			if height > road.curb_height_m + 0.008 or approach_kmh > road.curb_safe_kmh:
				if approach_kmh > road.curb_safe_kmh and _curb_contact_id != curb_id:
					var shock: float = maxf(0.0, absf(_speed) - road.curb_safe_kmh / MPS_TO_KMH) * 2.0
					road_state.record_damage(road, VehicleRoadState.Zone.UNDERBODY, shock * 2.0)
					_apply_damage(shock * 2.0)
					road_state.puncture(road, 0 if _wheel <= 0.0 else 1, absf(_speed))
				_speed = 0.0
				horizontal = Vector3.ZERO
			elif _curb_contact_id != curb_id:
				last_curb_rise_m = height
				curb_steps += 1
			_curb_contact_id = curb_id
	_chassis.velocity.x = horizontal.x
	_chassis.velocity.z = horizontal.z
	_chassis.move_and_slide()
	# Reuse the existing bounded floor snap on a downhill contact transition.
	# A genuine drop beyond floor_snap_length is still airborne.
	if grounded and not _chassis.is_on_floor():
		_chassis.apply_floor_snap()
	var actual: Vector3 = _chassis.get_real_velocity().slide(Vector3.UP)
	var impact: float = _blocking_speed(horizontal)
	var wall: bool = impact > 0.0
	# Only probe obstacles with an actual blocking curb contact; no extra sweeps on normal road.
	if wall and grounded and road_state.rollover_side == 0.0 and VehicleTerrain.is_step(_step_collider):
		var step: float = VehicleTerrain.step_rise(_chassis, horizontal * delta, road, absf(_speed) * MPS_TO_KMH)
		if step > 0.0:
			_chassis.global_position += horizontal * delta + Vector3.UP * step
			last_curb_rise_m = step
			if _curb_contact_id == 0:
				curb_steps += 1
			wall = false
			impact = 0.0
		elif step < 0.0 and not _touching_wall:
			var shock: float = maxf(0.0, absf(_speed) - road.curb_safe_kmh / MPS_TO_KMH) * 2.0
			road_state.record_damage(road, VehicleRoadState.Zone.UNDERBODY, shock * 2.0)
			_apply_damage(shock * 2.0)
			road_state.puncture(road, 0 if _wheel <= 0.0 else 1, absf(_speed))
	tyre_sound_grounded = grounded and _chassis.is_on_floor() and not wall
	tyre_local_velocity = _chassis.global_basis.inverse() * actual
	if wall:
		# Use the remaining slide velocity, not the pre-contact displacement.
		_speed = clampf(_chassis.velocity.dot(forward), -config.max_reverse_kmh / MPS_TO_KMH, config.max_forward_kmh / MPS_TO_KMH)
		if not _touching_wall and impact > CONTACT_EPSILON_MPS:
			_record_impact(impact)
			var zone: int = VehicleRoadState.zone(_sound_contact_point, _sound_contact_normal, p.clearance_m)
			road_state.record_damage(road, zone, maxf(0.0, impact - config.damage_threshold_mps) * config.damage_percent_per_mps)
			if zone == VehicleRoadState.Zone.UNDERBODY or (zone == VehicleRoadState.Zone.SIDE and _sound_contact_point.y < p.clearance_m):
				var wheel: int = int(_sound_contact_point.x >= 0.0) + (2 if _sound_contact_point.z > 0.0 else 0)
				road_state.puncture(road, wheel, impact)
			contact_observed.emit(impact)
			contact_sound_observed.emit(_sound_contact_id, _sound_contact_point, _sound_contact_normal, impact, _sound_contact_tangent)
	longitudinal_accel_mps2 = clampf((_speed - previous_speed) / delta, -14.0, 14.0)
	# Measure the tyre force before collision resolution. Road facet seams
	# and the impulse already handled as an impact must not dislodge cargo.
	lateral_accel_mps2 = (horizontal - previous).dot(right) / delta if grounded and not wall else 0.0
	cargo.advance(delta, config, lateral_accel_mps2 * (1.0 + road_state.zone_damage[VehicleRoadState.Zone.BED] / 200.0), impact if not _touching_wall else 0.0)
	_touching_wall = wall
	advance_comfort(delta)
	var roll_before: float = road_state.rollover_side
	if grounded:
		var local_normal: Vector3 = _chassis.global_basis.inverse() * _chassis.get_floor_normal()
		road_state.advance_load(road, delta, lateral_accel_mps2, rad_to_deg(atan2(-local_normal.x, local_normal.y)), centre_of_mass_m.y, cargo.count() > 0, 0.94 if config.vehicle_id == &"dyna" else p.empty_centre_m.y)
	if roll_before == 0.0 and road_state.rollover_side != 0.0:
		road_state.record_damage(road, VehicleRoadState.Zone.UNDERBODY, 25.0)
		_apply_damage(25.0)
		cargo.advance(delta, config, lateral_accel_mps2, config.impact_threshold_mps + 4.0)
	road_state.advance_thermal(road, delta, mass_kg(), config.empty_mass_kg, absf(_speed), _applied_brake, _throttle, current_grade, powertrain.load_fraction())
	if grounded:
		tyre_wear = minf(1.0, tyre_wear + actual.length() * delta / 1000.0 * p.wear_per_km * (1.0 + maxf(0.0, tyre_demand_ratio - 1.0)))
	_publish_speed(actual.length())

func _integrate_speed(delta: float, ratio: float) -> void:
	var p: VehiclePhysicalProfile = config.physical
	var front_load: float = VehicleDynamics.front_load_fraction(p, centre_of_mass_m, -config.braking_mps2 * ratio)
	var road: VehicleRoadProfile = p.road
	var brake_force: float = VehicleDynamics.brake_accel(p, config.braking_mps2 * ratio, _grip.x, front_load) * road_state.brake_factor(road)
	if road_state.trailer_braked:
		brake_force += config.braking_mps2 * road_state.trailer_kg / mass_kg() * 0.55 * _grip.x * road_state.brake_factor(road)
	var slope_pull: float = (9.81 if _grade_sine < -0.07 else 3.0) * _grade_sine
	if p.hill_hold_s > 0.0:
		if _brake > 0.0 and absf(_speed) < 0.35 and current_grade > road.rollback_grade:
			_hill_hold = p.hill_hold_s
		elif _throttle > 0.0:
			_hill_hold = 0.0
		elif _hill_hold > 0.0:
			_hill_hold = maxf(0.0, _hill_hold - delta)
			_speed = 0.0
			return
	var fill: float = clampf((cargo_mass_kg() + road_state.trailer_kg) / maxf(cargo_capacity_kg(), 1.0), 0.0, 1.0)
	if _brake <= 0.0 and _throttle > 0.0 and current_grade > 0.0 and not road_state.slope_allowed(road, current_grade, false, fill):
		_rolling_back = true
		_speed = road_state.rollback_velocity(road, current_grade, _speed, delta, true)
		return
	if _brake > 0.0:
		if _rolling_back and current_grade > road.rollback_grade:
			_applied_brake = brake_force * _brake
			_speed = move_toward(_speed, 0.0, maxf(0.0, _applied_brake - slope_pull) * delta)
			_reverse_wait = config.reverse_delay_s
			return
		if _speed > 0.0:
			_applied_brake = brake_force * _brake
			_speed = VehicleRoadState.braking_speed(_speed, _applied_brake, slope_pull, delta, road_state.limit_kmh(road, config.max_forward_kmh) / MPS_TO_KMH)
			_reverse_wait = config.reverse_delay_s
		elif _reverse_wait > 0.0:
			_reverse_wait = maxf(0.0, _reverse_wait - delta)
		else:
			var reverse: float = -minf(road_state.limit_kmh(road, config.max_reverse_kmh) / MPS_TO_KMH, p.speed_limit_mps(-1)) * _brake
			if current_grade < 0.0 and not road_state.slope_allowed(road, current_grade, true, fill):
				reverse = 0.0
			var traction: float = VehicleDynamics.drive_accel(p, powertrain.rpm, -1, mass_kg(), _grip.x, front_load)
			_speed = move_toward(_speed, reverse, minf(config.reverse_acceleration_mps2 * ratio, traction) * engine_condition_factor() * delta)
		return
	_reverse_wait = 0.0
	if _throttle <= 0.0:
		var retarding: float = VehicleDynamics.engine_drag(p, powertrain.rpm, powertrain.gear, mass_kg())
		var resistance: float = maxf(0.0, _air_accel.z * signf(_speed))
		if current_grade < -0.07 and _speed >= 0.0:
			# Downhill coasting uses gravity, engine drag and rolling resistance.
			var downhill: float = -9.81 * _grade_sine - retarding - resistance - 0.4
			_speed = clampf(_speed + downhill * delta, 0.0, road_state.limit_kmh(road, config.max_forward_kmh) / MPS_TO_KMH)
		elif _speed < 0.35 and current_grade > road.rollback_grade:
			_rolling_back = true
			_speed = road_state.rollback_velocity(road, current_grade, _speed, delta)
		else:
			_speed = move_toward(_speed, 0.0, maxf(0.0, config.coast_mps2 * ratio + retarding + resistance + slope_pull * signf(_speed)) * delta)
	elif _speed < 0.0:
		_speed = move_toward(_speed, 0.0, brake_force * _throttle * delta)
		if _speed == 0.0:
			_rolling_back = false
	else:
		_rolling_back = false
		var top: float = maxf(0.1, minf(road_state.limit_kmh(road, config.max_forward_kmh) / MPS_TO_KMH, p.speed_limit_mps(maxi(1, powertrain.gear) if p.manual_sequential else maxi(1, p.forward_ratios.size()))))
		if _crest_blocked:
			top = minf(top, road.curb_safe_kmh / MPS_TO_KMH)
		var goal: float = top * _throttle * road_state.wade_factor(road, standing_water_m)
		var grade: float = _grade_sine
		var engine: float = config.acceleration_mps2 * ratio * engine_condition_factor() * (1.0 - 0.30 * _speed / top)
		var drive_load: float = VehicleDynamics.front_load_fraction(p, centre_of_mass_m, engine)
		var available: float = VehicleDynamics.drive_accel(p, powertrain.rpm, powertrain.gear, mass_kg(), _grip.x, drive_load) * engine_condition_factor()
		var towing_drag: float = road_state.tow_resistance(road, config.empty_mass_kg)
		var rate: float = maxf(0.0, minf(engine, available) - 3.0 * grade - _air_accel.z - towing_drag) if goal > _speed else config.coast_mps2 * ratio
		_speed = move_toward(_speed, goal, rate * delta)

func _steer(delta: float, ratio: float) -> void:
	var speed: float = absf(_speed)
	var relative: float = clampf(speed * MPS_TO_KMH / config.max_forward_kmh, 0.0, 1.0)
	var authority: float = minf(1.0, speed / config.steering_reference_mps)
	authority *= lerpf(1.0, config.high_speed_steering_factor, relative)
	var request: float = _wheel * authority * deg_to_rad(config.steering_degrees_per_second)
	request *= 1.0 - config.physical.stability_assist * relative * 0.15
	# The front tyres saturate first. At full lock the turning radius
	# increases with speed and load, but parking manoeuvres stay agile.
	var lateral_grip: float = _grip.y * lerpf(1.0, 0.78, _brake)
	var max_rate: float = config.lateral_limit_mps2 * ratio * lateral_grip / maxf(speed, 0.1)
	var geometric_rate: float = speed / config.physical.steering_radius_m()
	request = clampf(request, -geometric_rate, geometric_rate)
	var rate: float = clampf(request, -max_rate, max_rate)
	# A rear-driven rally profile allows a bounded amount of power oversteer.
	if config.physical.oversteer_gain > 0.0 and _throttle > 0.5 and speed > 5.0:
		rate += signf(request) * minf(absf(request), max_rate) * config.physical.oversteer_gain * _throttle * clampf(1.0 - _grip.y / 2.0, 0.0, 1.0)
	tyre_demand_ratio = absf(request) / maxf(max_rate, 0.001)
	tyre_applied_ratio = absf(rate) / maxf(max_rate, 0.001)
	_chassis.rotate_y(-rate * signf(_speed) * delta)

## Contact evidence from the existing collider layers: road wins at seams.
func _ground_surface() -> int:
	var surface: int = VehicleRoadProfile.Surface.AUTO
	for i: int in range(_chassis.get_slide_collision_count()):
		var contact: KinematicCollision3D = _chassis.get_slide_collision(i)
		for j: int in range(contact.get_collision_count()):
			if contact.get_normal(j).y < cos(_chassis.floor_max_angle):
				continue
			var collider := contact.get_collider(j) as CollisionObject3D
			if collider == null:
				continue
			var detected: int = VehicleTerrain.contact_surface(collider)
			if detected >= VehicleRoadProfile.Surface.GRAVEL:
				return detected
			if detected == VehicleRoadProfile.Surface.ASPHALT:
				surface = detected
			elif surface == VehicleRoadProfile.Surface.AUTO:
				surface = detected
	return VehicleRoadProfile.Surface.ASPHALT if surface == VehicleRoadProfile.Surface.AUTO else surface

func inclination_degrees() -> float:
	if _chassis != null and _chassis.is_on_floor():
		return rad_to_deg(acos(clampf(_chassis.get_floor_normal().dot(Vector3.UP), -1.0, 1.0)))
	return super.inclination_degrees()

func _blocking_speed(horizontal: Vector3) -> float:
	var floor_limit: float = cos(_chassis.floor_max_angle)
	var strongest: float = 0.0
	_step_collider = null
	for i: int in range(_chassis.get_slide_collision_count()):
		var contact: KinematicCollision3D = _chassis.get_slide_collision(i)
		for j: int in range(contact.get_collision_count()):
			var normal: Vector3 = contact.get_normal(j)
			if normal.y >= floor_limit:
				continue
			# Only the component into a wall counts. A fast scrape along it
			# cannot be scored like a head-on impact.
			var incoming := -normal.dot(horizontal)
			if incoming > strongest:
				strongest = incoming
				_sound_contact_id = contact.get_collider_id(j)
				_step_collider = contact.get_collider(j)
				_sound_contact_point = _chassis.to_local(contact.get_position(j))
				_sound_contact_normal = _chassis.global_basis.inverse() * normal
				_sound_contact_tangent = horizontal.slide(normal).length()
	return strongest
