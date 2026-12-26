class_name ChaseCamera
extends Node3D
## Orbit controller independent of the vehicle controls. Normal camera
## heading follows the interpolated chassis; held look controls are temporary.
@export_range(1.0,20.0,0.5) var follow_rate: float = 7.0
@export_range(1.0,30.0,0.5) var look_rate: float = 12.0
@export_range(0.001,0.02,0.001) var mouse_sensitivity: float = 0.006
@export_range(0.5,8.0,0.1) var stick_speed: float = 3.2
const BASE_PITCH: float = -0.27925268
const MIN_PITCH: float = -0.95
const MAX_PITCH: float = 0.06
@onready var _arm: SpringArm3D = $SpringArm
@onready var _camera: Camera3D = $SpringArm/Camera3D
@onready var _rest_fov: float = _camera.fov
@onready var _base_length: float = _arm.spring_length
@onready var _base_height: float = _arm.position.y
@onready var _rest_length: float = _base_length
var _sweep := PhysicsShapeQueryParameters3D.new()
var _last_sweep: Transform3D = Transform3D.IDENTITY
var _last_clear: float = 0.0
var _sweep_cached: bool = false
var _last_sweep_tick: int = -1
var _orbiting: bool = false
var _target: VehicleDrive
var _heading: float = 0.0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.0
var _dragging: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

func follow(target: VehicleDrive) -> void:
	_target = target
	_rest_length = _base_length * target.config.camera_distance_scale
	_arm.position.y = _base_height + target.config.camera_height_offset_m
	snap_to_target()

func snap_to_target() -> void:
	if not is_instance_valid(_target): return
	_end_drag()
	var pose: Transform3D = _target.vehicle_transform()
	_orbiting = false
	_arm.spring_length = _rest_length
	_sweep_cached = false
	_sweep.shape = _arm.shape
	_sweep.collision_mask = _arm.collision_mask
	_sweep.margin = 0.045
	_camera.fov = _rest_fov
	_heading = pose.basis.get_euler().y
	_look_yaw = 0.0
	_look_pitch = 0.0
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	global_position = pose.origin
	global_rotation = Vector3(0,_heading,0)
	_arm.rotation.x = BASE_PITCH
	reset_physics_interpolation()

func look_yaw() -> float:
	return _look_yaw

func look_pitch() -> float:
	return _look_pitch

func _input(event: InputEvent) -> void:
	if not is_instance_valid(_target):return
	if event.is_action_pressed(&"camera_orbit_mouse"):
		if not _dragging:
			_begin_orbit()
			_previous_mouse_mode=Input.mouse_mode
			_dragging=true
			Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_released(&"camera_orbit_mouse"):
		_end_drag()
		get_viewport().set_input_as_handled()
	elif _dragging and event is InputEventMouseMotion:
		var motion: Vector2=event.screen_relative if not event.screen_relative.is_zero_approx() else event.relative
		_orbit_yaw=wrapf(_orbit_yaw-motion.x*mouse_sensitivity,-PI,PI)
		_orbit_pitch=clampf(_orbit_pitch+motion.y*mouse_sensitivity,MIN_PITCH-BASE_PITCH,MAX_PITCH-BASE_PITCH)
		get_viewport().set_input_as_handled()

func _begin_orbit() -> void:
	# Pick up a partially recentered camera without jumping back to zero.
	if not _orbiting:
		_orbit_yaw = _look_yaw
		_orbit_pitch = _look_pitch
		_orbiting = true

func _end_drag() -> void:
	if _dragging:
		_dragging=false
		Input.mouse_mode=_previous_mouse_mode

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_drag()
		_orbiting = false

func _exit_tree() -> void:
	_end_drag()

func _process(delta: float) -> void:
	if not is_instance_valid(_target): return
	var pose: Transform3D = _target.display_transform()
	var weight: float = 1.0-exp(-follow_rate*delta)
	_heading=lerp_angle(_heading,pose.basis.get_euler().y,weight)
	# Keep the collision-arm anchor over the actual moving truck, not a
	# lagging point which can cut through the interior of a tight road bend.
	global_position=pose.origin
	var yaw_target: float=0.0
	var pitch_target: float=0.0
	var stick := Input.get_vector(&"camera_orbit_left", &"camera_orbit_right", &"camera_orbit_up", &"camera_orbit_down")
	if Input.is_action_pressed(&"camera_look_back"):
		yaw_target = PI
		_orbiting = false
	elif Input.is_action_pressed(&"camera_look_left"):
		yaw_target = -PI/2.0
		_orbiting = false
	elif Input.is_action_pressed(&"camera_look_right"):
		yaw_target = PI/2.0
		_orbiting = false
	elif _dragging or not stick.is_zero_approx():
		_begin_orbit()
		_orbit_yaw = wrapf(_orbit_yaw + stick.x * stick_speed * delta, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + stick.y * stick_speed * 0.52 * delta, MIN_PITCH - BASE_PITCH, MAX_PITCH - BASE_PITCH)
		yaw_target = _orbit_yaw
		pitch_target = _orbit_pitch
	else:
		_orbiting = false
	# Allow a slightly longer return from the rear view at low frame rates.
	var recenter: bool = not _orbiting and is_zero_approx(yaw_target)
	var response: float = look_rate * (0.78 if recenter else 1.0)
	var ease: float = 1.0 - exp(-response * delta)
	_look_yaw=wrapf(lerp_angle(_look_yaw,yaw_target,ease),-PI,PI)
	_look_pitch=lerpf(_look_pitch,pitch_target,ease)
	global_rotation=Vector3(0,_heading+_look_yaw,0)
	_arm.rotation.x=clampf(BASE_PITCH+_look_pitch,MIN_PITCH,MAX_PITCH)
	_place_camera(delta)
	var speed_bias: float = smoothstep(18.0, 61.0, _target.speed_kmh()) * 3.5
	_camera.fov = lerpf(_camera.fov, _rest_fov + speed_bias, 1.0 - exp(-4.0 * delta))

func _place_camera(delta: float) -> void:
	# The native arm sweeps on physics ticks. Orbit input and interpolated
	# poses arrive later, so also sweep the actual view before rendering it.
	var pose: Transform3D = _arm.global_transform
	# Physics bodies can be inserted or removed even while stationary.
	# Reuse only an identical sweep within the same physics tick.
	var tick: int = Engine.get_physics_frames()
	if not _sweep_cached or tick != _last_sweep_tick or pose != _last_sweep:
		_sweep.transform = pose
		_sweep.motion = _arm.global_basis.z * _rest_length
		var fraction: float = get_world_3d().direct_space_state.cast_motion(_sweep)[0]
		_last_clear = _rest_length if fraction >= 1.0 else maxf(0.0, _rest_length * fraction - _arm.margin)
		_last_sweep = pose
		_last_sweep_tick = tick
		_sweep_cached = true
	var clear: float = _last_clear
	# Retract immediately. Ease only the extension so the next native sweep
	# cannot put the camera all the way back in a single frame.
	var length: float = lerpf(_arm.spring_length, clear, 1.0 - exp(-10.0 * delta))
	_arm.spring_length = minf(clear, length)
	_camera.position.z = _arm.spring_length
