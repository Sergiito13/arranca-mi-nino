extends SceneTree
var output := "user://"
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK: quit(1);return
	await process_frame
	await process_frame
	var scene: Node3D=current_scene
	scene.get_node("CanvasLayer").visible=false
	var vehicle: Node3D=scene.get("vehicle")
	vehicle.visible=false
	vehicle.process_mode=Node.PROCESS_MODE_DISABLED
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.current=true
	camera.far=12000
	camera.fov=65
	DirAccess.make_dir_recursive_absolute(output)
	var views := {"facade":[Vector3(-462,255.7,-142),Vector3(-494,255,-130)],"curve":[Vector3(-436,284,-168),Vector3(-492,252,-131)],"gravel":[Vector3(-480,256,-215),Vector3(-493,255,-268)],"aerial":[Vector3(-475,440,-190),Vector3(-475,250,-190)],"terrace":[Vector3(-540,265,-97),Vector3(-498,255,-130)],"bus":[Vector3(-477,255.3,-177),Vector3(-480,254,-201)],"front-close":[Vector3(-465,255.4,-142),Vector3(-486,255.6,-135)],"side-access":[Vector3(-477,255.5,-170),Vector3(-495,255,-143)],"gravel-entry":[Vector3(-479,255.2,-195),Vector3(-469,255,-213)],"parking-detail":[Vector3(-476.0,256.0,-206),Vector3(-468.8,255.0,-215)],"access-detail":[Vector3(-474,255.5,-157),Vector3(-498,253.4,-153)]}
	var errors := 0
	for id: String in views:
		camera.position=views[id][0]
		camera.look_at(views[id][1],Vector3.FORWARD if id=="aerial" else Vector3.UP)
		camera.reset_physics_interpolation()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(output.path_join(id+".png"))!=OK: errors+=1
		print("MIRADOR CAMERA ",id)
	quit(errors)
