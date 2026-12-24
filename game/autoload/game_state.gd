extends Node

signal session_changed(active: bool)

var is_driving: bool = false
var _progress: Dictionary = SaveCodec.defaults()

func restore_progress(record: Dictionary) -> void:
	var valid: Dictionary = SaveCodec.validate(record)
	_progress = valid if not valid.is_empty() else SaveCodec.defaults()

func session_progress() -> Dictionary:
	return _progress.duplicate(true)

func begin_session() -> void:
	if not is_driving:
		is_driving = true
		session_changed.emit(true)

func end_session() -> void:
	if is_driving:
		is_driving = false
		session_changed.emit(false)
