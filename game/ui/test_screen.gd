extends Control

@onready var _title: Label = %Title
@onready var _back: Button = %BackButton

func _ready() -> void:
	_title.text = tr(GameText.SANDBOX)
	_back.text = tr(GameText.BACK)
	_back.pressed.connect(func() -> void: SceneLoader.return_to_menu())
	_back.grab_focus()
