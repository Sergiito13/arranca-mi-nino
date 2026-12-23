extends Node

signal session_changed(active: bool)

var is_driving: bool = false

func begin_session() -> void:
	if not is_driving:
		is_driving = true
		session_changed.emit(true)

func end_session() -> void:
	if is_driving:
		is_driving = false
		session_changed.emit(false)
