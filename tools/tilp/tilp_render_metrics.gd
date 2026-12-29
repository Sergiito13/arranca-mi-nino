extends SceneTree
## Isolated GPU measurement. No route, HUD, other vehicles, shadow pass or
## physics steps. Use the same camera and light for raw and batched geometry.
const RAW := preload("res://game/vehicles/tilp_1a1.glb")
const BUS := preload("res://game/vehicles/bus_tilp_1a1.tscn")
var report := {}
var camera := Camera3D.new()
var output := ""
var report_path := ""
var errors := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _measure(label: String, distance: float) -> void:
	var target := Vector3(0, 1.65, -2.75)
	var angle := Vector3(0.82, 0.195, -1.0).normalized()
	camera.look_at_from_position(target + angle * distance, target)
	for i: int in range(6):
		await process_frame
		await RenderingServer.frame_post_draw
	var calls := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var tris := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	report[label] = {"distance_m": distance, "draw_calls": calls, "primitives": tris,
		"total_frame_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	if label == "game_near" and not output.is_empty():
		var image := root.get_texture().get_image()
		if image.save_png(output.path_join("F8_isolated.png")) != OK:
			errors.append("Could not save isolated view")

func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--renders="):
			output = arg.trim_prefix("--renders=")
		if arg.begins_with("--report="):
			report_path = arg.trim_prefix("--report=")
	if DisplayServer.get_name() == "headless":
		push_error("A GPU renderer is required for this measurement")
		quit(1)
		return
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("e6e1d8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff9ee")
	env.ambient_light_energy = 0.57
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 134, 0)
	sun.light_energy = 1.15
	root.add_child(sun)
	root.add_child(camera)
	camera.fov = 33.0
	camera.make_current()
	report.renderer = RenderingServer.get_current_rendering_method()
	report.pixels = [root.size.x,root.size.y]
	await _measure("empty", 16.0)
	var raw := RAW.instantiate()
	root.add_child(raw)
	await _measure("glb_near", 16.0)
	raw.free()
	var bus := BUS.instantiate()
	root.add_child(bus)
	bus.set_physics_process(false)
	camera.make_current()
	await _measure("game_near", 16.0)
	await _measure("game_medium", 64.0)
	await _measure("game_far", 145.0)
	if report.game_near.draw_calls >= report.glb_near.draw_calls:
		errors.append("Seat instancing did not reduce visible calls")
	if not (report.game_near.draw_calls > report.game_medium.draw_calls and
			report.game_medium.draw_calls > report.game_far.draw_calls and report.game_far.draw_calls > report.empty.draw_calls):
		errors.append("Unexpected draw calls by range")
	if not (report.game_near.primitives > report.game_far.primitives and report.game_far.primitives > report.empty.primitives):
		errors.append("Unexpected visible detail by range")
	report.errors = errors
	report.passed = errors.is_empty()
	if not report_path.is_empty():
		var file := FileAccess.open(report_path, FileAccess.WRITE)
		if file == null:
			push_error("Cannot write " + report_path)
			quit(1)
			return
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("TILP GPU ", JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)
