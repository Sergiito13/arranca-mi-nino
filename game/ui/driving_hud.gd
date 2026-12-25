class_name DrivingHUD
extends Control

@export var sample: HudExample = preload("res://game/ui/hud_example.tres")
@export var preview_mode: bool = false

@onready var _speed: Label = %Speed
@onready var _unit: Label = %Unit
@onready var _hint: Label = %Hint
@onready var _back: Button = %BackButton
@onready var _title: Label = %Title
@onready var _minimap: HudMinimap = %Minimap
@onready var _dial: HudDial = %Dial
@onready var _heading: Label = %Heading
@onready var _tilt: Label = %TiltValue
@onready var _tilt_bar: ProgressBar = %TiltBar

var _drive: VehicleDrive
var _pose_elapsed: float = 0.0
var _geographic: bool = false
var _loss_remaining: float = 0.0
var _last_gear: int = -2
var _last_rounded_rpm: int = -1
const LOSS_DISPLAY_SECONDS: float = 2.0

func _ready() -> void:
	set_process(false)
	if not preview_mode:
		%PerformancePanel.activate()
	_title.text = tr(GameText.TIME_ROUTE if preview_mode else GameText.SANDBOX)
	_unit.text = tr(GameText.SPEED_UNIT)
	_hint.text = tr(GameText.HUD_PREVIEW if preview_mode else GameText.DRIVE_CONTROLS)
	_back.text = tr(GameText.BACK)
	_back.visible = not preview_mode
	_back.pressed.connect(func() -> void: SceneLoader.return_to_menu())
	%MissionText.text = tr(sample.mission)
	%Distance.text = String.num(sample.distance_km, 1).replace(".", ",") + " km"
	%Reward.text = "%d €" % sample.reward_eur
	%TimerValue.text = "%02d:%02d" % [floori(float(sample.remaining_seconds) / 60.0), sample.remaining_seconds % 60]
	%VehicleValue.text = "%d %%" % sample.vehicle_percent
	%VehicleBar.value = sample.vehicle_percent
	%CargoValue.text = "%d %%" % sample.cargo_percent
	%CargoBar.value = sample.cargo_percent
	%WeightValue.text = "%d / %d kg" % [sample.weight_kg, sample.capacity_kg]
	%MissionExample.text = tr(GameText.HUD_MISSION_EXAMPLE)
	%TimerExample.text = tr(GameText.HUD_EXAMPLE)
	%StatusExample.text = tr(GameText.HUD_STATUS_EXAMPLE)
	%PayLabel.text = tr(GameText.HUD_REWARD)
	%VehicleLabel.text = tr(GameText.HUD_VEHICLE)
	%CargoLabel.text = tr(GameText.HUD_CARGO)
	%WeightLabel.text = tr(GameText.HUD_WEIGHT)
	%TiltLabel.text = tr(GameText.HUD_TILT)
	%MotorLabel.text = tr(GameText.HUD_MOTOR)
	%LossAlert.visible = preview_mode
	%SpeedLimit.visible = preview_mode
	%LossValue.text = "-%d kg" % sample.preview_lost_kg
	%LimitValue.text = str(sample.preview_speed_limit)
	if preview_mode:
		_minimap.set_preview()
		_heading.text = "%d m" % sample.preview_next_turn_m
		%RouteLabel.text = "LP-1"
		%TurnIcon.show()
		_tilt.text = "%d°" % sample.preview_tilt_deg
		_tilt_bar.value = sample.preview_tilt_deg
		%TempValue.text = "%d °C" % sample.preview_temperature_c
		%TempScale.modulate = Color.WHITE
		%TempMarker.show()
		%MetricExample.text = tr(GameText.HUD_TELEMETRY_PREVIEW)
		%Gear.text = str(sample.preview_gear)
		%RPMInfo.text = tr(GameText.HUD_RPM_SAMPLE)
		_dial.set_rpm(sample.preview_rpm)
		_update_speed(float(sample.preview_speed_kmh))
	else:
		%VehicleValue.text = "—"
		%VehicleBar.value = 0
		%CargoValue.text = "—"
		%CargoBar.value = 0
		%WeightValue.text = "— kg"
		%StatusExample.text = tr(GameText.HUD_STATUS_LIVE)
		_heading.text = "—"
		%RouteLabel.text = tr(GameText.HUD_ROUTE_SCHEMATIC)
		%TurnIcon.hide()
		_tilt.text = "—"
		_tilt_bar.value = 0
		%TempValue.text = "— °C"
		%TempScale.modulate = Color(0.38, 0.42, 0.43)
		%TempMarker.hide()
		%MetricExample.text = tr(GameText.HUD_TELEMETRY_LIVE)
		%Gear.text = "—"
		%RPMInfo.text = tr(GameText.HUD_RPM_UNKNOWN)
		_dial.set_rpm(-1.0)
		_update_speed(0.0)

func set_map_title(title: String) -> void:
	_title.text = tr(title)

func bind_map(map: MapRoot) -> void:
	_geographic = map != null and map.manifest.is_geographic
	_minimap.bind_map(map)
	%RouteLabel.text = "LP-1 · " + tr(GameText.HUD_ROUTE_SCHEMATIC) if _geographic else tr(GameText.HUD_LOCAL_ROUTE)

func bind_drive(drive: VehicleDrive) -> void:
	if is_instance_valid(_drive):
		_drive.speed_changed.disconnect(_update_speed)
		_drive.condition_changed.disconnect(_update_condition)
		_drive.cargo.lost.disconnect(_on_cargo_lost)
		_drive.cargo.restored.disconnect(_on_cargo_restored)
	_drive = drive
	_drive.speed_changed.connect(_update_speed)
	_drive.condition_changed.connect(_update_condition)
	_drive.cargo.lost.connect(_on_cargo_lost)
	_drive.cargo.restored.connect(_on_cargo_restored)
	_update_speed(_drive.speed_kmh())
	_update_condition(_drive.condition_percent())
	_on_cargo_restored()
	_update_pose()
	set_process(true)

func _update_condition(percent: float) -> void:
	%VehicleValue.text = "%d %%" % roundi(percent)
	%VehicleBar.value = percent

func _update_cargo() -> void:
	var percent: float = _drive.cargo_percent()
	%CargoValue.text = "%d %%" % roundi(percent)
	%CargoBar.value = percent
	%WeightValue.text = "%d / %d kg" % [roundi(_drive.cargo_mass_kg()), roundi(_drive.cargo_capacity_kg())]

func _on_cargo_lost(_slot: int, _side: float) -> void:
	_update_cargo()
	%LossValue.text = "-%d kg" % roundi(_drive.config.bunch_mass_kg)
	%LossAlert.show()
	_loss_remaining = LOSS_DISPLAY_SECONDS

func _on_cargo_restored() -> void:
	_update_cargo()
	%LossAlert.hide()
	_loss_remaining = 0.0

func _process(delta: float) -> void:
	if _loss_remaining > 0.0:
		_loss_remaining = maxf(0.0, _loss_remaining - delta)
		if _loss_remaining == 0.0:
			%LossAlert.hide()
	_pose_elapsed += delta
	if _pose_elapsed >= 0.1:
		_pose_elapsed = 0.0
		_update_pose()

func _update_pose() -> void:
	if not is_instance_valid(_drive):
		return
	var pose: Transform3D = _drive.vehicle_transform()
	_minimap.update_pose(pose)
	var heading_deg: float = HudGeometry.heading_deg(pose)
	_heading.text = "%s %03d°" % [HudGeometry.cardinal(heading_deg), posmod(roundi(heading_deg), 360)]
	_tilt_bar.value = _drive.inclination_degrees()
	_tilt.text = "%d°" % roundi(_drive.inclination_degrees())

func configure_engine_dial(redline_rpm: float) -> void:
	if not preview_mode and redline_rpm > 0.0:
		_dial.set_scale_range(ceilf(redline_rpm / 1000.0), redline_rpm / 1000.0)

func set_engine_telemetry(rpm: float, gear: int) -> void:
	if preview_mode or not is_finite(rpm) or rpm < 0.0:
		return
	if gear != _last_gear:
		_last_gear = gear
		%Gear.text = tr(GameText.HUD_GEAR_REVERSE) if gear == -1 else str(gear) if gear > 0 else "-"
	var rounded: int = roundi(rpm)
	if rounded != _last_rounded_rpm:
		_last_rounded_rpm = rounded
		%RPMInfo.text = tr(GameText.HUD_RPM_LIVE) % rounded
	_dial.set_rpm(rpm / 1000.0)

func _update_speed(kmh: float) -> void:
	_speed.text = str(roundi(kmh))
