extends SceneTree
## Capture the actual vehicle in the gameplay world with a temporary
## presentation camera. No game state, model, map or save is modified.
var _output: String="user://"
var _rear_only: bool=false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):_output=argument.trim_prefix("--output=")
		elif argument=="--rear-only":_rear_only=true
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	await process_frame
	await process_frame
	var session: Node3D=current_scene as Node3D
	var truck: VehicleDrive=session.get("vehicle")
	if truck==null:push_error("Vehicle unavailable");quit(1);return
	# Inspection-only position on the real sunlit hairpin, not a gameplay spawn.
	var map: MapRoot=session.get("active_map")
	var route: Path3D=map.get_node("TrafficRoutes/lp1_principal")
	var curve: Curve3D=route.curve
	var point: int=920
	var at: Vector3=curve.get_point_position(point)
	var before: Vector3=curve.get_point_position(point-2)
	var after: Vector3=curve.get_point_position(point+2)
	var forward_at: Vector3=Vector3(after.x-before.x,0,after.z-before.z).normalized()
	var lane: Vector3=at+Vector3(-forward_at.z,0,forward_at.x)*1.9+Vector3.UP*0.25
	truck.reset_to(Transform3D(Basis.looking_at(forward_at,Vector3.UP),lane))
	for tick: int in range(24):await physics_frame
	(session.get_node("CanvasLayer") as CanvasLayer).visible=false
	var camera:=Camera3D.new()
	session.add_child(camera)
	camera.current=true
	camera.fov=43
	camera.far=6000
	var pose: Transform3D=truck.vehicle_transform()
	var forward: Vector3=-pose.basis.z
	var right: Vector3=pose.basis.x
	var target: Vector3=pose.origin+Vector3.UP*1.20
	var angles: Array[Vector3]=[forward*5.7-right*0.32+Vector3.UP*2.35,right*6.0+Vector3.UP*2.35,-forward*5.7-right*0.32+Vector3.UP*2.4,forward*4.6+right*4.15+Vector3.UP*2.7]
	# Match the model sheet without replacing the road, lighting or vehicle.
	var sheet: bool = "--sheet" in OS.get_cmdline_user_args()
	var up := Vector3.UP
	if sheet:
		var frame_basis := (truck.body.get_node("Visual") as Node3D).global_basis
		up = frame_basis.y
		forward = -frame_basis.z
		right = frame_basis.x
		target = truck.body.get_node("Visual").global_position + up * 1.24
		angles = [forward*4.25 + up*0.10, -right*4.5 + up*0.18,
			-forward*4.25 + up*0.12, forward*4.25 - right*5.8 + up*0.94]
	var names: Array[String]=["truck-front","truck-side","truck-rear","truck-three-quarter"]
	var space: PhysicsDirectSpaceState3D=truck.get_world_3d().direct_space_state
	for i: int in [2] if _rear_only else range(angles.size()):
		camera.fov=52.0 if i==2 else 43.0
		var p: Vector3=pose.origin+angles[i]
		var floor: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*30,p-Vector3.UP*20,WorldLayers.STATIC_MASK))
		if not floor.is_empty():p.y=maxf(p.y,float(floor["position"].y)+1.4)
		if sheet:
			p = target + angles[i]
			if i < 3:
				camera.set_orthogonal(2.98, 0.1, 150.0)
			else:
				camera.set_perspective(26.0, 0.1, 6000.0)
		camera.position=p
		camera.look_at(target, up)
		camera.reset_physics_interpolation()
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image=root.get_texture().get_image()
		if frame.save_png(_output.path_join(names[i]+".png"))!=OK:
			push_error("Capture failed");quit(1);return
		print("Actual gameplay model: ",names[i])
	if "--lights" in OS.get_cmdline_user_args():
		# Follow the truck through a short acceleration, stop and reversal.
		Input.action_press(&"accelerate")
		for tick: int in range(46):
			await physics_frame
		Input.action_release(&"accelerate")
		Input.action_press(&"brake")
		for tick: int in range(70):
			await physics_frame
			camera.position = truck.body.global_position + angles[2]
			camera.look_at(truck.body.global_position + Vector3.UP * 1.07)
			if tick in [10, 64]:
				var label: String = "braking" if tick == 10 else "reversing"
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(_output.path_join(label + ".png")) != OK:
					quit(1)
					return
				print(label, " signed speed ", truck.signed_speed_mps(), " m/s")
		Input.action_release(&"brake")
	unload_current_scene()
	await process_frame
	await process_frame
	quit(0)
