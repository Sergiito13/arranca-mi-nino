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
	snap_to_target()

func snap_to_target() -> void:
	if not is_instance_valid(_target): return
	_end_drag()
	var pose: Transform3D = _target.vehicle_transform()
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

func _end_drag() -> void:
	if _dragging:
		_dragging=false
		Input.mouse_mode=_previous_mouse_mode

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_drag()
		_orbit_yaw=0.0;_orbit_pitch=0.0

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
	var stick_x: float=Input.get_axis(&"camera_orbit_left",&"camera_orbit_right")
	var stick_y: float=Input.get_axis(&"camera_orbit_up",&"camera_orbit_down")
	if Input.is_action_pressed(&"camera_look_back"):
		yaw_target=PI
		_orbit_yaw=0.0;_orbit_pitch=0.0
	elif Input.is_action_pressed(&"camera_look_left"):
		yaw_target=-PI/2.0
		_orbit_yaw=0.0;_orbit_pitch=0.0
	elif Input.is_action_pressed(&"camera_look_right"):
		yaw_target=PI/2.0
		_orbit_yaw=0.0;_orbit_pitch=0.0
	elif _dragging or Vector2(stick_x,stick_y).length()>0.05:
		_orbit_yaw=wrapf(_orbit_yaw+stick_x*stick_speed*delta,-PI,PI)
		_orbit_pitch=clampf(_orbit_pitch+stick_y*stick_speed*0.52*delta,MIN_PITCH-BASE_PITCH,MAX_PITCH-BASE_PITCH)
		yaw_target=_orbit_yaw
		pitch_target=_orbit_pitch
	else:
		_orbit_yaw=0.0;_orbit_pitch=0.0
	var ease: float=1.0-exp(-look_rate*delta)
	_look_yaw=wrapf(lerp_angle(_look_yaw,yaw_target,ease),-PI,PI)
	_look_pitch=lerpf(_look_pitch,pitch_target,ease)
	global_rotation=Vector3(0,_heading+_look_yaw,0)
	_arm.rotation.x=clampf(BASE_PITCH+_look_pitch,MIN_PITCH,MAX_PITCH)
