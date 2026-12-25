extends Node3D
## Passive observer: uses the edited, licensed source recordings only.
signal engine_telemetry_changed(rpm: float, gear: int)

const Model = preload("res://game/audio/dyna_engine_model.gd")
const Dynamics = preload("res://game/audio/vehicle_sound_dynamics.gd")
const IDLE = preload("res://assets/audio/dyna/cuts/idle.wav")
const SOFT = preload("res://assets/audio/dyna/cuts/cruise.wav")
const HARD = preload("res://assets/audio/dyna/cuts/load.wav")
const START = preload("res://assets/audio/dyna/cuts/ignition.wav")
const HORN = preload("res://assets/audio/dyna/cuts/horn.wav")
const SKID = preload("res://assets/audio/dyna/cuts/slip.wav")
const IMPACT_PATH: String = "res://assets/audio/dyna/cuts/%s%d.wav"
const IMPACT_CATEGORIES: Array[String] = ["brush", "panel", "crush", "board", "splinter", "glass"]
const SILENCE_DB: float = -65.0

var _drive: VehicleDrive
var _engine = Model.new()
var _dynamics = Dynamics.new()
var _idle: AudioStreamPlayer3D
var _soft: AudioStreamPlayer3D
var _hard: AudioStreamPlayer3D
var _start: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
var _glass: AudioStreamPlayer3D
var _impacts: Dictionary = {}
var _impact_index: int = 0
var _startup_time: float = 0.0
var _audible: bool = false

func configure(drive: VehicleDrive) -> void:
	_drive = drive
	_engine = drive.powertrain

func _ready() -> void:
	if not is_instance_valid(_drive):
		set_physics_process(false)
		return
	_idle = _player("EngineIdle", _loop(IDLE))
	_soft = _player("EngineCruise", _loop(SOFT))
	_hard = _player("EngineLoad", _loop(HARD))
	_start = _player("Starter", START)
	_horn = _player("Horn", HORN)
	_skid = _player("TyreSkid", _loop(SKID))
	_impact = _player("Impact", null)
	_glass = _player("Glass", null)
	for category: String in IMPACT_CATEGORIES:
		var clips: Array[AudioStream] = []
		for i: int in range(3):
			clips.append(load(IMPACT_PATH % [category, i]) as AudioStream)
		_impacts[category] = clips
	_drive.contact_sound_observed.connect(_on_impact)
	_start.volume_db = -3.0
	_horn.volume_db = -5.0
	_audible = DisplayServer.get_name() != "headless"
	engine_telemetry_changed.emit(_engine.rpm, _engine.gear)
	if not _audible:
		return
	_idle.play()
	_soft.play()
	_hard.play()
	_start.play()

func _loop(source: AudioStreamWAV) -> AudioStreamWAV:
	var stream := source.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream

func _player(label: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.stream = stream
	player.unit_size = 8.0
	player.max_distance = 100.0
	player.volume_db = SILENCE_DB
	add_child(player)
	return player

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_drive):
		return
	var signed_speed: float = _drive.signed_speed_mps()
	var throttle: float = _drive.brake_input() if signed_speed < -0.10 else _drive.throttle_input()
	engine_telemetry_changed.emit(_engine.rpm, _engine.gear)
	_dynamics.advance(delta, _drive.tyre_local_velocity, _drive.tyre_sound_grounded,
		_drive.tyre_demand_ratio, _drive.tyre_applied_ratio)
	_startup_time += delta
	var fade := smoothstep(0.25, 1.65, _startup_time)
	var rpm: float = _engine.rpm
	var low: float = 1.0 - smoothstep(950.0, 1700.0, rpm)
	var high: float = smoothstep(1840.0, 2890.0, rpm) * lerpf(0.60, 1.0, throttle)
	var mid := maxf(0.0, 1.0 - low - high)
	# Crossfaded phase-aligned diesel excerpts, rather than loops of entire
	# recorded acceleration/deceleration events.
	_idle.pitch_scale = clampf(rpm / 855.0, 0.82, 1.58)
	_soft.pitch_scale = clampf(rpm / 1680.0, 0.62, 1.65)
	_hard.pitch_scale = clampf(rpm / 2940.0, 0.64, 1.45)
	var noise_db: float = _drive.engine_noise_db()
	_idle.volume_db = clampf(_amplitude(fade * 0.72 * sqrt(low)) + noise_db, SILENCE_DB, 0.0)
	_soft.volume_db = clampf(_amplitude(fade * 0.54 * sqrt(mid)) + noise_db, SILENCE_DB, 0.0)
	_hard.volume_db = clampf(_amplitude(fade * 0.64 * sqrt(high)) + noise_db, SILENCE_DB, 0.0)
	if Input.is_action_just_pressed(&"vehicle_horn") and _audible:
		_horn.play()
	_skid.pitch_scale = lerpf(0.58, 0.80, smoothstep(25.0, 61.0, _drive.speed_kmh()))
	_skid.volume_db = _amplitude(0.80 * _dynamics.slip_volume)
	if _audible:
		if _dynamics.sliding and not _skid.playing:
			_skid.play()
		elif _skid.playing and not _dynamics.sliding and _dynamics.slip_volume < 0.012:
			_skid.stop()

# Read-only access for integration tests and the presentation boundary.
func engine_rpm() -> float:
	return _engine.rpm

func engine_gear() -> int:
	return _engine.gear

func engine_rpm_limit() -> float:
	return _engine.profile.maximum_rpm

func _amplitude(value: float) -> float:
	return linear_to_db(maxf(0.00056, value))

static func material_clip(kind: int, zone: int) -> String:
	if zone == Dynamics.Zone.BED:
		return "splinter" if kind == Dynamics.Act.CRASH else "board"
	match kind:
		Dynamics.Act.BRUSH: return "brush"
		Dynamics.Act.CRASH: return "crush"
		_: return "panel"

func _on_impact(collider_id: int, point: Vector3, normal: Vector3, speed: float, tangent: float) -> void:
	var kind: int = Dynamics.act(speed, tangent, _drive.config.damage_threshold_mps)
	if kind == Dynamics.Act.SILENT or not _dynamics.accept_contact(collider_id) or not _audible:
		return
	var category := material_clip(kind, Dynamics.zone(point))
	var index := _impact_index % 3
	_impact_index += 1
	var level: float = Dynamics.gain(kind, speed, tangent)
	_impact.stream = _impacts[category][index]
	_impact.position = point
	_impact.pitch_scale = 0.95 if category == "board" or category == "splinter" else 0.58
	_impact.volume_db = _amplitude(level)
	_impact.play()
	if Dynamics.glass_relevant(kind, point, normal, speed):
		_glass.stream = _impacts["glass"][index]
		_glass.position = point
		_glass.pitch_scale = 0.87
		_glass.volume_db = _amplitude(level * 0.45)
		_glass.play()
