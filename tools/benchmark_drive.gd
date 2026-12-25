extends SceneTree
## Reproducible physical-GPU driving benchmark. No user save or settings writes.
var scene: Node
var map: Node
var truck: Node
var camera: Node
var body: CharacterBody3D
var duration_ms: int = 6500
var fps_cap: int = 144
var msaa: int = 0
var vsync: bool = false
var viewport_size := Vector2i(1920,1080)
var output: String = ""
var results: Array[Dictionary] = []

func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A physical rendering device is required"); quit(2); return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			duration_ms = clampi(int(arg.trim_prefix("--seconds=")), 5, 120) * 1000
		elif arg.begins_with("--cap="):
			fps_cap = clampi(int(arg.trim_prefix("--cap=")), 30, 240)
		elif arg.begins_with("--msaa="):
			msaa = clampi(int(arg.trim_prefix("--msaa=")), 0, 2)
		elif arg == "--vsync":
			vsync = true
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn") != OK: quit(1);return
	await process_frame
	await process_frame
	scene=current_scene
	map=scene.get("active_map")
	truck=scene.get("vehicle")
	body=truck.body
	camera=scene.get_node("ChaseRig")
	scene.set_physics_process(false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size=viewport_size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	root.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][msaa]
	Engine.max_fps=fps_cap
	for spec: Array in [["time_low","lp1_principal",900.0],["angustias","lp120_puerto",70.0],["puerto","lp120_puerto",1900.0]]:
		var path: Path3D=map.get_node_or_null("TrafficRoutes/"+spec[1])
		if path == null: continue
		var distance: float=spec[2]
		var first:=_lane(path,distance)
		var heading:=_lane(path,distance+3)-first
		heading.y=0
		truck.reset_to(Transform3D(Basis.looking_at(heading.normalized()),first+Vector3.UP*0.35))
		camera.snap_to_target()
		truck.set_controls(0,0,0)
		for index: int in range(25): await physics_frame
		camera.snap_to_target()
		var start:=Time.get_ticks_usec()
		var previous:=start
		var samples:Array[float]=[]
		var speed_sum:=0.0
		var draws:=0.0
		var tris:=0.0
		var walls:=0
		var airborne:=0
		var elapsed:=0.0
		var origin: Vector3=truck.vehicle_transform().origin
		while Time.get_ticks_usec()-start<duration_ms*1000:
			var pose:Transform3D=truck.vehicle_transform()
			var closest:=INF
			var best:=distance
			for i: int in range(-2,9):
				var s:=clampf(distance+i*0.75,0.0,path.curve.get_baked_length())
				var p:=_lane(path,s)
				var d:=Vector2(p.x-pose.origin.x,p.z-pose.origin.z).length_squared()
				if d<closest:closest=d;best=s
			distance=best
			var aim:=_lane(path,distance+6.0)-pose.origin;aim.y=0
			var forward:Vector3=-pose.basis.z;forward.y=0
			var angle:=forward.normalized().signed_angle_to(aim.normalized(),Vector3.UP)
			var brake:=0.18 if truck.speed_kmh()>24.0 else 0.0
			truck.set_controls(0.40 if brake==0 else 0.0,brake,clampf(-angle*2.35,-1,1))
			await process_frame
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			var dt:float=(now-previous)/1000.0
			previous=now
			if now-start>1000000:
				samples.append(dt);elapsed+=dt
				speed_sum+=truck.speed_kmh()
				draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				tris+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				if body.is_on_wall():walls+=1
				if not body.is_on_floor():airborne+=1
		truck.set_controls(0,1,0)
		samples.sort()
		var n:=samples.size()
		var row: Dictionary = {"zone":spec[0],"res":[root.size.x,root.size.y],"cap":fps_cap,"msaa":msaa,"vsync":vsync,"fps":n*1000.0/elapsed,"p95_ms":samples[floori((n-1)*0.95)],"p99_ms":samples[floori((n-1)*0.99)],"max_ms":samples[-1],"distance_m":truck.vehicle_transform().origin.distance_to(origin),"speed_kmh":speed_sum/n,"walls_frames":walls,"air_frames":airborne,"draw_calls":draws/n,"primitives":tris/n,"cargo":truck.cargo.count(),"condition":truck.condition_percent(),"active_cells":scene.plant_sectors.active_count(),"far_cells":scene.plant_sectors.far_count(),"total_cells":scene.plant_sectors.sector_count(),"static_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,"video_mem_mib":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0}
		results.append(row)
		print("BENCH_DRIVE "+JSON.stringify(row))
	var result_code: int = 0 if not results.is_empty() else 1
	if not output.is_empty():
		var target: String = output if output.is_absolute_path() else "res://".path_join(output)
		var file := FileAccess.open(target,FileAccess.WRITE)
		if file == null:
			push_error("Could not write benchmark JSON: " + target)
			result_code = 1
		else:
			file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"data":results},"  "))
			file.close()
	# Exercise the real session exit and avoid keeping diagnostic references.
	root.get_node("SceneLoader").return_to_menu()
	scene=null;map=null;truck=null;camera=null;body=null
	for i:int in range(10):await process_frame
	quit(result_code)

func _lane(p: Path3D,s: float) -> Vector3:
	var curve:=p.curve
	var point:=p.to_global(curve.sample_baked(clampf(s,0.0,curve.get_baked_length())))
	var direction:=p.to_global(curve.sample_baked(minf(curve.get_baked_length(),s+1.0)))-p.to_global(curve.sample_baked(maxf(0.0,s-1.0)))
	direction.y=0
	direction=direction.normalized()
	return point+Vector3(-direction.z,0,direction.x)*1.45
