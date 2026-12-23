extends VehicleDrive

const STOP_EPSILON_MPS: float = 0.15
const MAX_GRAVITY_FALL_MPS: float = 30.0

var _chassis: CharacterBody3D
var _desired_mps: float = 0.0
var _touching_wall: bool = false

func is_configured() -> bool:
	return super.is_configured() and body is CharacterBody3D

func _ready() -> void:
	_chassis = body as CharacterBody3D
	set_physics_process(is_configured())

func reset_to(spawn: Transform3D) -> void:
	super.reset_to(spawn)
	_desired_mps = 0.0
	_touching_wall = false
	if _chassis != null:
		_chassis.velocity = Vector3.ZERO

func _physics_process(delta: float) -> void:
	if _chassis == null or config == null:
		return
	_update_target_speed(delta)
	var steer_factor: float = clampf(absf(_desired_mps) / config.steering_reference_mps, 0.0, 1.0)
	var speed_ratio: float = clampf(absf(_desired_mps) * MPS_TO_KMH / config.max_forward_kmh, 0.0, 1.0)
	steer_factor *= lerpf(1.0, config.high_speed_steering_factor, speed_ratio)
	var direction: float = signf(_desired_mps)
	_chassis.rotate_y(-_steering * direction * steer_factor * deg_to_rad(config.steering_degrees_per_second) * delta)
	var forward: Vector3 = -_chassis.global_basis.z.normalized()
	var target: Vector3 = forward * _desired_mps
	var horizontal: Vector3 = Vector3(_chassis.velocity.x, 0.0, _chassis.velocity.z)
	horizontal = horizontal.lerp(target, clampf(config.grip_per_second * delta, 0.0, 1.0))
	_chassis.velocity.x = horizontal.x
	_chassis.velocity.z = horizontal.z
	if _chassis.is_on_floor():
		_chassis.velocity.y = 0.0
	else:
		_chassis.velocity.y = maxf(_chassis.velocity.y - config.gravity_mps2 * delta, -MAX_GRAVITY_FALL_MPS)
	var approach_speed: float = horizontal.length()
	_chassis.move_and_slide()
	var actual: Vector3 = _chassis.get_real_velocity()
	var actual_mps: float = Vector2(actual.x, actual.z).length()
	var wall: bool = _has_blocking_contact(forward * direction)
	if wall:
		# Lose commanded speed when contact obstructs motion, without scoring damage.
		_desired_mps = clampf(Vector3(actual.x, 0.0, actual.z).dot(forward), -config.max_reverse_kmh / MPS_TO_KMH, config.max_forward_kmh / MPS_TO_KMH)
		if not _touching_wall and approach_speed > STOP_EPSILON_MPS:
			contact_observed.emit(approach_speed)
	_touching_wall = wall
	_publish_speed(actual_mps)

func inclination_degrees() -> float:
	if _chassis != null and _chassis.is_on_floor():
		return rad_to_deg(acos(clampf(_chassis.get_floor_normal().dot(Vector3.UP),-1.0,1.0)))
	return super.inclination_degrees()

func _has_blocking_contact(direction: Vector3) -> bool:
	# CharacterBody can report is_on_wall together with is_on_floor at a
	# triangle seam. The actual collision normals are the authority.
	var floor_limit: float = cos(_chassis.floor_max_angle)
	for i: int in range(_chassis.get_slide_collision_count()):
		var contact: KinematicCollision3D = _chassis.get_slide_collision(i)
		var normal: Vector3 = contact.get_normal()
		if normal.dot(Vector3.UP) >= floor_limit:
			continue
		if normal.dot(direction) < -0.12:
			return true
	return false

func _update_target_speed(delta: float) -> void:
	if _brake > 0.0:
		if _desired_mps > STOP_EPSILON_MPS:
			_desired_mps = move_toward(_desired_mps, 0.0, config.braking_mps2 * _brake * delta)
		else:
			_desired_mps = move_toward(_desired_mps, -config.max_reverse_kmh / MPS_TO_KMH * _brake, config.acceleration_mps2 * delta)
	elif _throttle > 0.0:
		_desired_mps = move_toward(_desired_mps, config.max_forward_kmh / MPS_TO_KMH * _throttle, config.acceleration_mps2 * delta)
	else:
		_desired_mps = move_toward(_desired_mps, 0.0, config.coast_mps2 * delta)
