extends Node3D

@onready var _map_slot: Node3D = $MapSlot
@onready var _map_error: Label = %MapError

var active_map: MapRoot

func _ready() -> void:
	var selected: PackedScene = SceneLoader.selected_map
	if selected == null:
		_map_error.text = tr(GameText.MAP_ERROR)
		return
	var candidate: Node = selected.instantiate()
	active_map = candidate as MapRoot
	if active_map == null:
		candidate.free()
		_map_error.text = tr(GameText.MAP_ERROR)
		return
	var errors: PackedStringArray = active_map.validation_errors()
	if not errors.is_empty():
		for error: String in errors:
			push_warning(error)
		active_map.free()
		active_map = null
		_map_error.text = tr(GameText.MAP_ERROR)
		return
	_map_slot.add_child(active_map)
	GameState.begin_session()
