extends Control

@onready var _prompt: Button = %ContinuePrompt
@onready var _prompt_group: Control = %PromptGroup
var _transitioning: bool = false

func _ready() -> void:
	_prompt.text = tr(GameText.PRESS_ANY_BUTTON)
	_prompt.pressed.connect(_advance)
	var pulse: Tween = create_tween().set_loops()
	pulse.tween_property(_prompt_group, "modulate:a", 0.83, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(_prompt_group, "modulate:a", 1.0, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _input(event: InputEvent) -> void:
	if _transitioning or not _is_continue_input(event):
		return
	get_viewport().set_input_as_handled()
	_advance()

func _is_continue_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventJoypadButton:
		return event.pressed
	if event is InputEventMouseButton:
		return event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	if event is InputEventScreenTouch:
		return event.pressed
	return false

func _advance() -> void:
	if _transitioning:
		return
	_transitioning = true
	if SceneLoader.return_to_menu() != OK:
		_transitioning = false
