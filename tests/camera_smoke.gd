extends SceneTree
## Actual scene camera test: sphere clearance, temporary look directions,
## complete stick revolution and gradual recentering.
var _checks: int=0
var _fails: int=0
var _overlaps: int=0
var _clearance_queries: int=0
var _rig: ChaseCamera
var _camera: Camera3D
var _arm: SpringArm3D
var _sphere:=SphereShape3D.new()

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool,message: String) -> void:
	_checks+=1
	if not value:
		_fails+=1
		push_error(message)

func _run() -> void:
	for name in [&"camera_look_left",&"camera_look_right",&"camera_look_back",&"camera_orbit_mouse",&"camera_orbit_left",&"camera_orbit_right",&"camera_orbit_up",&"camera_orbit_down"]:
		_check(InputMap.has_action(name) and not InputMap.action_get_events(name).is_empty(),"Missing camera binding: "+str(name))
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	await process_frame
	await process_frame
	_rig=current_scene.get_node("ChaseRig") as ChaseCamera
	_arm=_rig.get_node("SpringArm") as SpringArm3D
	_camera=_arm.get_node("Camera3D") as Camera3D
	_sphere.radius=0.20
	_check(_arm.shape is SphereShape3D and _arm.collision_mask==WorldLayers.STATIC_MASK,"Arm sweeps a volume against all world geometry")
	await _advance(20)
	for item: Array in [[&"camera_look_left",-PI/2.0],[&"camera_look_right",PI/2.0],[&"camera_look_back",PI]]:
		Input.action_press(item[0])
		await _advance(55)
		_check(absf(angle_difference(_rig.look_yaw(),float(item[1])))<0.08,"Held look reaches requested view: "+str(item[0]))
		var held: float=_rig.look_yaw()
		Input.action_release(item[0])
		await process_frame
		_check(absf(angle_difference(held,_rig.look_yaw()))<0.9 and absf(_rig.look_yaw())>0.4,"Release begins a smooth return, not a snap")
		await _advance(60)
		_check(absf(_rig.look_yaw())<0.05,"Released view returns behind the truck")
	# Stick holds continually accumulate angle, including crossing the ±pi seam.
	Input.action_press(&"camera_orbit_right",1.0)
	var total: float=0
	var last: float=_rig.look_yaw()
	for tick: int in range(150):
		await _advance(1)
		var now: float=_rig.look_yaw()
		total+=absf(angle_difference(last,now))
		last=now
	Input.action_release(&"camera_orbit_right")
	_check(total>TAU,"Stick makes a full revolution")
	await _advance(65)
	_check(absf(_rig.look_yaw())<0.05,"Orbit recenters after stick release")
	_check(_overlaps==0,"Camera volume does not enter static geometry")
	print("Camera checks %d/%d; orbit %.1f degrees; clearance queries %d, penetrations %d" % [_checks-_fails,_checks,rad_to_deg(total),_clearance_queries,_overlaps])
	quit(0 if _fails==0 else 1)

func _advance(frames: int) -> void:
	for i: int in range(frames):
		await physics_frame
		await process_frame
		if i%2==0:
			var query:=PhysicsShapeQueryParameters3D.new()
			query.shape=_sphere
			query.transform=Transform3D(Basis.IDENTITY,_camera.global_position)
			query.collision_mask=WorldLayers.STATIC_MASK
			var hits: Array[Dictionary]=_camera.get_world_3d().direct_space_state.intersect_shape(query,4)
			_clearance_queries+=1
			if not hits.is_empty():
				_overlaps+=1
				if _overlaps<=5: print("CAMERA OVERLAP at ",_camera.global_position," arm length ",_arm.get_hit_length()," node ",hits[0]["collider"].name)
