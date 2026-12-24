extends Node3D
## Vehicle audio is a passive observer of VehicleDrive. No physics or save writes.
const Model = preload("res://game/audio/dyna_engine_model.gd")
const IDLE = preload("res://assets/audio/dyna/motor_diesel_ralenti.mp3")
const SOFT = preload("res://assets/audio/dyna/motor_aceleraciones_suaves.mp3")
const HARD = preload("res://assets/audio/dyna/motor_aceleraciones_fuertes.mp3")
const START = preload("res://assets/audio/dyna/arranque_y_parada_diesel.mp3")
const HORN = preload("res://assets/audio/dyna/bocina_camion.mp3")
const SKID = preload("res://assets/audio/dyna/derrapes_neumaticos.mp3")
const IMPACT_PATH: String = "res://assets/audio/dyna/impacts/impactMetal_%s_%03d.ogg"
const IMPACT_CATEGORIES: Array[String] = ["light", "medium", "heavy"]
const START_EXCERPT_S: float = 3.2
const SKID_EXCERPT_S: float = 1.25
const SILENCE_DB: float = -65.0

var _drive: VehicleDrive
var _engine = Model.new()
var _idle: AudioStreamPlayer3D
var _soft: AudioStreamPlayer3D
var _hard: AudioStreamPlayer3D
var _start: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _impacts: Array[AudioStream] = []
var _impact_index: int = 0
var _startup_time: float = 0.0
var _skid_volume: float = 0.0
var _skid_cooldown: float = 0.0
var _skid_time: float = 0.0

func configure(drive: VehicleDrive) -> void:
	_drive = drive

func _ready() -> void:
	if not is_instance_valid(_drive):
		set_process(false)
		return
	_idle = _player("EngineIdle", _loop(IDLE), 1)
	_soft = _player("EngineLoad", _loop(SOFT), 1)
	_hard = _player("EngineHighLoad", _loop(HARD), 1)
	_start = _player("Starter", START, 1)
	_horn = _player("Horn", HORN, 1)
	_skid = _player("TyreSkid", SKID, 1)
	_impact = _player("Impact", null, 2)
	for category: String in IMPACT_CATEGORIES:
		for i: int in range(5):
			_impacts.append(load(IMPACT_PATH % [category, i]) as AudioStream)
	_drive.contact_observed.connect(_on_impact)
	_start.volume_db = -6.0
	_horn.volume_db = -5.0
	# All streams stay silent in the automated headless driver; the real
	# renderer plays them only once when entering driving_session.
	if DisplayServer.get_name() == "headless":
		return
	_idle.play(0.8)
	_soft.play(0.8)
	_hard.play(0.8)
	_start.play()

func _loop(source: AudioStreamMP3) -> AudioStreamMP3:
	var stream := source.duplicate() as AudioStreamMP3
	stream.loop = true
	stream.loop_offset = 0.8
	return stream

func _player(label: String, stream: AudioStream, polyphony: int) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.stream = stream
	player.max_polyphony = polyphony
	player.unit_size = 8.0
	player.max_distance = 100.0
	player.volume_db = SILENCE_DB
	add_child(player)
	return player

func _process(delta: float) -> void:
	if not is_instance_valid(_drive):
		return
	var signed_speed: float = _drive.signed_speed_mps()
	var throttle: float = _drive.throttle_input()
	if signed_speed < -0.10:
		throttle = _drive.brake_input()
	_engine.advance(signed_speed, throttle, delta)
	_startup_time += delta
	var fade: float = smoothstep(0.15, START_EXCERPT_S - 0.3, _startup_time)
	if _start.playing and _startup_time >= START_EXCERPT_S:
		_start.stop()
	elif _start.playing:
		_start.volume_db = linear_to_db(maxf(0.001, 0.54 * (1.0 - smoothstep(START_EXCERPT_S - 0.5, START_EXCERPT_S, _startup_time))))
	var load_amount: float = throttle * _engine.load_fraction()
	_idle.pitch_scale = _engine.pitch()
	_soft.pitch_scale = clampf(_engine.pitch() * 0.77, 0.65, 1.70)
	_hard.pitch_scale = clampf(_engine.pitch() * 0.65, 0.65, 1.45)
	_idle.volume_db = _amplitude(fade * lerpf(0.54, 0.23, load_amount))
	_soft.volume_db = _amplitude(fade * 0.29 * smoothstep(0.07, 0.42, load_amount) * (1.0 - smoothstep(0.6, 0.95, load_amount)))
	_hard.volume_db = _amplitude(fade * 0.27 * smoothstep(0.42, 0.86, load_amount))
	if Input.is_action_just_pressed(&"vehicle_horn") and DisplayServer.get_name() != "headless":
		_horn.play()
	_update_skid(delta)

func _amplitude(value: float) -> float:
	return linear_to_db(maxf(0.00056, value))

func _update_skid(delta: float) -> void:
	var target: float = Model.skid_intensity(_drive.speed_kmh(), _drive.lateral_accel_mps2,
			_drive.config.lateral_limit_mps2)
	_skid_volume = lerpf(_skid_volume, target, 1.0 - exp(-12.0 * delta))
	_skid_cooldown = maxf(0.0, _skid_cooldown - delta)
	_skid.volume_db = _amplitude(0.55 * _skid_volume)
	if DisplayServer.get_name() == "headless":
		return
	if _skid.playing:
		_skid_time += delta
		if _skid_volume < 0.035 or _skid_time >= SKID_EXCERPT_S:
			_skid.stop()
			_skid_cooldown = 0.12
	elif target > 0.16 and _skid_cooldown <= 0.0:
		_skid_time = 0.0
		_skid.play()

func _on_impact(speed_mps: float) -> void:
	var kind: int = Model.impact_category(speed_mps)
	if kind < 0 or DisplayServer.get_name() == "headless":
		return
	var sample: AudioStream = _impacts[kind * 5 + _impact_index % 5]
	_impact_index += 1
	if sample == null:
		return
	_impact.stream = sample
	_impact.volume_db = _amplitude(lerpf(0.22, 0.95, clampf(speed_mps / 11.0, 0.0, 1.0)))
	_impact.pitch_scale = lerpf(1.13, 0.88, clampf(speed_mps / 12.0, 0.0, 1.0))
	_impact.play()
