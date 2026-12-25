extends Node

const TITLE_PATH: String = "res://game/ui/title_screen.tscn"
const MENU_PATH: String = "res://game/main.tscn"
const SETTINGS_PATH: String = "res://game/ui/settings_screen.tscn"
const SESSION_PATH: String = "res://game/driving_session.tscn"
const LOADING_PATH: String = "res://game/ui/loading_screen.tscn"
const DEFAULT_MAP_PATH: String = "res://game/world/subida_al_time/subida_al_time.tscn"

var _selected_map: PackedScene
var _prepared_map: MapRoot
var _prepared_sectors: RefCounted
var _retired_jobs: Array[ResourceLoadJob] = []
var _pending_load: bool = false
var _pending_progress: Dictionary = {}
var _load_counter: int = 0
var loading_variant: int = 0

# Direct scene launch is reserved for editor/debug fixtures. Both normal
# menu actions always go through the native loading screen.
var selected_map: PackedScene:
	get:
		if _selected_map == null:
			_selected_map = load(DEFAULT_MAP_PATH) as PackedScene
		return _selected_map

func _ready() -> void:
	set_process(false)

func retire_job(job: ResourceLoadJob) -> void:
	if job != null and not job.drain():
		_retired_jobs.append(job)
		set_process(true)

func _process(_delta: float) -> void:
	for i: int in range(_retired_jobs.size()-1, -1, -1):
		if _retired_jobs[i].drain():
			_retired_jobs.remove_at(i)
	set_process(not _retired_jobs.is_empty())

func take_prepared_map() -> Dictionary:
	var result: Dictionary = {}
	if is_instance_valid(_prepared_map):
		result = {"map": _prepared_map, "sectors": _prepared_sectors}
	_prepared_map = null
	_prepared_sectors = null
	return result

func _discard_prepared() -> void:
	if is_instance_valid(_prepared_map):
		_prepared_map.free()
	_prepared_map = null
	_prepared_sectors = null

func has_pending_load() -> bool:
	return _pending_load

func start_driving(map_scene: PackedScene = null) -> Error:
	if _pending_load or not _retired_jobs.is_empty():
		return ERR_BUSY
	if map_scene != null:
		_selected_map = map_scene
		GameState.restore_progress(SaveCodec.defaults())
		return get_tree().change_scene_to_file(SESSION_PATH)
	return _queue_load(SaveCodec.defaults())

func resume_driving(record: Dictionary) -> Error:
	# Continue requires a genuine validated save; never invent a checkpoint.
	var validated: Dictionary = SaveCodec.validate(record)
	if validated.is_empty():
		return ERR_INVALID_DATA
	return _queue_load(validated)

func _queue_load(record: Dictionary) -> Error:
	if _pending_load or not _retired_jobs.is_empty():
		return ERR_BUSY
	_selected_map = null
	_pending_progress = record.duplicate(true)
	_pending_load = true
	loading_variant = posmod(_load_counter, LoadingCatalog.count())
	var error: Error = get_tree().change_scene_to_file(LOADING_PATH)
	if error == OK:
		_load_counter += 1
	else:
		_pending_load = false
		_pending_progress.clear()
	return error

func finish_loading(map: MapRoot, session: PackedScene, sectors: RefCounted) -> Error:
	if not _pending_load or map == null or session == null or sectors == null:
		return ERR_INVALID_PARAMETER
	_prepared_map = map
	_prepared_sectors = sectors
	var error: Error = get_tree().change_scene_to_packed(session)
	if error == OK:
		GameState.restore_progress(_pending_progress)
	else:
		# Ownership remains with the loading screen on failure.
		_prepared_map = null
		_prepared_sectors = null
	_pending_load = false
	_pending_progress.clear()
	return error

func return_to_menu() -> Error:
	_pending_load = false
	_pending_progress.clear()
	var error: Error = get_tree().change_scene_to_file(MENU_PATH)
	if error == OK:
		_selected_map = null
		_discard_prepared()
		GameState.end_session()
	return error

func open_settings() -> Error:
	return get_tree().change_scene_to_file(SETTINGS_PATH)
