extends SceneTree
## Run with a real renderer, --fixed-fps 60 --script ... -- --renders=DIR [--report=PATH]
## The first three frames use the session's own cameras. A separate observer
## is used only for the two optional front-quarter views of the parked bus.
const SESSION := "res://game/vehicles/tilp_phase1.tscn"
const LEAVES := ["BusDoor_F", "BusDoor_M1", "BusDoor_M2"]
var output := ""
var report_path := ""
var errors := PackedStringArray()
var report := {"entry": SESSION, "captures": [], "door_motion": {}}
var bus: VehicleDrive
var body: CharacterBody3D
var chase: Camera3D
var eyes: Camera3D
var leaves: Array[Node3D] = []
var rest: Array[Transform3D] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)


func _finish() -> void:
	report.passed = errors.is_empty()
	report.errors = errors
	if not report_path.is_empty():
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(report, "\t"))
			file.close()
		else:
			_check(false, "Cannot write " + report_path)
			report.passed = false
	print("F8_REVIEW ", JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		await process_frame
		await process_frame


func _settle(ticks: int) -> void:
	for i: int in range(ticks):
		await physics_frame


func _capture(tag: String, expected: Camera3D) -> void:
	for i: int in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	var camera := root.get_camera_3d()
	_check(camera == expected, "Unexpected camera for " + tag)
	if camera == null:
		return
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_check(false, "Empty framebuffer for " + tag)
		return
	var path := output.path_join("F8_" + tag + ".png")
	var saved := image.save_png(path)
	_check(saved == OK, "Cannot save " + path)
	var local := body.to_local(camera.global_position)
	report.captures.append({"file": path, "saved": saved == OK, "camera": str(camera.get_path()),
		"camera_local_m": [local.x, local.y, local.z], "fov_degrees": camera.fov,
		"pixels": [image.get_width(), image.get_height()], "doors_open": bus.doors_open,
		"kmh": bus.speed_kmh(), "kneel_m": bus.get("_kneel"), "frame_draw_calls": calls,
		"frame_primitives": primitives, "rendered_frame": Engine.get_frames_drawn()})


func _doors(opening: bool) -> void:
	await _press(KEY_B)
	await _settle(90)
	_check(bus.doors_open == opening, "B did not toggle doors")
	_check(bus.speed_kmh() <= 0.3, "Bus moved during boarding test")
	var states := {}
	for i: int in range(leaves.size()):
		var leaf := leaves[i]
		var pose := body.global_transform.affine_inverse() * leaf.global_transform
		var a := rest[i].basis.orthonormalized().get_rotation_quaternion()
		var b := pose.basis.orthonormalized().get_rotation_quaternion()
		var angle := rad_to_deg(a.angle_to(b))
		# Ignore vertical suspension travel when measuring door articulation.
		var displacement := (pose.origin - rest[i].origin).slide(Vector3.UP).length()
		states[str(leaf.name)] = {"rotation_deg": angle, "travel_xz_m": displacement}
		if opening:
			_check(angle > 5.0 or displacement > 0.04, "No opening motion on " + str(leaf.name))
		else:
			_check(angle < 1.0 and displacement < 0.005, "Door stayed ajar " + str(leaf.name))
	report.door_motion["open" if opening else "closed"] = states


func _quarter_camera(session: Node) -> Camera3D:
	# Check actual static occluders from the passenger side. Only this
	# temporary camera changes location. Vehicle, scenery and HUD stay put.
	var space := body.get_world_3d().direct_space_state
	var sight := PhysicsRayQueryParameters3D.new()
	sight.collision_mask = WorldLayers.STATIC_MASK
	var center := body.to_global(Vector3(0, 1.685, -2.75))
	var size := root.get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	for point: Vector3 in [Vector3(10,2.4,-16), Vector3(12,4.4,-12), Vector3(8,3,-15),
			Vector3(8,3.8,-11.3), Vector3(6,4.6,-12.5), Vector3(11,5.6,-10)]:
		var eye := body.to_global(point)
		var clear := true
		sight.from = eye
		for local: Vector3 in [Vector3(0,1.6,-8.84), Vector3(1.27,0.6,-7.95),
				Vector3(1.27,1.5,-2), Vector3(1.27,0.65,3.20), Vector3(1.27,2.85,3.20)]:
			sight.to = body.to_global(local)
			if not space.intersect_ray(sight).is_empty():
				clear = false
				break
		if not clear:
			continue
		# Fit the complete envelope in perspective including the mirror tips.
		var aim := center
		var tangent := 0.0
		for pass_index: int in range(2):
			var basis := Basis.looking_at((aim-eye).normalized(), Vector3.UP)
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for x: float in [-1.57, 1.57]:
				for y: float in [0.0, 3.37]:
					for z: float in [-8.84, 3.34]:
						var p := basis.inverse() * (body.to_global(Vector3(x,y,z)) - eye)
						var projection := Vector2(p.x,p.y) / maxf(0.01,-p.z)
						lo = lo.min(projection)
						hi = hi.max(projection)
			if pass_index == 0:
				var mid := 0.5 * (hi+lo)
				aim += (basis.x*mid.x + basis.y*mid.y) * eye.distance_to(aim)
			else:
				tangent = maxf(maxf(-lo.x,hi.x)/(aspect*0.69), maxf(-lo.y,hi.y)/0.52)
		var camera := Camera3D.new()
		camera.name = "ReviewFrontQuarter"
		camera.cull_mask = chase.cull_mask
		camera.fov = rad_to_deg(2.0 * atan(tangent))
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		session.add_child(camera)
		camera.look_at_from_position(eye, aim + Vector3.UP * 0.5, Vector3.UP)
		camera.make_current()
		return camera
	return null


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--renders="):
			output = arg.trim_prefix("--renders=")
		if arg.begins_with("--report="):
			report_path = arg.trim_prefix("--report=")
	_check(output.is_absolute_path() and DirAccess.dir_exists_absolute(output), "Expected --renders=existing_directory")
	_check(DisplayServer.get_name() != "headless", "Screenshots require a real renderer")
	_check(Engine.physics_ticks_per_second == 60, "Expected 60 Hz")
	if not errors.is_empty():
		_finish()
		return
	var status := change_scene_to_file(SESSION)
	if status != OK:
		_check(false, "Cannot launch " + SESSION)
		_finish()
		return
	await scene_changed
	var session := current_scene
	bus = session.get("vehicle") as VehicleDrive
	if bus == null or bus.body == null:
		_check(false, "No active session vehicle")
		_finish()
		return
	body = bus.body as CharacterBody3D
	chase = session.get_node_or_null("ChaseRig/SpringArm/Camera3D") as Camera3D
	eyes = body.get_node_or_null("DriverCamera") as Camera3D
	_check(bus.config.vehicle_id == &"bus_tilp_1a1", "Unexpected vehicle")
	_check(eyes != null and chase != null, "Missing session cameras")
	if not errors.is_empty():
		_finish()
		return
	await _settle(90)
	var spawn := body.global_position
	report.spawn_xyz = [spawn.x, spawn.y, spawn.z]
	report.map = str(session.get("active_map").name)
	report.renderer = RenderingServer.get_current_rendering_method()
	report.counter_scope = "Whole rendered frame, including scenery and HUD"
	_check(body.is_on_floor() and bus.speed_kmh() <= 0.3 and not bus.doors_open, "Unsettled spawn")
	for name: String in LEAVES:
		var leaf := body.find_child(name, true, false) as Node3D
		_check(leaf != null, "Missing door pivot " + name)
		if leaf:
			leaves.append(leaf)
			rest.append(body.global_transform.affine_inverse() * leaf.global_transform)
	await _capture("exterior",chase)
	await _press(KEY_V)
	await _capture("driver",eyes)
	await _doors(true)
	await _press(KEY_V)
	await _capture("return",chase)
	await physics_frame
	var observer := _quarter_camera(session)
	report.quarter_view = "clear" if observer else "blocked by map"
	if observer:
		await _capture("doors",observer)
	await _doors(false)
	if observer:
		await _capture("front",observer)
		chase.make_current()
		observer.queue_free()
		await process_frame
	_check(root.get_camera_3d() == chase, "Exterior camera not restored")
	report.displacement_m = spawn.distance_to(body.global_position)
	_check(report.displacement_m < 0.1, "Bus drifted from parking spot")
	_finish()
