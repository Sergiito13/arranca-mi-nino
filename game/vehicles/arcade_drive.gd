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

func is_configured() -> bool:
	return super.is_configured() and body is CharacterBody3D

func _ready() -> void:
	_chassis = body as CharacterBody3D
	set_physics_process(is_configured())

func reset_to(spawn: Transform3D) -> void:
	super.reset_to(spawn)
	_speed = 0.0
	_wheel = 0.0
	_reverse_wait = 0.0
	_touching_wall = false
	if _chassis != null:
		_chassis.velocity = Vector3.ZERO

func steering_input() -> float:
	return _wheel

func _physics_process(delta: float) -> void:
	var grounded: bool = _chassis.is_on_floor()
	var mass_ratio: float = config.empty_mass_kg / mass_kg()
	var previous_speed: float = _speed
	var previous: Vector3 = _chassis.velocity.slide(Vector3.UP)
	_wheel = lerpf(_wheel, _steering, 1.0 - exp(-config.steering_response * delta))
	if grounded:
		_integrate_speed(delta, mass_ratio)
		_steer(delta, mass_ratio)
	var forward: Vector3 = -_chassis.global_basis.z
	var right: Vector3 = _chassis.global_basis.x
	# Carry lateral momentum through each heading change. Grip only damps
	# the sideways component, so the brakes control the stopping distance.
	var horizontal: Vector3 = previous
	if grounded:
		var slip: float = previous.dot(right) * exp(-config.grip_per_second * mass_ratio * delta)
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
	_publish_speed(actual.length())

func _integrate_speed(delta: float, ratio: float) -> void:
	var brake_force: float = config.braking_mps2 * ratio
	if _brake > 0.0:
		if _speed > 0.0:
			_speed = move_toward(_speed, 0.0, brake_force * _brake * delta)
			_reverse_wait = config.reverse_delay_s
		elif _reverse_wait > 0.0:
			_reverse_wait = maxf(0.0, _reverse_wait - delta)
		else:
			var reverse: float = -config.max_reverse_kmh * _brake / MPS_TO_KMH
			_speed = move_toward(_speed, reverse, config.reverse_acceleration_mps2 * ratio * engine_condition_factor() * delta)
		return
	_reverse_wait = 0.0
	if _throttle <= 0.0:
		_speed = move_toward(_speed, 0.0, config.coast_mps2 * ratio * delta)
	elif _speed < 0.0:
		_speed = move_toward(_speed, 0.0, brake_force * _throttle * delta)
	else:
		var top: float = config.max_forward_kmh / MPS_TO_KMH
		var goal: float = top * _throttle
		var grade: float = _chassis.get_floor_normal().dot(_chassis.global_basis.z)
		var engine: float = config.acceleration_mps2 * ratio * engine_condition_factor() * (1.0 - 0.30 * _speed / top)
		var rate: float = maxf(0.5, engine - 3.0 * grade) if goal > _speed else config.coast_mps2 * ratio
		_speed = move_toward(_speed, goal, rate * delta)

func _steer(delta: float, ratio: float) -> void:
	var speed: float = absf(_speed)
	var relative: float = clampf(speed * MPS_TO_KMH / config.max_forward_kmh, 0.0, 1.0)
	var authority: float = minf(1.0, speed / config.steering_reference_mps)
	authority *= lerpf(1.0, config.high_speed_steering_factor, relative)
	var request: float = _wheel * authority * deg_to_rad(config.steering_degrees_per_second)
	# The front tyres saturate first. At full lock the turning radius
	# increases with speed and load, but parking manoeuvres stay agile.
	var max_rate: float = config.lateral_limit_mps2 * ratio / maxf(speed, 0.1)
	var rate: float = clampf(request, -max_rate, max_rate)
	tyre_demand_ratio = absf(request) / maxf(max_rate, 0.001)
	tyre_applied_ratio = absf(rate) / maxf(max_rate, 0.001)
	_chassis.rotate_y(-rate * signf(_speed) * delta)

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
