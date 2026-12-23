extends SceneTree

## Graphical end-to-end startup smoke. Starts the configured application
## scene, sends desktop keyboard events and reads the real rendered viewport.
## No preview cards, direct gameplay startup or saves.
var _output: String = "user://"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	var entry: String = String(ProjectSettings.get_setting("application/run/main_scene"))
	if entry != "res://game/ui/title_screen.tscn" or change_scene_to_file(entry) != OK:
		_fail("The configured app entry must be the title screen")
		return
	await process_frame
	await process_frame
	for i: int in range(5): await process_frame
	if not _is_scene(&"TitleScreen"):
		_fail("Title was skipped")
		return
	await _capture("01-title")
	await _key(KEY_SPACE)
	await process_frame
	await process_frame
	if not _is_scene(&"Main"):
		_fail("Title did not lead into the main menu")
		return
	var menu: Node = current_scene
	var play: Button = menu.get_node("%NewGameButton")
	if not play.has_focus():
		await _key(KEY_DOWN)
	if not play.has_focus():
		_fail("New Game was not reached by keyboard navigation")
		return
	await _capture("02-menu")
	await _key(KEY_ENTER)
	var observed: Array[int] = []
	var load_captured: bool = false
	var hundred_rendered: bool = false
	for i: int in range(900):
		await RenderingServer.frame_post_draw
		if _is_scene(&"LoadingScreen"):
			var bar: ProgressBar = current_scene.get_node("%Progress")
			var value: int = roundi(bar.value)
			if not observed.is_empty() and value < observed.back():
				_fail("Actual progress moved backwards")
				return
			if observed.is_empty() or observed.back() != value:
				observed.append(value)
			if current_scene.get_node("%Landscape").texture == null or current_scene.get_node("%Destination").text == GameText.LOADING_PREVIEW:
				_fail("Loading screen must show real content, not a preview")
				return
			if value > 0 and value < 100 and not load_captured:
				_save_viewport("03-loading")
				load_captured = true
			if value == 100:
				hundred_rendered = true
				if not load_captured:
					_save_viewport("03-loading")
					load_captured = true
		elif _is_scene(&"DrivingSession"):
			break
		await process_frame
	if not _is_scene(&"DrivingSession") or not hundred_rendered or not load_captured or 0 not in observed:
		_fail("An actual displayed loading frame, start and completion are required: %s" % str(observed))
		return
	var map: MapRoot = current_scene.get("active_map") as MapRoot
	var drive: VehicleDrive = current_scene.get("vehicle") as VehicleDrive
	var hud: Control = current_scene.get_node("CanvasLayer/HUD") as Control
	if map == null or map.manifest.map_id != &"subida_al_time" or drive == null or not hud.is_visible_in_tree() or not bool(root.get_node("GameState").get("is_driving")):
		_fail("The Time map, vehicle and visible HUD must be present on entry")
		return
	await physics_frame
	var start: Vector3 = drive.vehicle_transform().origin
	Input.action_press(&"accelerate")
	for tick: int in range(75): await physics_frame
	Input.action_release(&"accelerate")
	var end: Vector3 = drive.vehicle_transform().origin
	var distance: float = Vector2(end.x-start.x,end.z-start.z).length()
	if distance < 1.0 or drive.speed_kmh()<1.0 or end.y < start.y-1.0:
		_fail("Vehicle failed to move on the road")
		return
	await _capture("04-driving")
	print("Startup OK: TitleScreen > Main > LoadingScreen > DrivingSession; rendered real progress ",observed,"; vehicle moved ",distance," m at ",drive.speed_kmh()," km/h")
	quit(0)

func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode=code
	press.pressed=true
	Input.parse_input_event(press)
	await process_frame
	var release := InputEventKey.new()
	release.keycode=code
	Input.parse_input_event(release)
	await process_frame

func _is_scene(name: StringName) -> bool:
	return current_scene != null and current_scene.name == name

func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	_save_viewport(name)

func _save_viewport(name: String) -> void:
	var image: Image=root.get_texture().get_image()
	var path: String=_output.path_join(name+".png")
	if image == null or image.is_empty() or image.save_png(path)!=OK:
		_fail("Cannot capture "+path)
	else:
		print("Captured real viewport ",path)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
