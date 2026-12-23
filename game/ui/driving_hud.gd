class_name DrivingHUD
extends Control

@onready var _speed: Label = %Speed
@onready var _unit: Label = %Unit
@onready var _hint: Label = %Hint
@onready var _back: Button = %BackButton
@onready var _title: Label = %Title

var _drive: VehicleDrive

func _ready() -> void:
	_title.text = tr(GameText.SANDBOX)
	_unit.text = tr(GameText.SPEED_UNIT)
	_hint.text = tr(GameText.DRIVE_CONTROLS)
	_back.text = tr(GameText.BACK)
	_back.pressed.connect(func() -> void: SceneLoader.return_to_menu())
	_update_speed(0.0)

func set_map_title(title: String) -> void:
	_title.text = tr(title)

func bind_drive(drive: VehicleDrive) -> void:
	if is_instance_valid(_drive):
		_drive.speed_changed.disconnect(_update_speed)
	_drive = drive
	_drive.speed_changed.connect(_update_speed)
	_update_speed(_drive.speed_kmh())

func _update_speed(kmh: float) -> void:
	_speed.text = str(roundi(kmh))
