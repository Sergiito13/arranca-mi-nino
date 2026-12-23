class_name VideoStepper
extends Control

signal changed(index: int)

@onready var _left: Button = %Previous
@onready var _right: Button = %Next
@onready var _value: Label = %Value
var index: int = 0
var _items: Array[String] = []
var _enabled: bool = true

func _ready() -> void:
	_left.pressed.connect(func() -> void: grab_focus(); step(-1))
	_right.pressed.connect(func() -> void: grab_focus(); step(1))
	focus_entered.connect(_refresh)
	focus_exited.connect(_refresh)

func setup(items: Array[String], selected: int, enabled: bool = true) -> void:
	_items = items
	index = clampi(selected, 0, maxi(0, items.size() - 1))
	_enabled = enabled and items.size() > 1
	focus_mode = Control.FOCUS_ALL if _enabled else Control.FOCUS_NONE
	_left.disabled = not _enabled
	_right.disabled = not _enabled
	_refresh()

func step(direction: int) -> void:
	if not _enabled or _items.is_empty():
		return
	index = posmod(index + direction, _items.size())
	_refresh()
	changed.emit(index)

func _gui_input(event: InputEvent) -> void:
	if not _enabled:
		return
	if event.is_action_pressed(&"ui_left"):
		accept_event()
		step(-1)
	elif event.is_action_pressed(&"ui_right"):
		accept_event()
		step(1)

func _refresh() -> void:
	if not is_instance_valid(_value):
		return
	_value.text = _items[index] if not _items.is_empty() else ""
	_value.modulate = Color(1.0, 0.88, 0.34) if has_focus() else Color.WHITE
