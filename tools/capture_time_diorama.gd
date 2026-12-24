extends SceneTree
## Actual rendered scene + a bounded steering trial; no teleportation or
## fabricated telemetry. Run with a GPU, not --headless.
var _output: String = "user://"
var _drive: VehicleDrive
var _curve: Curve3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): _output=argument.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK: quit(1);return
	await process_frame
	await process_frame
	var session: Node3D=current_scene as Node3D
	var map: MapRoot=session.get("active_map") as MapRoot
	_drive=session.get("vehicle") as VehicleDrive
	if map==null or _drive==null: push_error("Map did not initialise");quit(1);return
	_curve=(map.get_node("TrafficRoutes/lp1_principal") as Path3D).curve
	if "--landmarks" in OS.get_cmdline_user_args():
		await _landmarks(session)
		quit(0)
		return
	for tick: int in range(18): await physics_frame
	await _save("departure")
	var pose: Vector3=_drive.vehicle_transform().origin
	var index: int=0
	var best: float=INF
	for i: int in range(_curve.point_count):
		var d: float=_lane(i).distance_squared_to(pose)
		if d<best: best=d;index=i
	var initial: int=index
	var target: int=index+45
	var max_turn: float=0.0
	for i: int in range(initial+36,mini(initial+76,_curve.point_count-5)):
		var incoming: Vector3=(_lane(i)-_lane(i-4)).normalized()
		var outgoing: Vector3=(_lane(i+4)-_lane(i)).normalized()
		var turn: float=incoming.angle_to(outgoing)
		if turn>max_turn:
			max_turn=turn;target=i
	# Follow the right lane on the actual curve with the game's own controls.
	var highest: int=index
	var elapsed: int=0
	for tick: int in range(2400):
		elapsed=tick
		var transform: Transform3D=_drive.vehicle_transform()
		pose=transform.origin
		var distance: float=INF
		for i: int in range(maxi(initial,index-2),mini(_curve.point_count,index+12)):
			var lane: Vector3=_lane(i)
			var d: float=Vector2(lane.x-pose.x,lane.z-pose.z).length_squared()
			if d<distance: distance=d;index=i
		highest=maxi(highest,index)
		if highest>=target: break
		if pose.y<_curve.get_point_position(index).y-2.0: break
		var aim: Vector3=_lane(mini(index+3,_curve.point_count-1))
		var direction: Vector3=Vector3(aim.x-pose.x,0,aim.z-pose.z).normalized()
		var forward: Vector3=-transform.basis.z
		var angle: float=forward.signed_angle_to(direction,Vector3.UP)
		var steer: float=clampf(-angle*1.95,-1,1)
		var throttle: float=lerpf(0.35,0.16,clampf(absf(angle)*1.35,0,1))
		Input.action_press(&"accelerate",throttle)
		_action(&"steer_left",maxf(0,-steer))
		_action(&"steer_right",maxf(0,steer))
		await physics_frame
	print("Drive trial starts sample %d, reached %d (target %d); ticks %d; speed %.1f km/h; position %s" % [initial,highest,target,elapsed,_drive.speed_kmh(),_drive.vehicle_transform().origin])
	await _save("curve-driving")
	Input.action_release(&"accelerate");Input.action_release(&"steer_left");Input.action_release(&"steer_right")
	# The live truck is still at the reached position. A separate camera
	# supplies an honest cinematic photograph looking toward the valley.
	var hud: CanvasLayer=session.get_node("CanvasLayer")
	hud.visible=false
	var camera := Camera3D.new()
	session.add_child(camera)
	camera.fov=65
	camera.far=6000
	camera.current=true
	pose=_drive.vehicle_transform().origin
	var space: PhysicsDirectSpaceState3D=map.get_world_3d().direct_space_state
	var valley := Vector3.FORWARD
	var lowest: float=INF
	for i: int in range(8):
		var angle: float=TAU*float(i)/8.0
		var direction:=Vector3(cos(angle),0,sin(angle))
		var sample: Vector3=pose+direction*65
		var below: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(sample+Vector3.UP*260,sample-Vector3.UP*260,WorldLayers.TERRAIN))
		if not below.is_empty() and float(below["position"].y)<lowest:
			lowest=float(below["position"].y);valley=direction
	var camera_pos: Vector3=pose-valley*18+Vector3.UP*19
	var ground: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(camera_pos+Vector3.UP*260,camera_pos-Vector3.UP*260,WorldLayers.STATIC_MASK))
	if not ground.is_empty(): camera_pos.y=maxf(camera_pos.y,float(ground["position"].y)+6.0)
	camera.position=camera_pos
	camera.look_at(pose+valley*14-Vector3.UP*4)
	camera.fov=61
	await process_frame
	await _save("curve-valley")
	var min_x: float=INF; var min_z: float=INF; var max_x: float=-INF;var max_z: float=-INF
	for i: int in range(_curve.point_count):
		var p: Vector3=_curve.get_point_position(i)
		min_x=minf(min_x,p.x);min_z=minf(min_z,p.z);max_x=maxf(max_x,p.x);max_z=maxf(max_z,p.z)
	var center:=Vector3((min_x+max_x)*0.5,0,(min_z+max_z)*0.5)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=maxf(max_z-min_z,(max_x-min_x)/(16.0/9.0))*1.18
	camera.position=center+Vector3.UP*680
	camera.look_at(center,Vector3.FORWARD)
	await process_frame
	await _save("overview")
	quit(0 if highest>=target else 1)

func _action(action: StringName,value: float) -> void:
	if value>0.001: Input.action_press(action,value)
	else: Input.action_release(action)

func _lane(i: int) -> Vector3:
	var a: Vector3=_curve.get_point_position(maxi(i-1,0))
	var b: Vector3=_curve.get_point_position(mini(i+1,_curve.point_count-1))
	var tangent: Vector3=Vector3(b.x-a.x,0,b.z-a.z).normalized()
	return _curve.get_point_position(i)+Vector3(-tangent.z,0,tangent.x)*1.9

func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var frame: Image=root.get_texture().get_image()
	var path: String=_output.path_join(name+".png")
	if frame==null or frame.is_empty() or frame.save_png(path)!=OK: push_error("Capture failed: "+path)
	else: print("Captured "+path)

# Optional inspection photographs. The driving trial above always starts at
# PlayerStart. These separate frames park the real truck at named samples.
func _landmarks(session: Node3D) -> void:
	session.get_node("CanvasLayer").visible = false
	var camera := Camera3D.new()
	session.add_child(camera)
	camera.far = 6000.0
	camera.current = true
	var west := Vector3(-0.93358, 0.0, -0.35837)
	var shots: Dictionary[int, String] = {
		40: "barranco", 110: "atardecer", 550: "plataneras",
		1090: "serpentina", 2000: "caserio", 2250: "atlantico", 2370: "pinares"
	}
	for i: int in shots:
		var forward: Vector3 = (_lane(i + 2) - _lane(i - 2)).slide(Vector3.UP).normalized()
		_drive.reset_to(Transform3D(Basis.looking_at(forward), _lane(i) + Vector3.UP * 0.25))
		for tick: int in range(25):
			await physics_frame
		var p: Vector3 = _drive.vehicle_transform().origin
		camera.fov = 64.0
		camera.position = p - west * 7.7 + Vector3.UP * 2.85
		camera.look_at(p + Vector3.UP * 2.36)
		if i == 550 or i == 1090:
			var outward: Vector3 = _drive.vehicle_transform().basis.x
			if outward.x > 0.0:
				outward = -outward
			camera.position = p - outward * 15.0 + forward * 9.0 + Vector3.UP * 12.5
			camera.look_at(p + outward * 5.0)
			camera.fov = 59.0
		camera.reset_physics_interpolation()
		await process_frame
		await process_frame
		await _save(shots[i])
