extends Node

const MENU_PATH: String = "res://game/main.tscn"
const SANDBOX_PATH: String = "res://game/world/test_track.tscn"

func start_driving() -> Error:
	var error: Error = get_tree().change_scene_to_file(SANDBOX_PATH)
	if error == OK:
		GameState.begin_session()
	return error

func return_to_menu() -> Error:
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error == OK:
		GameState.end_session()
	return error
