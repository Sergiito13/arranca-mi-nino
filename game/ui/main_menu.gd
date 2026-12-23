extends Control

@onready var _play: Button = %PlayButton
@onready var _quit: Button = %QuitButton
@onready var _status: Label = %Status
@onready var _phase: Label = %Phase

func _ready() -> void:
	_play.text = tr(GameText.PLAY)
	_quit.text = tr(GameText.QUIT)
	_phase.text = tr(GameText.PROTOTYPE)
	_play.pressed.connect(_on_play_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	_play.grab_focus()

func _on_play_pressed() -> void:
	if SceneLoader.start_driving() != OK:
		_status.text = tr(GameText.LOAD_ERROR)

func _on_quit_pressed() -> void:
	get_tree().quit()
