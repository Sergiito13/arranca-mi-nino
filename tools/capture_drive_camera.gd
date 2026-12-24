extends SceneTree
## GPU evidence: normal vehicle inputs through the real hairpin, then
## Q/E/C views while continuing to drive and the right-mouse orbit/release.
var _output: String="user://"
var _drive: VehicleDrive
var _curve: Curve3D
var _rig: ChaseCamera
var _index: int
var _frame_times: Array[float]=[]
var _measure: bool=false
var _last_frame: int=0
var _initial: int
var _last_speed: float=0
var _dips: int=0
var _camera: Camera3D
var _volume := PhysicsShapeQueryParameters3D.new()
var _clearance_queries: int = 0
var _penetrations: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):_output=argument.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	await process_frame
	await process_frame
	var session: Node3D=current_scene as Node3D
	var map: MapRoot=session.get("active_map")
	_drive=session.get("vehicle")
	_rig=session.get_node("ChaseRig") as ChaseCamera
	if map==null or _drive==null:push_error("Driving session unavailable");quit(1);return
	_curve=(map.get_node("TrafficRoutes/lp1_principal") as Path3D).curve
	var pose: Vector3=_drive.vehicle_transform().origin
	var best: float=INF
	for i: int in range(_curve.point_count):
		var d: float=_lane(i).distance_squared_to(pose)
		if d<best:best=d;_index=i
	_initial=_index
	var target: int=_index+36
	var max_turn: float=0
	for i: int in range(_index+22,mini(_index+60,_curve.point_count-5)):
		var incoming: Vector3=(_lane(i)-_lane(i-4)).normalized()
		var outgoing: Vector3=(_lane(i+4)-_lane(i)).normalized()
		var turn: float=incoming.angle_to(outgoing)
		if turn>max_turn:max_turn=turn;target=i
	for tick: int in range(30):await physics_frame
	_camera = _rig.get_node("SpringArm/Camera3D")
	_volume.shape = _rig.get_node("SpringArm").shape
	_volume.collision_mask = WorldLayers.STATIC_MASK
	physics_frame.connect(_check_clearance)
	process_frame.connect(_record_frame)
	_measure=true
	var highest: int=_index
	for tick: int in range(2400):
		_controls()
		await physics_frame
		highest=maxi(highest,_index)
		if highest>=target:break
		if _drive.vehicle_transform().origin.y<_curve.get_point_position(_index).y-2.0:break
	_measure=false
	if highest<target:
		_release_controls();push_error("Could not reach the curve with physical driving");quit(1);return
	await _save("final-drive")
	print("Driven from route sample ",_initial," to ",highest,"; speed ",_drive.speed_kmh()," km/h; abrupt dips ",_dips)
	_frame_times.sort()
	if not _frame_times.is_empty():
		var count: int=_frame_times.size()
		print("GPU frame intervals: n=",count," median=",_frame_times[count/2]," ms p95=",_frame_times[mini(count-1,ceili(count*0.95)-1)]," ms max=",_frame_times[-1]," ms")
	# Quick looks at real speed. The truck continues to receive normal game
	# inputs under the independent camera throughout each view.
	for item: Array in [[&"camera_look_left","look-left"],[&"camera_look_right","look-right"],[&"camera_look_back","look-back"]]:
		Input.action_press(item[0])
		for tick: int in range(55):
			_controls(0.24)
			await physics_frame
		await _save(item[1])
		print(item[1]," angle ",rad_to_deg(_rig.look_yaw())," speed ",_drive.speed_kmh()," km/h")
		Input.action_release(item[0])
		for tick: int in range(38):
			_controls(0.24)
			await physics_frame
	# Physical mouse event test. The orbit returns after RMB is released.
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_RIGHT;press.pressed=true
	Input.parse_input_event(press)
	await process_frame
	var mouse_turn: float=0
	var last: float=_rig.look_yaw()
	for i: int in range(95):
		var motion:=InputEventMouseMotion.new()
		motion.relative=Vector2(24,0)
		motion.screen_relative=Vector2(24,0)
		Input.parse_input_event(motion)
		_controls(0.24)
		await physics_frame
		var now: float=_rig.look_yaw()
		mouse_turn -= angle_difference(last, now);last=now
	var release:=InputEventMouseButton.new()
	release.button_index=MOUSE_BUTTON_RIGHT
	Input.parse_input_event(release)
	for tick: int in range(65):
		_controls(0.24)
		await physics_frame
	_release_controls()
	print("Mouse orbital travel ",rad_to_deg(mouse_turn)," degrees; released yaw ",rad_to_deg(_rig.look_yaw()))
	print("Moving camera: ", _clearance_queries, " volume checks, ", _penetrations, " penetrations, viewport ", root.size)
	quit(0 if mouse_turn > TAU and absf(_rig.look_yaw()) < 0.08 and _dips == 0 and _penetrations == 0 else 1)

func _check_clearance() -> void:
	_volume.transform = _camera.global_transform
	_clearance_queries += 1
	var hits := _camera.get_world_3d().direct_space_state.intersect_shape(_volume, 1)
	if not hits.is_empty():
		_penetrations += 1
		if _penetrations <= 3:
			print("Camera intersects ", hits[0].collider.name, " at ", _camera.global_position)

func _lane(i: int) -> Vector3:
	var a: Vector3=_curve.get_point_position(maxi(i-1,0))
	var b: Vector3=_curve.get_point_position(mini(i+1,_curve.point_count-1))
	var tangent: Vector3=Vector3(b.x-a.x,0,b.z-a.z).normalized()
	return _curve.get_point_position(i)+Vector3(-tangent.z,0,tangent.x)*1.9

func _controls(maximum: float=0.35) -> void:
	var pose: Transform3D=_drive.vehicle_transform()
	var p: Vector3=pose.origin
	var best: float=INF
	for i: int in range(maxi(_initial,_index-2),mini(_curve.point_count,_index+12)):
		var lane: Vector3=_lane(i)
		var d: float=Vector2(lane.x-p.x,lane.z-p.z).length_squared()
		if d<best:best=d;_index=i
	var aim: Vector3=_lane(mini(_index+3,_curve.point_count-1))
	var direction: Vector3=Vector3(aim.x-p.x,0,aim.z-p.z).normalized()
	var forward: Vector3=-pose.basis.z
	var angle: float=forward.signed_angle_to(direction,Vector3.UP)
	var steer: float=clampf(-angle*1.95,-1,1)
	var throttle: float=lerpf(maximum,0.14,clampf(absf(angle)*1.35,0,1))
	Input.action_press(&"accelerate",throttle)
	_action(&"steer_left",maxf(0,-steer));_action(&"steer_right",maxf(0,steer))
	var speed: float=_drive.speed_kmh()
	if _last_speed>=8 and speed<3:_dips+=1
	_last_speed=speed

func _action(action: StringName,value: float) -> void:
	if value>0.001: Input.action_press(action,value)
	else:Input.action_release(action)

func _release_controls() -> void:
	for action: StringName in [&"accelerate",&"steer_left",&"steer_right",&"camera_look_left",&"camera_look_right",&"camera_look_back"]:
		Input.action_release(action)

func _record_frame() -> void:
	var now: int=Time.get_ticks_usec()
	if _measure and _last_frame>0:_frame_times.append(float(now-_last_frame)/1000.0)
	_last_frame=now

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var frame: Image=root.get_texture().get_image()
	if frame.save_png(_output.path_join(name+".png"))!=OK:
		push_error("Cannot save "+name);quit(1)
	print("Captured actual GPU viewport ",name)
