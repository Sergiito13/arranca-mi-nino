extends SceneTree
## Fixed route-relative matching views for Panoramax A-series. The coordinates
## are adjusted to the lane/landmarks rather than assuming GPS is survey-grade.
var output:="user://"
func _initialize()->void:call_deferred("_run")
func _run()->void:
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn")!=OK:quit(1);return
	for i:int in range(35):await physics_frame
	var scene:Node3D=current_scene
	scene.get_node("CanvasLayer").visible=false
	var vehicle:Node3D=scene.get("vehicle")
	vehicle.visible=false;vehicle.process_mode=Node.PROCESS_MODE_DISABLED
	var map:MapRoot=scene.get_node("MapSlot").get_child(0)
	var approach:Path3D=map.get_node("TrafficRoutes/lp1_approach")
	var lp1:Path3D=map.get_node("TrafficRoutes/lp1_principal")
	var camera:=Camera3D.new()
	scene.add_child(camera);camera.current=true;camera.far=12000;camera.fov=53.0
	DirAccess.make_dir_recursive_absolute(output)
	var space:=map.get_world_3d().direct_space_state
	# [label, corrected chainage, EXIF heading]. Bridge correction follows
	# visible rail ends; the GPS error is several metres in this ravine.
	var views:=[["A282",-100.4,54.0],["A286",-74.3,39.0],["A290",-50.8,42.5],["A302",-9.0,307.8],["A305",8.0,304.9],["A307",19.0,303.5],["A315",48.3,317.9],["A319",63.6,22.8]]
	var count:=0
	for row:Array in views:
		var s:float=row[1];var path:Path3D=approach if s<0.0 else lp1
		var distance:=path.curve.get_baked_length()+s if s<0.0 else s
		var loc:=path.curve.sample_baked(distance)
		var prev:=path.curve.sample_baked(maxf(0.0,distance-1.0))
		var next:=path.curve.sample_baked(minf(path.curve.get_baked_length(),distance+1.0))
		var tangent:=(next-prev).normalized()
		var lateral:=Vector3(-tangent.z,0,tangent.x).normalized()
		loc+=lateral*1.40
		var query:=PhysicsRayQueryParameters3D.create(loc+Vector3.UP*30,loc-Vector3.UP*30,WorldLayers.ROAD)
		var hit:=space.intersect_ray(query)
		if hit.is_empty():print(row[0]," missing road");continue
		camera.position=hit.position+Vector3.UP*1.65
		var yaw:=deg_to_rad(float(row[2]))
		var dir:=Vector3(sin(yaw),-0.045,-cos(yaw))
		camera.look_at(camera.position+dir,Vector3.UP)
		camera.reset_physics_interpolation()
		await process_frame;await process_frame
		await RenderingServer.frame_post_draw
		var error:=root.get_texture().get_image().save_png(output.path_join(str(row[0])+".png"))
		if error==OK:count+=1
		print(row[0]," chainage ",s," origin ",camera.position," error ",error)
	print("START REFERENCE VIEWS ",count,"/",views.size())
	quit(0 if count==views.size() else 1)
