extends SceneTree
## Actual models rendered with a fixed orthographic camera in the four sheet angles.
var output: String
var ids: Array[String] = ["dyna","bus_tilp","lancia_037","corsa_cicar"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		if arg.begins_with("--vehicle="):
			ids = [arg.trim_prefix("--vehicle=")]
	if output.is_empty():
		push_error("Missing --output path")
		quit(1)
		return
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#ece8e1")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("#faf1e6")
	environment.ambient_light_energy=0.76
	world.environment=environment
	root.add_child(world)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(70,70)
	floor.mesh=plane
	var material := StandardMaterial3D.new()
	material.albedo_color=Color("#e9e4dc")
	material.roughness=0.98
	floor.material_override=material
	root.add_child(floor)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-52,135,0)
	sun.light_energy=0.70
	sun.light_color=Color("#fff6e8")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=20
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees=Vector3(-42,-38,0)
	fill.light_energy=0.30
	fill.light_color=Color("#e1eaff")
	root.add_child(fill)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	for id:String in ids:
		var packed:PackedScene=FleetCatalog.scene_for(StringName(id))
		if packed==null:
			push_error("Missing model "+id)
			quit(1)
			return
		var drive:VehicleDrive=packed.instantiate()
		root.add_child(drive)
		drive.set_physics_process(false)
		drive.cargo.set_count(drive.config.load_capacity_units)
		var visual:Node3D=drive.body.get_node("Visual")
		visual.set_physics_process(false)
		var length:float=3.2 if id=="dyna" else float(visual.get("body_length_m"))
		var height:float=2.2 if id=="dyna" else float(visual.get("body_height_m"))
		var width:float=1.85 if id=="dyna" else 2.0*(float(visual.get("track_center"))+float(visual.get("wheel_half_width")))
		var wheel_radius:float=0.395 if id=="dyna" else float(visual.get("wheel_radius"))
		visual.get_node("RoadContactShadow").follow_ground(visual.get("_hubs"),wheel_radius,true)
		var target:=Vector3(0,height*0.49,0)
		var names:Array[String]=["front","side","rear","top"]
		var positions:Array[Vector3]=[Vector3(0,target.y,-10),Vector3(10 if id=="bus_tilp" else -10,target.y,0),Vector3(0,target.y,10),Vector3(0,12,0)]
		for i:int in range(4):
			camera.position=positions[i]
			var up:Vector3=Vector3.UP
			if i==3:
				up=Vector3.RIGHT if id=="corsa_cicar" else (Vector3.FORWARD if id=="lancia_037" else Vector3.BACK)
			camera.look_at(target,up)
			var orthographic_size:float=maxf(height*1.14,width*1.12/1.3)
			if i==1:
				orthographic_size=maxf(height*1.14,length*1.14/1.3)
			elif i==3:
				orthographic_size=maxf(width*1.14,length*1.14/1.3) if id=="corsa_cicar" else maxf(length*1.14,width*1.14/1.3)
			camera.set_orthogonal(orthographic_size,0.1,100)
			camera.reset_physics_interpolation()
			await process_frame
			await RenderingServer.frame_post_draw
			var path:String=output.path_join(id+"-"+names[i]+".png")
			if root.get_texture().get_image().save_png(path)!=OK:
				push_error("Capture failed: "+path)
				quit(1)
				return
			print("Captured real model ",id," ",names[i])
		drive.queue_free()
		await process_frame
	quit(0)
