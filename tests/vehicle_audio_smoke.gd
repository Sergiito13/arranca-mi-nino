extends SceneTree
const Model = preload("res://game/audio/dyna_engine_model.gd")
const AudioObserver = preload("res://game/audio/vehicle_audio.gd")
const Dynamics = preload("res://game/audio/vehicle_sound_dynamics.gd")
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _run() -> void:
	var model = Model.new()
	_check(model.gear == 1 and is_equal_approx(model.rpm, 780.0), "idle")
	_check(Model.RATIOS == [4.313, 2.330, 1.436, 1.0, 0.838], "Toyota ratios")
	_check(is_equal_approx(Model.FINAL_DRIVE, 3.727), "Toyota final drive")
	_check(is_equal_approx(Model.REVERSE_RATIO, 4.220), "Toyota reverse")
	var seen: Array[int] = []
	for i: int in range(1200):
		model.advance(float(i) * 0.027, 1.0, 1.0 / 60.0)
		if model.gear not in seen:
			seen.append(model.gear)
		_check(model.rpm >= Model.IDLE_RPM and model.rpm <= Model.MAX_RPM, "RPM range")
	_check(seen == [1, 2, 3, 4, 5], "all forward gears")
	for i: int in range(1200):
		model.advance(maxf(0.0, 32.4 - float(i) * 0.027), 0.0, 1.0 / 60.0)
	_check(model.gear == 1, "downshift to first")
	for i: int in range(300):
		model.advance(-3.0, 1.0, 1.0 / 60.0)
	_check(model.gear == -1 and model.rpm > Model.IDLE_RPM, "reverse RPM")
	_check(model.pitch() > 1.0 and model.pitch() <= 2.3, "pitch rises")
	var dynamics = Dynamics.new()
	for i: int in range(60):
		dynamics.advance(1.0/60, Vector3(0.9,0,-13), true, 0.30, 0.30)
	_check(not dynamics.sliding, "ordinary turn stays silent")
	for i: int in range(60):
		dynamics.advance(1.0/60, Vector3(1.0,0,-14), true, 1.4, 1.0)
	_check(dynamics.sliding and dynamics.slip_volume > 0.0, "loaded grip saturation and measured sideslip")
	for i: int in range(60):
		dynamics.advance(1.0/60, Vector3(1.0,0,-14), false, 1.4, 1.0)
	_check(not dynamics.sliding and dynamics.slip_volume < 0.012, "airborne stays silent")
	_check(Dynamics.act(0.1, 0.0, 6.0) == Dynamics.Act.SILENT, "tiny contact silent")
	_check(Dynamics.act(0.4, 5.0, 6.0) == Dynamics.Act.BRUSH, "metal scrape")
	_check(Dynamics.act(4.0, 0.0, 6.0) == Dynamics.Act.DENT, "moderate impact")
	_check(Dynamics.act(8.0, 0.0, 6.0) == Dynamics.Act.CRASH, "strong impact")
	_check(Dynamics.zone(Vector3(0,1.5,1.6)) == Dynamics.Zone.BED, "wood contact")
	_check(AudioObserver.material_clip(Dynamics.Act.CRASH, Dynamics.Zone.BED) == "splinter", "wood crash")
	_check(Dynamics.glass_relevant(Dynamics.Act.CRASH, Vector3(0,1.4,-1.5), Vector3.BACK, 9.0), "front glass on severe collision")
	_check(not Dynamics.glass_relevant(Dynamics.Act.CRASH, Vector3(0,1.4,1.5), Vector3.FORWARD, 9.0), "no glass on bed collision")
	_check(dynamics.accept_contact(9) and not dynamics.accept_contact(9), "impact cooldown")
	_check(InputMap.has_action(&"vehicle_horn"), "horn action")
	var observer = AudioObserver.new()
	for stream: AudioStream in [AudioObserver.IDLE, AudioObserver.SOFT, AudioObserver.HARD, AudioObserver.START, AudioObserver.HORN, AudioObserver.SKID]:
		_check(stream.get_length() > 0.5, "decoded WAV")
	_check(observer._loop(AudioObserver.IDLE).loop_mode == AudioStreamWAV.LOOP_FORWARD, "idle loops")
	observer.free()
	for category: String in AudioObserver.IMPACT_CATEGORIES:
		for i: int in range(3):
			var stream := load(AudioObserver.IMPACT_PATH % [category, i]) as AudioStream
			_check(stream != null and stream.get_length() > 0, "decoded impact")
	print("DYNA SOUND: ", checks - failures, "/", checks, " checks; gears ", seen, "; Six WAV sources + 18 material variants decoded.")
	quit(1 if failures else 0)
