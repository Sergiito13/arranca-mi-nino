extends SceneTree
var output:="user://"
var only:=""
func _initialize()->void:call_deferred("_run")
func _run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg.begins_with("--view="):only=arg.trim_prefix("--view=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	for i:int in range(12):await physics_frame
	var scene:Node3D=current_scene
	scene.get_node("CanvasLayer").visible=false
	var vehicle:Node3D=scene.get("vehicle")
	vehicle.visible=false;vehicle.process_mode=Node.PROCESS_MODE_DISABLED
	var camera:=Camera3D.new();scene.add_child(camera);camera.current=true;camera.far=12000;camera.fov=65
	DirAccess.make_dir_recursive_absolute(output)
	var map:MapRoot=scene.get_node("MapSlot").get_child(0)
	var space:=map.get_world_3d().direct_space_state
	var views:={"junction_close":[Vector2(399.5,46.6),Vector2(380,26)],"junction":[Vector2(409,56),Vector2(390,28)],"right_turn":[Vector2(395.5,35),Vector2(397,5)],"church_road":[Vector2(350,52),Vector2(250,95)],"junction_reverse":[Vector2(355,44),Vector2(391,28)],"yard":[Vector2(357,51),Vector2(331,79)],"church":[Vector2(251,92),Vector2(241,110)],"facade":[Vector2(216,121),Vector2(227,110)],"gate":[Vector2(354,43),Vector2(361,51)]}
	for name:String in views:
		if not only.is_empty() and name!=only:continue
		var p:Vector2=views[name][0];var q:Vector2=views[name][1]
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,-80,p.y),Vector3(p.x,-245,p.y),WorldLayers.ROAD))
		if hit.is_empty():print("No camera road: ",name);continue
		camera.position=hit.position+Vector3.UP*2.7
		camera.look_at(Vector3(q.x,camera.position.y+(1.5 if name=="facade" else -0.8),q.y),Vector3.UP)
		camera.reset_physics_interpolation()
		await process_frame;await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(name+".png"))
	if only.is_empty() or only=="markings_top":
		camera.position=Vector3(390,-138,33)
		camera.look_at(Vector3(390,-180,33),Vector3.FORWARD)
		camera.reset_physics_interpolation()
		await process_frame;await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("markings_top.png"))
	if not only.is_empty() and only!="aerial":quit();return
	camera.position=Vector3(310,44,74)
	camera.look_at(Vector3(310,-180,74),Vector3.FORWARD)
	camera.reset_physics_interpolation()
	await process_frame;await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join("aerial.png"))
	quit()
