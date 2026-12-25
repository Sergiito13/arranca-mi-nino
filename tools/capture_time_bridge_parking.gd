extends SceneTree
var output:="user://"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	for i:int in range(35):await physics_frame
	var scene:Node3D=current_scene
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("spawn.png"))
	scene.get_node("CanvasLayer").visible=false
	var vehicle:Node3D=scene.get("vehicle")
	vehicle.visible=false
	vehicle.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:=Camera3D.new()
	scene.add_child(camera)
	camera.current=true
	camera.far=12000
	camera.fov=65
	var views:={"aerial":[Vector3(413,-42,132),Vector3(413,-175,132)],"road":[Vector3(411,-176,145),Vector3(438,-180,95)],"approach":[Vector3(447,-175,96),Vector3(407,-179,146)]}
	for name:String in views:
		camera.position=views[name][0]
		camera.look_at(views[name][1],Vector3.FORWARD if name=="aerial" else U())
		camera.reset_physics_interpolation()
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(name+".png"))
	quit()
func U()->Vector3:return Vector3.UP
