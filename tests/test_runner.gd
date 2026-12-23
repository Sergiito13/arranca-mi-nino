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
	var main_scene: PackedScene = load("res://game/main.tscn")
	_check(main_scene != null, "Main scene must load")
	_test_save()
	_test_map()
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

func _test_menu() -> void:
	_check(change_scene_to_file("res://game/main.tscn") == OK, "Open menu")
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"Main", "Menu active")
	if current_scene == null:
		return
	var play: Button = current_scene.get_node("%PlayButton")
	_check(play.text == GameText.PLAY, "Spanish play button")
	play.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"DrivingSession", "Play opens test track")
	if current_scene == null or current_scene.name != &"DrivingSession":
		return
	var map: MapRoot = current_scene.get_node("MapSlot").get_child(0) as MapRoot
	_check(map != null and map.validation_errors().is_empty(), "Session attaches a compatible map")
	_check(root.get_node("GameState").get("is_driving") == true, "Session state becomes active")
	await _test_drive(current_scene, map)
	var back: Button = current_scene.get_node("CanvasLayer/HUD/Info/BackButton")
	back.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"Main", "Back returns to menu")
	_check(root.get_node("GameState").get("is_driving") == false, "Session state ends")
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