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
var _dirt: bool = false

func is_configured() -> bool:
	return super.is_configured() and body is CharacterBody3D

func _ready() -> void:
	_chassis = body as CharacterBody3D
	if is_configured():
		powertrain.configure(config.physical)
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
	_dirt = false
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
	if grounded:
		_dirt = _ground_is_dirt()
	_grip = VehicleDynamics.grip(p, _dirt, road_wetness, tyre_pressure_bar, tyre_wear)
	var desired_shift := Vector3(-lateral_accel_mps2, 0, longitudinal_accel_mps2) / 9.81 * p.cargo_shift_m
	_cargo_shift = _cargo_shift.lerp(desired_shift.limit_length(p.cargo_shift_m), 1.0 - exp(-5.0 * delta))
	centre_of_mass_m = VehicleDynamics.centre(p, config.empty_mass_kg, config.bunch_mass_kg, cargo.occupied_slots(), _cargo_shift)
	_air_accel = VehicleDynamics.aerodynamic_accel(p, _chassis.global_basis.inverse() * (wind_mps - previous), mass_kg())
	powertrain.advance(_speed, _brake if _speed < -0.10 else _throttle, delta)
	var response: float = config.steering_response * VehicleDynamics.yaw_response(p, config.empty_mass_kg, cargo_mass_kg(), centre_of_mass_m)
	_wheel = lerpf(_wheel, _steering, 1.0 - exp(-response * delta))
	if grounded:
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
	else:
		_chassis.velocity.y = clampf(_chassis.velocity.y - config.gravity_mps2 * delta, -MAX_GRAVITY_FALL_MPS, 0.0)
	_chassis.velocity.x = horizontal.x
	_chassis.velocity.z = horizontal.z
	_chassis.move_and_slide()
	var actual: Vector3 = _chassis.get_real_velocity().slide(Vector3.UP)
	var impact: float = _blocking_speed(horizontal)
	var wall: bool = impact > 0.0
	tyre_sound_grounded = grounded and _chassis.is_on_floor() and not wall
	tyre_local_velocity = _chassis.global_basis.inverse() * actual
	if wall:
		# Use the remaining slide velocity, not the pre-contact displacement.
		_speed = clampf(_chassis.velocity.dot(forward), -config.max_reverse_kmh / MPS_TO_KMH, config.max_forward_kmh / MPS_TO_KMH)
		if not _touching_wall and impact > CONTACT_EPSILON_MPS:
			_record_impact(impact)
			contact_observed.emit(impact)
			contact_sound_observed.emit(_sound_contact_id, _sound_contact_point, _sound_contact_normal, impact, _sound_contact_tangent)
	longitudinal_accel_mps2 = clampf((_speed - previous_speed) / delta, -14.0, 14.0)
	# Measure the tyre force before collision resolution. Road facet seams
	# and the impulse already handled as an impact must not dislodge cargo.
	lateral_accel_mps2 = (horizontal - previous).dot(right) / delta if grounded and not wall else 0.0
	cargo.advance(delta, config, lateral_accel_mps2, impact if not _touching_wall else 0.0)
	_touching_wall = wall
	if grounded:
		tyre_wear = minf(1.0, tyre_wear + actual.length() * delta / 1000.0 * p.wear_per_km * (1.0 + maxf(0.0, tyre_demand_ratio - 1.0)))
	_publish_speed(actual.length())

func _integrate_speed(delta: float, ratio: float) -> void:
	var p: VehiclePhysicalProfile = config.physical
	var front_load: float = VehicleDynamics.front_load_fraction(p, centre_of_mass_m, -config.braking_mps2 * ratio)
	var brake_force: float = VehicleDynamics.brake_accel(p, config.braking_mps2 * ratio, _grip.x, front_load)
	if _brake > 0.0:
		if _speed > 0.0:
			_speed = move_toward(_speed, 0.0, brake_force * _brake * delta)
			_reverse_wait = config.reverse_delay_s
		elif _reverse_wait > 0.0:
			_reverse_wait = maxf(0.0, _reverse_wait - delta)
		else:
			var reverse: float = -minf(config.max_reverse_kmh / MPS_TO_KMH, p.speed_limit_mps(-1)) * _brake
			var traction: float = VehicleDynamics.drive_accel(p, powertrain.rpm, -1, mass_kg(), _grip.x, front_load)
			_speed = move_toward(_speed, reverse, minf(config.reverse_acceleration_mps2 * ratio, traction) * engine_condition_factor() * delta)
		return
	_reverse_wait = 0.0
	if _throttle <= 0.0:
		var retarding: float = VehicleDynamics.engine_drag(p, powertrain.rpm, powertrain.gear, mass_kg())
		var resistance: float = maxf(0.0, _air_accel.z * signf(_speed))
		_speed = move_toward(_speed, 0.0, (config.coast_mps2 * ratio + retarding + resistance) * delta)
	elif _speed < 0.0:
		_speed = move_toward(_speed, 0.0, brake_force * _throttle * delta)
	else:
		var top: float = minf(config.max_forward_kmh / MPS_TO_KMH, p.speed_limit_mps(maxi(1, p.forward_ratios.size())))
		var goal: float = top * _throttle
		var grade: float = _chassis.get_floor_normal().dot(_chassis.global_basis.z)
		var engine: float = config.acceleration_mps2 * ratio * engine_condition_factor() * (1.0 - 0.30 * _speed / top)
		var drive_load: float = VehicleDynamics.front_load_fraction(p, centre_of_mass_m, engine)
		var available: float = VehicleDynamics.drive_accel(p, powertrain.rpm, powertrain.gear, mass_kg(), _grip.x, drive_load) * engine_condition_factor()
		var rate: float = maxf(0.5, minf(engine, available) - 3.0 * grade - _air_accel.z) if goal > _speed else config.coast_mps2 * ratio
		_speed = move_toward(_speed, goal, rate * delta)

func _steer(delta: float, ratio: float) -> void:
	var speed: float = absf(_speed)
	var relative: float = clampf(speed * MPS_TO_KMH / config.max_forward_kmh, 0.0, 1.0)
	var authority: float = minf(1.0, speed / config.steering_reference_mps)
	authority *= lerpf(1.0, config.high_speed_steering_factor, relative)
	var request: float = _wheel * authority * deg_to_rad(config.steering_degrees_per_second)
	# The front tyres saturate first. At full lock the turning radius
	# increases with speed and load, but parking manoeuvres stay agile.
	var lateral_grip: float = _grip.y * lerpf(1.0, 0.78, _brake)
	var max_rate: float = config.lateral_limit_mps2 * ratio * lateral_grip / maxf(speed, 0.1)
	var geometric_rate: float = speed / config.physical.steering_radius_m()
	request = clampf(request, -geometric_rate, geometric_rate)
	var rate: float = clampf(request, -max_rate, max_rate)
	tyre_demand_ratio = absf(request) / maxf(max_rate, 0.001)
	tyre_applied_ratio = absf(rate) / maxf(max_rate, 0.001)
	_chassis.rotate_y(-rate * signf(_speed) * delta)

## Contact evidence from the existing collider layers: road wins at seams.
func _ground_is_dirt() -> bool:
	var terrain: bool = false
	for i: int in range(_chassis.get_slide_collision_count()):
		var contact: KinematicCollision3D = _chassis.get_slide_collision(i)
		for j: int in range(contact.get_collision_count()):
			if contact.get_normal(j).y < cos(_chassis.floor_max_angle):
				continue
			var collider := contact.get_collider(j) as CollisionObject3D
			if collider == null:
				continue
			if collider.collision_layer & WorldLayers.ROAD:
				return false
			terrain = terrain or bool(collider.collision_layer & WorldLayers.TERRAIN)
	return terrain

func inclination_degrees() -> float:
	if _chassis != null and _chassis.is_on_floor():
		return rad_to_deg(acos(clampf(_chassis.get_floor_normal().dot(Vector3.UP), -1.0, 1.0)))
	return super.inclination_degrees()

func _blocking_speed(horizontal: Vector3) -> float:
	var floor_limit: float = cos(_chassis.floor_max_angle)
	var strongest: float = 0.0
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
				_sound_contact_point = _chassis.to_local(contact.get_position(j))
				_sound_contact_normal = _chassis.global_basis.inverse() * normal
				_sound_contact_tangent = horizontal.slide(normal).length()
	return strongest
