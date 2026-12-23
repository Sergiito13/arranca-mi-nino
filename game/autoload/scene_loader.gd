extends Node

const MENU_PATH: String = "res://game/main.tscn"
const SETTINGS_PATH: String = "res://game/ui/settings_screen.tscn"
const SESSION_PATH: String = "res://game/driving_session.tscn"
const DEFAULT_MAP: PackedScene = preload("res://game/world/subida_al_time/subida_al_time.tscn")

var selected_map: PackedScene = DEFAULT_MAP

func start_driving(map_scene: PackedScene = DEFAULT_MAP) -> Error:
	if map_scene == null:
		return ERR_INVALID_PARAMETER
	selected_map = map_scene
	return get_tree().change_scene_to_file(SESSION_PATH)

func return_to_menu() -> Error:
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error == OK:
		GameState.end_session()
	return error

func open_settings() -> Error:
	return get_tree().change_scene_to_file(SETTINGS_PATH)
