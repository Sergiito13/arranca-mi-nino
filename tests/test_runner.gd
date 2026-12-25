extends SceneTree

var _failures: int = 0
var _checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)

func _run() -> void:
	var version: Dictionary = Engine.get_version_info()
	_check(version["major"] == 4 and version["minor"] == 7 and version["patch"] == 2 and version["status"] == "stable" and version["build"] == "official" and String(version["hash"]).begins_with("ed1daf0bf"), "Godot version differs from the project pin: %s" % str(version))
	for action: StringName in [&"accelerate", &"brake", &"steer_left", &"steer_right", &"reset_vehicle", &"return_to_menu"]:
		_check(InputMap.has_action(action), "Missing InputMap action: %s" % action)
	_check(String(ProjectSettings.get_setting("application/run/main_scene")) == "res://game/ui/title_screen.tscn", "Application starts at title")
	var main_scene: PackedScene = load("res://game/main.tscn")
	_check(main_scene != null, "Main scene must load")
	_test_save()
	_test_map()
	await _test_title()
	await _test_settings()
	await _test_loading_previews()
	await _test_hud_preview()
	await _test_performance_panel()
	await _test_menu()
	print("Phase 0: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)

func _test_save() -> void:
	var record: Dictionary = SaveCodec.defaults()
	_check(SaveCodec.decode(SaveCodec.encode(record)) == record, "Versioned save round trip")
	_check(SaveCodec.decode('{"version":2,"money":0,"delivered_bananas":0}').is_empty(), "Unknown save version must be rejected")
	_check(SaveCodec.decode('{"version":1,"money":-1,"delivered_bananas":0}').is_empty(), "Negative counter must be rejected")
	_check(SaveCodec.decode("not JSON").is_empty(), "Malformed save must be rejected")
	var path: String = "user://phase0-test-%s.json" % Time.get_ticks_usec()
	_check(SaveStore.write(path, record) == OK, "Write isolated save")
	_check(SaveStore.read(path) == record, "Read isolated save")
	record["money"] = 25
	_check(SaveStore.write(path, record) == OK, "Replace isolated save")
	_check(SaveStore.read(path) == record, "Read updated isolated save")
	_check(SaveStore.write(path, {"version": 999}) == ERR_INVALID_DATA, "Reject unknown version")
	_check(SaveStore.read(path) == record, "Invalid write must preserve old save")
	DirAccess.remove_absolute(path)

func _test_title() -> void:
	var title_path: String = ProjectSettings.get_setting("application/run/main_scene")
	_check(title_path == "res://game/ui/title_screen.tscn", "Game boots into the title scene")
	_check(change_scene_to_file(title_path) == OK, "Title scene opens")
	await process_frame
	await process_frame
	var title: Control = current_scene as Control
	_check(title != null and title.name == &"TitleScreen", "Title scene is active")
	if title == null or title.name != &"TitleScreen":
		return
	var prompt: Button = title.get_node("%ContinuePrompt")
	_check(prompt.text == GameText.PRESS_ANY_BUTTON, "Title has native Spanish prompt")
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	_check(not bool(title.call("_is_continue_input", motion)), "Pointer motion never skips title")
	var release: InputEventKey = InputEventKey.new()
	release.keycode = KEY_ENTER
	_check(not bool(title.call("_is_continue_input", release)), "Key release never skips title")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_check(bool(title.call("_is_continue_input", click)), "Mouse click opens title gate")
	var joy: InputEventJoypadButton = InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_A
	joy.pressed = true
	_check(bool(title.call("_is_continue_input", joy)), "Joypad button opens title gate")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	Input.parse_input_event(release)
	_check(current_scene != null and current_scene.name == &"Main", "Actual keyboard press transitions to main menu")
func _test_settings() -> void:
	var baseline: Dictionary = VideoConfig.defaults()
	_check(VideoConfig.validate(baseline) == baseline, "Video defaults are valid")
	var invalid: Dictionary = baseline.duplicate()
	invalid["brightness"] = -1
	_check(VideoConfig.validate(invalid).is_empty(), "Reject invalid brightness")
	invalid = baseline.duplicate()
	invalid["fps"] = 999
	_check(VideoConfig.validate(invalid).is_empty(), "Reject invalid FPS cap")
	invalid = baseline.duplicate()
	invalid["version"] = 2
	_check(VideoConfig.validate(invalid).is_empty(), "Reject unknown video settings version")
	var path: String = "user://video-test-%s.json" % Time.get_ticks_usec()
	_check(VideoConfig.write(path, baseline) == OK and VideoConfig.read(path) == baseline, "Video config round trips independently of progress")
	_check(VideoConfig.write(path, invalid) == ERR_INVALID_DATA and VideoConfig.read(path) == baseline, "Invalid config preserves previous record")
	_check(change_scene_to_file("res://game/main.tscn") == OK, "Menu available before settings")
	await process_frame
	await process_frame
	var button: Button = current_scene.get_node("%SettingsButton")
	button.pressed.emit()
	await process_frame
	await process_frame
	var screen: Control = current_scene as Control
	_check(screen != null and screen.name == &"SettingsScreen", "Settings opens native screen from menu")
	if screen == null or screen.name != &"SettingsScreen":
		DirAccess.remove_absolute(path)
		return
	_check(screen.get("active_tab") == 1 and screen.get_node("%VideoPage").visible, "Video is the initial functional tab")
	for tab_name: String in ["GameTab", "AudioTab", "ControlsTab", "AccessTab"]:
		var tab: Button = screen.get_node("%" + tab_name)
		tab.pressed.emit()
		_check(screen.get_node("%PlaceholderPage").visible and not screen.get_node("%VideoPage").visible, "Honest placeholder: " + tab_name)
	(screen.get_node("%VideoTab") as Button).pressed.emit()
	var preferences: Node = root.get_node("VideoPreferences")
	var previous: Dictionary = preferences.get("current").duplicate()
	var mode: VideoStepper = screen.get_node("%Mode")
	var resolution: VideoStepper = screen.get_node("%Resolution")
	if mode.index == 0:
		mode.step(1)
	_check(resolution.focus_mode == Control.FOCUS_NONE, "Fullscreen uses native display resolution")
	mode.step(1)
	_check(resolution.focus_mode != Control.FOCUS_NONE, "Windowed resolution can be selected")
	var fps: VideoStepper = screen.get_node("%Fps")
	fps.step(1)
	var slider: HSlider = screen.get_node("%Brightness")
	slider.value = 70
	_check(preferences.get("current") == previous, "Draft settings do not alter active preferences")
	screen.set("save_path", path)
	(screen.get_node("%ApplyButton") as Button).pressed.emit()
	var saved: Dictionary = VideoConfig.read(path)
	_check(saved.get("brightness") == 70 and saved.get("fps") == VideoConfig.FPS_LIMITS[fps.index], "Apply persists selected video values")
	_check(Engine.max_fps == int(saved["fps"]), "FPS cap reaches engine")
	var dimmer: ColorRect = preferences.get("_dimmer") as ColorRect
	_check(is_equal_approx(dimmer.color.a, 0.3), "Brightness reaches actual persistent viewport overlay")
	_check(root.msaa_3d == preferences.QUALITY_MODES[int(saved["quality"])], "Graphics preset reaches viewport MSAA")
	(screen.get_node("%ResetButton") as Button).pressed.emit()
	_check(VideoConfig.read(path) == saved and int(slider.value) == 100, "Reset changes draft only")
	preferences.apply_runtime(previous)
	DirAccess.remove_absolute(path)
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	await process_frame
	await process_frame
	var release: InputEventKey = InputEventKey.new()
	release.keycode = KEY_ESCAPE
	Input.parse_input_event(release)
	_check(current_scene != null and current_scene.name == &"Main", "Esc returns to native main menu")
func _test_loading_previews() -> void:
	_check(LoadingCatalog.count() == 4, "Four approved loading landscapes")
	var ids: Array[StringName] = []
	for index: int in range(LoadingCatalog.count()):
		var card: LoadingCard = LoadingCatalog.card(index)
		_check(card != null and card.artwork != null and not card.headline.is_empty() and not card.tip.is_empty(), "Loading card has actual art, location and tip")
		if card != null:
			ids.append(card.card_id)
	var unique_ids: Dictionary = {}
	for id: StringName in ids:
		unique_ids[id] = true
	_check(unique_ids.size() == 4, "Loading card IDs are unique")
	var invalid_job: ResourceLoadJob = ResourceLoadJob.new()
	_check(invalid_job.begin(["res://game/not_a_real_scene.tscn"]) == ERR_FILE_NOT_FOUND and not invalid_job.complete, "Invalid scene rejects before threaded loading")
	invalid_job = null
	_check(change_scene_to_file("res://game/ui/loading_screen.tscn") == OK, "Loading layout can be inspected without entering gameplay")
	await process_frame
	await process_frame
	var view: Control = current_scene as Control
	_check(view != null and view.name == &"LoadingScreen", "Native loading scene is active")
	if view == null or view.name != &"LoadingScreen":
		return
	view.call("present_preview", 0, 0.0)
	var bar: ProgressBar = view.get_node("%Progress")
	var truck: TextureRect = view.get_node("%Truck")
	var before: float = truck.position.x
	view.call("present_preview", 2, 0.65)
	_check((view.get("active_card") as LoadingCard).card_id == &"fajana" and is_equal_approx(bar.value, 65.0), "Preview swaps real art and reports selected sample")
	_check(truck.position.x > before and view.get_node("%Percent").text == "65 %", "Truck follows displayed progress")
	view.call("present_preview", 3, 1.5)
	_check(is_equal_approx(bar.value, 100.0) and view.get_node("%Destination").text == GameText.LOADING_PREVIEW, "Preview clamps progress and is explicitly labelled")
func _test_hud_preview() -> void:
	_check(is_zero_approx(HudGeometry.heading_deg(Transform3D.IDENTITY)), "Identity points geographically north")
	_check(is_equal_approx(HudGeometry.heading_deg(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3.ZERO)), 90.0), "East is 90 degrees")
	_check(is_equal_approx(HudGeometry.heading_deg(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)), 270.0), "West is 270 degrees")
	var intersection: PackedVector2Array = HudGeometry.clip_segment(Vector2(-20, 0), Vector2(20, 0), 10)
	_check(intersection.size() == 2 and intersection[0].is_equal_approx(Vector2(-10, 0)) and intersection[1].is_equal_approx(Vector2(10, 0)), "Map clips road crossing disk with both endpoints outside")
	_check(HudGeometry.clip_segment(Vector2(-20, 20), Vector2(20, 20), 10).is_empty(), "Map does not draw a remote segment")
	_check(HudGeometry.cardinal(279.0) == "O" and HudGeometry.cardinal(359.0) == "N", "Spanish cardinal heading wraps correctly")
	_check(HudGeometry.clip_segment(Vector2.ZERO, Vector2.ONE, 0).is_empty(), "Invalid map radius is rejected")
	_check(change_scene_to_file("res://game/ui/hud_preview.tscn") == OK, "HUD artwork review uses independent scene")
	await process_frame
	await process_frame
	var view: Control = current_scene as Control
	if view == null or view.name != &"HudPreview":
		_check(false, "HUD preview scene is missing")
		return
	var hud: Control = view.get_node("HUD")
	_check(bool(hud.get("preview_mode")) and hud.get_node("%Hint").text == GameText.HUD_PREVIEW, "Fixture data explicitly labeled preview")
	_check(hud.get_node("%Speed").text == "48" and hud.get_node("%Gear").text == "3", "Preview shows example speed and gear")
	_check(hud.get_node("%VehicleBar").value == 86.0 and hud.get_node("%CargoBar").value == 72.0, "Example status bars native and bounded")
	_check(hud.get_node("%LossAlert").visible and hud.get_node("%SpeedLimit").visible, "Example cargo loss and speed limit only displayed in review")
func _test_menu() -> void:
	_check(change_scene_to_file("res://game/main.tscn") == OK, "Open menu")
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"Main", "Menu active")
	if current_scene == null:
		return
	var menu: Control = current_scene as Control
	var continue_button: MenuOption = menu.get_node("%ContinueButton")
	var new_game: MenuOption = menu.get_node("%NewGameButton")
	var load_game: MenuOption = menu.get_node("%LoadGameButton")
	var settings: MenuOption = menu.get_node("%SettingsButton")
	var credits: MenuOption = menu.get_node("%CreditsButton")
	var quit_button: MenuOption = menu.get_node("%QuitButton")
	var options: Array[MenuOption] = [continue_button, new_game, load_game, settings, credits, quit_button]
	var expected: Array[String] = [GameText.CONTINUE_GAME, GameText.NEW_GAME, GameText.LOAD_GAME, GameText.SETTINGS, GameText.CREDITS, GameText.EXIT_GAME]
	for index: int in range(options.size()):
		_check(options[index].text == expected[index] and options[index].icon != null, "Native menu option: " + expected[index])
	var saved: bool = not root.get_node("SaveSystem").load_progress().is_empty()
	var initial: MenuOption = continue_button if saved else new_game
	_check(initial.has_focus() and initial.highlighted, "Initial focus selects a playable option")
	var status: Label = menu.get_node("%Status")
	if not saved:
		continue_button.pressed.emit()
		_check(status.text == GameText.NO_SAVE_LONG, "Continue refuses a missing save")
		load_game.pressed.emit()
		_check(current_scene == menu and not status.text.is_empty(), "Load does not create a fake save or enter gameplay")
	credits.pressed.emit()
	var credits_dialog: AcceptDialog = menu.get_node("%CreditsDialog")
	_check(credits_dialog.visible and credits_dialog.dialog_text.contains("OpenStreetMap"), "Credits opens actual source attribution")
	credits_dialog.hide()
	quit_button.pressed.emit()
	var quit_dialog: ConfirmationDialog = menu.get_node("%QuitDialog")
	_check(quit_dialog.visible, "Exit requests confirmation")
	quit_dialog.hide()
	continue_button.grab_focus()
	await process_frame
	var down: InputEventKey = InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	Input.parse_input_event(down)
	await process_frame
	down.pressed = false
	Input.parse_input_event(down)
	_check(new_game.has_focus() and new_game.highlighted and not continue_button.highlighted, "Arrow navigation moves the brush with focus")
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await process_frame
	var enter_release: InputEventKey = InputEventKey.new()
	enter_release.keycode = KEY_ENTER
	Input.parse_input_event(enter_release)
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"LoadingScreen", "New game enters native loading scene before driving")
	var saw_loading: bool = current_scene != null and current_scene.name == &"LoadingScreen"
	var max_progress: float = 0.0
	# Threaded map load is IO-bound; count wall time, not render frames.
	var new_game_deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < new_game_deadline:
		if current_scene != null and current_scene.name == &"DrivingSession":
			break
		if current_scene != null and current_scene.name == &"LoadingScreen":
			saw_loading = true
			var loaded_bar: ProgressBar = current_scene.get_node("%Progress")
			max_progress = maxf(max_progress, loaded_bar.value)
		await process_frame
	_check(saw_loading and max_progress >= 100.0, "Real threaded load reaches complete before changing scenes")
	_check(current_scene != null and current_scene.name == &"DrivingSession", "Play opens driving session")
	if current_scene == null or current_scene.name != &"DrivingSession":
		return
	var map: MapRoot = current_scene.get_node("MapSlot").get_child(0) as MapRoot
	_check(map != null and map.validation_errors().is_empty(), "Session attaches a compatible map")
	_check(root.get_node("GameState").get("is_driving") == true, "Session state becomes active")
	if map != null:
		await _test_time_map(current_scene, map)
	var back: Button = current_scene.get_node("CanvasLayer/HUD/Info/BackButton")
	back.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"Main", "Back returns to menu")
	_check(root.get_node("GameState").get("is_driving") == false, "Session state ends")
	# Verify a real validated V1 record in memory without touching the user's save.
	var loader: Node = root.get_node("SceneLoader")
	_check(loader.resume_driving({}) == ERR_INVALID_DATA and not loader.has_pending_load(), "Invalid resume cannot launch")
	var record: Dictionary = SaveCodec.defaults()
	record["money"] = 25
	_check(loader.resume_driving(record) == OK, "Valid resume requests the common loading path")
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"LoadingScreen", "Continue renders loading before gameplay")
	var resume_max: float = 0.0
	# Threaded map load is IO-bound; count wall time, not render frames.
	var load_deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < load_deadline:
		if current_scene != null and current_scene.name == &"DrivingSession": break
		if current_scene != null and current_scene.name == &"LoadingScreen":
			resume_max = maxf(resume_max,float(current_scene.get_node("%Progress").value))
		await process_frame
	_check(current_scene != null and current_scene.name == &"DrivingSession" and resume_max >= 100.0, "Resume enters driving only after resources finish")
	_check(root.get_node("GameState").session_progress() == record, "Continue restores the saved counters")
	loader.return_to_menu()
	await process_frame
	await process_frame
	# Keep the synthetic fixture independent of real map geometry.
	_check(root.get_node("SceneLoader").start_driving(preload("res://game/world/test_track.tscn")) == OK, "Synthetic test track can still be selected")
	await process_frame
	await process_frame
	if current_scene == null or current_scene.name != &"DrivingSession":
		_check(false, "Synthetic driving session is missing")
		return
	map = current_scene.get_node("MapSlot").get_child(0) as MapRoot
	await _test_drive(current_scene, map)

func _test_time_map(session: Node, map: MapRoot) -> void:
	_check(map.manifest.map_id == &"subida_al_time" and map.manifest.is_geographic, "Menu selects the reconstructed geographic map")
	_check(is_equal_approx(map.manifest.scale_factor, 1.0), "Runtime scene declares measured scale 1:1")
	var route: Path3D = map.get_node("TrafficRoutes/lp1_principal") as Path3D
	_check(route != null and route.curve.point_count >= 1556, "Resampled geographic route retains source detail")
	var spawn: Vector3 = map.player_start().global_position
	var title: Label = session.get_node("CanvasLayer/HUD/Info/Title")
	_check(title.text == GameText.TIME_ROUTE, "HUD labels the Time map")
	var hud: Control = session.get_node("CanvasLayer/HUD")
	var minimap: HudMinimap = hud.get_node("%Minimap") as HudMinimap
	var approach: Path3D = map.get_node_or_null("TrafficRoutes/lp1_approach") as Path3D
	_check(approach != null and approach.curve != null and approach.curve.point_count > 1, "Parking approach has a real route for the minimap")
	var angustias: Path3D = map.get_node_or_null("TrafficRoutes/lp120_angustias") as Path3D
	_check(angustias != null and angustias.curve != null and angustias.curve.point_count > 100, "Las Angustias access has geographical minimap data")
	var port: Path3D = map.get_node_or_null("TrafficRoutes/lp120_puerto") as Path3D
	_check(port != null and port.curve != null and port.curve.get_baked_length() > 2100.0, "Puerto de Tazacorte route reaches the marina")
	var expected_points: int = 0
	for child: Node in map.get_node("TrafficRoutes").get_children():
		var path := child as Path3D
		if path != null and path.curve != null and path.curve.point_count > 1:
			expected_points += mini(path.curve.point_count, HudMinimap.MAX_ROUTE_POINTS)
	_check(minimap != null and minimap.route_point_count() == expected_points, "Live compass reads all delivered Path3D routes rather than preview geography")
	_check(hud.get_node("%Heading").text.ends_with("°"), "Actual heading rendered from vehicle transform")
	_check(not hud.get_node("%LossAlert").visible and not hud.get_node("%SpeedLimit").visible, "No fictional cargo loss or speed limit emitted in actual game")
	_check(not hud.get_node("%TempMarker").visible, "Unmodelled engine temperature remains unavailable")
	_check(hud.get_node("%MissionExample").text == GameText.HUD_MISSION_EXAMPLE and hud.get_node("%StatusExample").text == GameText.HUD_STATUS_LIVE, "Only unfinished mission data remains labelled as an example")
	_check(hud.get_node("Metrics").scale.is_equal_approx(Vector2(0.77, 0.77)) and hud.get_node("SpeedPanel").scale.is_equal_approx(Vector2(0.77, 0.77)), "Only lower-right dashboard is compacted by 23 percent")
	var drive: VehicleDrive = session.get_node_or_null("WhiteTruck") as VehicleDrive
	_check(drive != null and drive.is_configured(), "Real map spawns the existing vehicle")
	if drive == null:
		return
	await physics_frame
	var audio: Node = drive.body.get_node("VehicleAudio")
	var dial: HudDial = hud.get_node("%Dial") as HudDial
	_check(hud.get_node("%Gear").text == str(audio.call("engine_gear")) and hud.get_node("%RPMInfo").text == GameText.HUD_RPM_LIVE % roundi(float(audio.call("engine_rpm"))), "Live HUD immediately observes the same engine model as the sound")
	_check(is_equal_approx(dial.scale_max, 4.0) and is_equal_approx(dial.redline, float(audio.call("engine_rpm_limit")) / 1000.0), "Live tachometer uses the model's limit, not the artwork scale")
	# Query delivered colliders, not just visual meshes or manifest values.
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var ray_from: Vector3 = spawn + Vector3.UP * 30.0
	var ray_to: Vector3 = spawn - Vector3.UP * 30.0
	var road_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_to, WorldLayers.ROAD))
	var terrain_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_to, WorldLayers.TERRAIN))
	var road_mesh: CollisionShape3D = map.get_node("Geometry/Roads/LP1/Collision")
	var terrain_meshes: int = 0
	var terrain_valid: bool = true
	for child: Node in map.get_node("Geometry/Terrain").get_children():
		if child is StaticBody3D:
			terrain_meshes += 1
			var collider: CollisionShape3D = child.get_node_or_null("Collision") as CollisionShape3D
			terrain_valid = terrain_valid and collider != null and not collider.disabled and collider.shape is ConcavePolygonShape3D and (collider.shape as ConcavePolygonShape3D).get_faces().size() > 0
	_check(road_mesh.shape is ConcavePolygonShape3D and (road_mesh.shape as ConcavePolygonShape3D).get_faces().size() > 0, "Road is supplied as a continuous triangle collider")
	_check(terrain_meshes > 0 and terrain_valid, "Terrain bands have continuous triangle colliders")
	print("Time spawn physical query: road=%s terrain=%s" % [str(road_hit.get("position", "none")), str(terrain_hit.get("position", "none"))])
	_check(not road_hit.is_empty(), "Road collider exists below spawn")
	if not road_hit.is_empty():
		var road_y: float = road_hit["position"].y
		var terrain_y: float = terrain_hit["position"].y if not terrain_hit.is_empty() else -INF
		print("Time spawn y=%.2f road y=%.2f terrain y=%.2f" % [spawn.y, road_y, terrain_y])
		_check(terrain_y <= road_y + 0.05, "Real road at spawn is buried under terrain: road=%.2f terrain=%.2f" % [road_y, terrain_y])
	var start: Vector3 = drive.vehicle_transform().origin
	Input.action_press(&"accelerate")
	for tick: int in range(75):
		await physics_frame
	Input.action_release(&"accelerate")
	var end: Vector3 = drive.vehicle_transform().origin
	print("Time acceleration: %.2f game metres, %.2f km/h, start=%s end=%s" % [Vector2(end.x-start.x, end.z-start.z).length(), drive.speed_kmh(), start, end])
	_check(end.is_finite(), "Vehicle remains finite in real scene")
	var end_road: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(end + Vector3.UP * 3.0, end - Vector3.UP * 3.0, WorldLayers.ROAD))
	print("Time end road contact: %s" % str(end_road.get("position", "none")))
	_check(not end_road.is_empty() and absf(end.y - float(end_road["position"].y)) <= 0.45, "Vehicle remains over the road surface after acceleration")
	_check(end.y >= start.y - 2.0, "Vehicle falls off the map immediately after spawn: %.2f game metres" % (start.y-end.y))
	_check(Vector2(end.x-start.x, end.z-start.z).length() > 1.0, "Vehicle moves under input in real scene")
	_check(float(audio.call("engine_rpm")) > 780.0 and hud.get_node("%RPMInfo").text == GameText.HUD_RPM_LIVE % roundi(float(audio.call("engine_rpm"))), "RPM rises with acceleration and agrees with the sound model")
	_check(hud.get_node("%Gear").text == str(audio.call("engine_gear")) and is_equal_approx(dial.rpm, float(audio.call("engine_rpm")) / 1000.0), "Gear and drawn tachometer match the same telemetry sample")
	drive.reset_to(map.player_start().global_transform)
	_check(drive.vehicle_transform().origin.is_equal_approx(spawn), "Real map reset uses declared spawn")
	_check(hud.get_node("%VehicleValue").text == "100 %" and hud.get_node("%CargoValue").text == "100 %", "Live HUD starts at full vehicle and cargo condition")
	_check(hud.get_node("%WeightValue").text == "204 / 204 kg", "Live payload uses configured bunch mass and capacity")
	drive.cargo.advance(1.0, drive.config, 0.0, 12.0)
	_check(hud.get_node("%CargoValue").text == "83 %" and hud.get_node("%WeightValue").text == "170 / 204 kg", "Actual lost bunch updates percent and weight")
	_check(hud.get_node("%LossAlert").visible and hud.get_node("%LossValue").text == "-34 kg", "Real loss reveals the warning")
	drive._record_impact(12.0)
	_check(hud.get_node("%VehicleValue").text == "85 %" and is_equal_approx(hud.get_node("%VehicleBar").value, 85.0), "Vehicle condition signal updates HUD")
	hud._process(2.1)
	_check(not hud.get_node("%LossAlert").visible, "Loss warning expires without changing cargo")
	drive.reset_to(map.player_start().global_transform)
	_check(hud.get_node("%VehicleValue").text == "100 %" and hud.get_node("%WeightValue").text == "204 / 204 kg" and not hud.get_node("%LossAlert").visible, "Reset restores condition and load HUD")
func _test_map() -> void:
	var scene: PackedScene = preload("res://game/world/test_track.tscn")
	var map: MapRoot = scene.instantiate() as MapRoot
	_check(map != null, "Map scene provides MapRoot")
	if map == null:
		return
	_check(map.validation_errors().is_empty(), "Synthetic track follows contract: %s" % str(map.validation_errors()))
	_check(not map.manifest.is_geographic and map.manifest.scale_factor == 1.0, "Fictional map must not claim real data")
	_check(map.player_start() != null, "Map provides player spawn")
	map.position.x = 1.0
	_check(not map.validation_errors().is_empty(), "Reject moved origin")
	map.transform = Transform3D.IDENTITY
	var manifest: MapManifest = MapManifest.new()
	manifest.map_id = &"test"
	manifest.origin_label = "Test"
	manifest.is_geographic = true
	_check(not manifest.validation_errors().is_empty(), "Real map without origin or credits rejected")
	manifest.origin_declared = true
	manifest.origin_latitude_deg = 28.0
	manifest.origin_longitude_deg = -17.0
	manifest.origin_elevation_m = 20.0
	manifest.origin_elevation_datum = "Test datum"
	manifest.scale_factor = 0.5
	manifest.source_credits = PackedStringArray(["Synthetic test credit, not an actual dataset"])
	_check(manifest.validation_errors().is_empty(), "Valid manifest declaration")
	manifest.scale_factor = 0.0
	_check(not manifest.validation_errors().is_empty(), "Reject zero scale")
	var road: StaticBody3D = map.get_node("Geometry/Roads/PracticePad")
	road.collision_layer = WorldLayers.PROPS
	_check(not map.validation_errors().is_empty(), "Reject incorrect collision layer")
	map.free()
func _test_drive(session: Node, map: MapRoot) -> void:
	var drive: VehicleDrive = session.get_node("WhiteTruck") as VehicleDrive
	_check(drive != null and drive.is_configured(), "Vehicle exposes configured drive port")
	if drive == null or map == null:
		return
	var start: Vector3 = drive.vehicle_transform().origin
	Input.action_press(&"accelerate")
	for tick: int in range(75):
		await physics_frame
	_check(drive.speed_kmh() > 5.0 and drive.vehicle_transform().origin.z < start.z - 1.0, "Accelerating moves actual physics body forward")
	var initial_heading: float = drive.vehicle_transform().basis.get_euler().y
	Input.action_press(&"steer_right")
	for tick: int in range(30):
		await physics_frame
	Input.action_release(&"steer_right")
	Input.action_release(&"accelerate")
	_check(absf(angle_difference(initial_heading, drive.vehicle_transform().basis.get_euler().y)) > 0.15, "Steering changes heading")
	var hud_speed: Label = session.get_node("CanvasLayer/HUD/SpeedPanel/SpeedStack/Speed")
	_check(absf(float(hud_speed.text) - drive.speed_kmh()) <= 1.0, "HUD displays speed signal")
	Input.action_press(&"brake")
	for tick: int in range(100):
		await physics_frame
	var reverse_start: Vector3 = drive.vehicle_transform().origin
	var reverse_forward: Vector3 = -drive.vehicle_transform().basis.z
	for tick: int in range(10):
		await physics_frame
	Input.action_release(&"brake")
	_check((drive.vehicle_transform().origin - reverse_start).dot(reverse_forward) < -0.02, "Brake at rest moves in reverse")
	var reverse_audio: Node = drive.body.get_node("VehicleAudio")
	var reverse_hud: Control = session.get_node("CanvasLayer/HUD") as Control
	_check(int(reverse_audio.call("engine_gear")) == -1 and reverse_hud.get_node("%Gear").text == GameText.HUD_GEAR_REVERSE, "Actual reverse motion displays R")
	_check(reverse_hud.get_node("%RPMInfo").text == GameText.HUD_RPM_LIVE % roundi(float(reverse_audio.call("engine_rpm"))), "Reverse RPM still comes from the sound engine")
	var spawn: Transform3D = map.player_start().global_transform
	drive.reset_to(spawn)
	_check(drive.vehicle_transform().origin.is_equal_approx(spawn.origin) and is_zero_approx(drive.speed_kmh()), "Reset returns vehicle to its map marker")
	# Contact with the real shed collider in the synthetic world.
	var before_wall: Transform3D = Transform3D(Basis.IDENTITY, Vector3(33.0, 0.15, -16.0))
	drive.reset_to(before_wall)
	var contacts: Array[int] = [0]
	drive.contact_observed.connect(func(_speed: float) -> void: contacts[0] += 1)
	Input.action_press(&"accelerate")
	for tick: int in range(135):
		await physics_frame
	Input.action_release(&"accelerate")
	_check(drive.vehicle_transform().origin.z < -17.0 and drive.vehicle_transform().origin.z > -21.0 and contacts[0] > 0, "Solid buildings stop the actual moving chassis and report contact")
	drive.reset_to(spawn)
func _test_performance_panel() -> void:
	_check(InputMap.has_action(&"toggle_performance"), "Performance overlay has an independent input action")
	var events: Array[InputEvent] = InputMap.action_get_events(&"toggle_performance")
	_check(events.size() == 1 and (events[0] as InputEventKey).physical_keycode == KEY_F3, "F3 toggles the performance panel")
	var row: Dictionary = PerformanceMetrics.parse_nvidia("RTX Test, 47, 21, 256, 8192\n", "RTX Test")
	_check(row.get("temperature") == 47 and row.get("usage") == 21, "GPU sensor values parse without estimates")
	_check(row.get("used_mib") == 256 and row.get("total_mib") == 8192, "GPU memory uses reported MiB")
	row = PerformanceMetrics.parse_nvidia("RTX Test, N/A, 101, 9000, 8192", "RTX Test")
	_check(row.get("temperature") == -1 and row.get("usage") == -1 and row.get("used_mib") == -1, "Unavailable or invalid telemetry never becomes a valid measurement")
	_check(PerformanceMetrics.parse_nvidia("malformed", "").is_empty(), "Malformed tool output is ignored")
	var multiple: String = "GPU A, 40, 20, 200, 4096\nGPU B, 55, 60, 400, 8192"
	_check(PerformanceMetrics.parse_nvidia(multiple, "GPU B").get("temperature") == 55, "Matching rendering adapter selected")
	_check(PerformanceMetrics.parse_nvidia(multiple, "").is_empty(), "Ambiguous GPU selection never guesses")
	_check(PerformanceMetrics.physical_ram({"physical": 8589934592, "available": 17179869184, "free": 2147483648}) == "6.0 / 8.0 GiB", "Windows virtual availability falls back to actual physical RAM")
	_check(PerformanceMetrics.physical_ram({"physical": 0, "free": -1}) == GameText.PERF_UNKNOWN, "Unavailable physical memory remains unknown")
	var preview_panel: PerformancePanel = current_scene.get_node("HUD/PerformancePanel")
	_check(not preview_panel.visible and not preview_panel.is_processing(), "HUD art preview does not show or sample hardware")
	var packed: PackedScene = load("res://game/ui/driving_hud.tscn")
	var hud: Control = packed.instantiate() as Control
	root.add_child(hud)
	await process_frame
	var panel: PerformancePanel = hud.get_node("PerformancePanel")
	_check(not panel.visible and not panel.is_processing(), "Live driving HUD starts with performance diagnostics hidden")
	var toggle: InputEventAction = InputEventAction.new()
	toggle.action = &"toggle_performance"
	toggle.pressed = true
	panel._unhandled_input(toggle)
	await process_frame
	_check(panel.visible and panel.is_processing(), "F3 enables real performance diagnostics")
	_check(panel.get_node("%Details").text.contains("FPS") and panel.get_node("%Details").text.contains("N/D"), "Unavailable hardware sensors are labelled N/D")
	var map_rect: Rect2 = (hud.get_node("%Minimap") as Control).get_global_rect()
	var panel_rect: Rect2 = panel.get_global_rect()
	_check(panel_rect.position.x < 20.0 and panel_rect.end.y <= map_rect.position.y, "Visible diagnostics stay on the left above the minimap")
	panel._unhandled_input(toggle)
	_check(not panel.visible and not panel.is_processing(), "Hidden panel stops polling")
	panel._unhandled_input(toggle)
	_check(panel.visible and panel.is_processing(), "Performance panel can be reopened")
	hud.queue_free()
	await process_frame
