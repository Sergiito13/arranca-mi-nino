extends SceneTree
# Stable rendering views and real wall-time frame samples on the physical GPU.
var output:="user://"
var mode:="baseline"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
		if arg.begins_with("--mode="):mode=arg.trim_prefix("--mode=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	for i:int in range(12):await physics_frame
	var scene:Node3D=current_scene
	scene.get_node("CanvasLayer").visible=false
	var vehicle:Node3D=scene.get("vehicle")
	vehicle.visible=false
	vehicle.process_mode=Node.PROCESS_MODE_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var camera:=Camera3D.new();scene.add_child(camera);camera.current=true;camera.far=12000;camera.fov=65
	var map:MapRoot=scene.get_node("MapSlot").get_child(0)
	var space:=map.get_world_3d().direct_space_state
	var views:={"parking":[Vector2(415.505,120.932),Vector2(438,95)],"approach":[Vector2(409,56),Vector2(390,28)],"crossing":[Vector2(395.5,35),Vector2(397,5)],"church_road":[Vector2(350,52),Vector2(250,95)],"yard":[Vector2(357,51),Vector2(331,79)],"church":[Vector2(216,121),Vector2(227,110)]}
	var results:Array=[]
	for name:String in views:
		var p:Vector2=views[name][0];var q:Vector2=views[name][1]
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,-80,p.y),Vector3(p.x,-245,p.y),WorldLayers.ROAD))
		if hit.is_empty():push_error("Missing benchmark road: "+name);quit(1);return
		camera.position=hit.position+Vector3.UP*2.7
		camera.look_at(Vector3(q.x,camera.position.y-0.8,q.y),Vector3.UP)
		camera.reset_physics_interpolation()
		var warm:=Time.get_ticks_msec()
		while Time.get_ticks_msec()-warm<1500:
			await process_frame
			await RenderingServer.frame_post_draw
		var samples:Array[float]=[]
		var total:=0.0;var calls:=0.0;var primitives:=0.0;var process:=0.0;var physics:=0.0
		var start:=Time.get_ticks_usec()
		var prior:=start
		while Time.get_ticks_usec()-start<3500000:
			await process_frame
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			var dt:float=(now-prior)/1000.0;prior=now
			samples.append(dt);total+=dt
			calls+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			process+=Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
			physics+=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
		samples.sort()
		var count:=samples.size()
		var row:Dictionary={"mode":mode,"view":name,"resolution":[root.size.x,root.size.y],"frames":count,"fps":count*1000.0/total,"p50_ms":samples[count/2],"p95_ms":samples[floori((count-1)*0.95)],"draw_calls":calls/count,"primitives":primitives/count,"engine_process_ms":process/count,"engine_physics_ms":physics/count}
		results.append(row);print(JSON.stringify(row))
	DirAccess.make_dir_recursive_absolute(output)
	var file:=FileAccess.open(output.path_join(mode+".json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "));file.close()
	quit()
