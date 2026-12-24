extends Control

@onready var _continue: MenuOption = %ContinueButton
@onready var _new_game: MenuOption = %NewGameButton
@onready var _load_game: MenuOption = %LoadGameButton
@onready var _settings: MenuOption = %SettingsButton
@onready var _credits: MenuOption = %CreditsButton
@onready var _quit: MenuOption = %QuitButton
@onready var _save_hint: Label = %SaveHint
@onready var _status: Label = %Status
@onready var _credits_dialog: AcceptDialog = %CreditsDialog
@onready var _quit_dialog: ConfirmationDialog = %QuitDialog
var _items: Array[MenuOption]
var _has_save: bool = false

func _ready() -> void:
	_items = [_continue, _new_game, _load_game, _settings, _credits, _quit]
	var labels: Array[String] = [GameText.CONTINUE_GAME, GameText.NEW_GAME, GameText.LOAD_GAME, GameText.SETTINGS, GameText.CREDITS, GameText.EXIT_GAME]
	var actions: Array[Callable] = [_on_resume, _on_new_game, _on_resume, _on_settings, _on_credits, _on_quit]
	for index: int in range(_items.size()):
		var button: MenuOption = _items[index]
		button.text = tr(labels[index])
		button.pressed.connect(actions[index])
		button.focus_neighbor_top = button.get_path_to(_items[posmod(index - 1, _items.size())])
		button.focus_neighbor_bottom = button.get_path_to(_items[(index + 1) % _items.size()])
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_on_focus.bind(button))
		button.set_highlighted(false)
	_has_save = not SaveSystem.load_progress().is_empty()
	_save_hint.text = tr(GameText.SAVE_PRESENT if _has_save else GameText.NO_SAVE)
	%NavigateHelp.text = tr(GameText.NAVIGATE_HELP)
	%SelectHelp.text = tr(GameText.SELECT_HELP)
	%ExitHelp.text = tr(GameText.EXIT_HELP)
	_quit_dialog.title = tr(GameText.QUIT)
	_quit_dialog.dialog_text = tr(GameText.QUIT_CONFIRM)
	_quit_dialog.get_ok_button().text = tr(GameText.QUIT)
	_quit_dialog.get_cancel_button().text = tr(GameText.CANCEL)
	_quit_dialog.confirmed.connect(func() -> void: get_tree().quit())
	_credits_dialog.title = tr(GameText.CREDITS)
	_credits_dialog.dialog_text = tr(GameText.CREDITS_BODY)
	var initial: MenuOption = _continue if _has_save else _new_game
	initial.grab_focus()
	_on_focus(initial)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not _quit_dialog.visible and not _credits_dialog.visible:
		get_viewport().set_input_as_handled()
		_on_quit()

func _on_focus(selected: MenuOption) -> void:
	for item: MenuOption in _items:
		item.set_highlighted(item == selected)
	_status.text = ""

func _on_new_game() -> void:
	if SceneLoader.start_driving() != OK:
		_status.text = tr(GameText.LOAD_ERROR)

func _on_resume() -> void:
	var record: Dictionary = SaveSystem.load_progress()
	if record.is_empty():
		_has_save = false
		_save_hint.text = tr(GameText.NO_SAVE)
		_status.text = tr(GameText.NO_SAVE_LONG)
		return
	# V1 preserves counters; in phase 0 the only playable checkpoint is
	# the declared start of the Time. No mission/position is fabricated.
	if SceneLoader.resume_driving(record) != OK:
		_status.text = tr(GameText.LOAD_ERROR)

func _on_settings() -> void:
	if SceneLoader.open_settings() != OK:
		_status.text = tr(GameText.SETTINGS_ERROR)

func _on_credits() -> void:
	_credits_dialog.popup_centered(Vector2i(530, 260))

func _on_quit() -> void:
	_quit_dialog.popup_centered()
