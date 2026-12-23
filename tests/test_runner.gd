extends SceneTree

var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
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
	print("Foundation, menu and map tests: %d failures" % _failures)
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
	var back: Button = current_scene.get_node("CanvasLayer/Placeholder/Center/Actions/BackButton")
	back.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene != null and current_scene.name == &"Main", "Back returns to menu")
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