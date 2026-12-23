extends Node

const MENU_PATH: String = "res://game/main.tscn"
const SETTINGS_PATH: String = "res://game/ui/settings_screen.tscn"
const SESSION_PATH: String = "res://game/driving_session.tscn"
const LOADING_PATH: String = "res://game/ui/loading_screen.tscn"
const DEFAULT_MAP_PATH: String = "res://game/world/subida_al_time/subida_al_time.tscn"

var _selected_map: PackedScene
var _pending_load: bool = false
var _load_counter: int = 0
var loading_variant: int = 0

# Directly opening the driving scene in the editor still works. Normal menu
# entry resolves this map via the threaded loading screen instead.
var selected_map: PackedScene:
	get:
		if _selected_map == null:
			_selected_map = load(DEFAULT_MAP_PATH) as PackedScene
		return _selected_map

func has_pending_load() -> bool:
	return _pending_load

func start_driving(map_scene: PackedScene = null) -> Error:
	if _pending_load:
		return ERR_BUSY
	# Explicit compatible PackedScenes are useful for synthetic fixture tests.
	if map_scene != null:
		_selected_map = map_scene
		return get_tree().change_scene_to_file(SESSION_PATH)
	_selected_map = null
	_pending_load = true
	loading_variant = posmod(_load_counter, LoadingCatalog.count())
	var error: Error = get_tree().change_scene_to_file(LOADING_PATH)
	if error == OK:
		_load_counter += 1
	else:
		_pending_load = false
	return error

func finish_loading(map_scene: PackedScene, session: PackedScene) -> Error:
	if not _pending_load or map_scene == null or session == null:
		return ERR_INVALID_PARAMETER
	_selected_map = map_scene
	_pending_load = false
	return get_tree().change_scene_to_packed(session)

func return_to_menu() -> Error:
	_pending_load = false
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error == OK:
		GameState.end_session()
	return error

func open_settings() -> Error:
	return get_tree().change_scene_to_file(SETTINGS_PATH)
