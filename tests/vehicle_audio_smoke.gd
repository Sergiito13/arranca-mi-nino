extends SceneTree
const Model = preload("res://game/audio/dyna_engine_model.gd")
const AudioObserver = preload("res://game/audio/vehicle_audio.gd")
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
	_check(Model.skid_intensity(10, 10, 10) == 0.0, "no parking squeal")
	_check(Model.skid_intensity(40, 2, 10) == 0.0, "no gentle curve squeal")
	_check(Model.skid_intensity(40, -9.8, 10) > 0.95, "strong curve squeal")
	_check(Model.impact_category(0.1) == -1, "no tiny contact")
	_check(Model.impact_category(1.0) == 0, "light")
	_check(Model.impact_category(4.0) == 1, "medium")
	_check(Model.impact_category(7.0) == 2, "heavy")
	_check(InputMap.has_action(&"vehicle_horn"), "horn action")
	var observer = AudioObserver.new()
	for stream: AudioStream in [AudioObserver.IDLE, AudioObserver.SOFT, AudioObserver.HARD, AudioObserver.START, AudioObserver.HORN, AudioObserver.SKID]:
		_check(stream.get_length() > 0.5, "decoded MP3")
	_check(observer._loop(AudioObserver.IDLE).loop, "idle loops")
	observer.free()
	for category: String in AudioObserver.IMPACT_CATEGORIES:
		for i: int in range(5):
			var stream := load(AudioObserver.IMPACT_PATH % [category, i]) as AudioStream
			_check(stream != null and stream.get_length() > 0, "decoded impact")
	print("DYNA SOUND: ", checks - failures, "/", checks, " checks; gears ", seen, "; MP3 + 15 OGG decoded.")
	quit(1 if failures else 0)
