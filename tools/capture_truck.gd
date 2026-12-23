extends SceneTree
## Capture the actual vehicle in the gameplay world with a temporary
## presentation camera. No game state, model, map or save is modified.
var _output: String="user://"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):_output=argument.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	await process_frame
	await process_frame
	var session: Node3D=current_scene as Node3D
	var truck: VehicleDrive=session.get("vehicle")
	if truck==null:push_error("Vehicle unavailable");quit(1);return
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
	var target: Vector3=pose.origin+Vector3.UP*1.07
	var angles: Array[Vector3]=[forward*6.7-right*0.35+Vector3.UP*2.65,-right*6.2+Vector3.UP*2.25,-forward*6.7-right*0.35+Vector3.UP*2.60]
	var names: Array[String]=["truck-front","truck-side","truck-rear"]
	var space: PhysicsDirectSpaceState3D=truck.get_world_3d().direct_space_state
	for i: int in range(angles.size()):
		var p: Vector3=pose.origin+angles[i]
		var floor: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*30,p-Vector3.UP*20,WorldLayers.STATIC_MASK))
		if not floor.is_empty():p.y=maxf(p.y,float(floor["position"].y)+1.4)
		camera.position=p
		camera.look_at(target)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image=root.get_texture().get_image()
		if frame.save_png(_output.path_join(names[i]+".png"))!=OK:
			push_error("Capture failed");quit(1);return
		print("Actual gameplay model: ",names[i])
	quit(0)
