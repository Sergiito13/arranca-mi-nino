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
	print("Foundation tests: %d failures" % _failures)
	quit(1 if _failures else 0)
