class_name PerformancePanel
extends PanelContainer

const REFRESH_INTERVAL: float = 0.5

@onready var _heading: Label = %Heading
@onready var _details: Label = %Details

var _window_started_usec: int = 0
var _frames: int = 0
var _next_gpu_usec: int = 0
var _gpu: Dictionary = {}
var _worker: Thread
var _nvidia: String = ""
var _adapter: String = ""
var _enabled: bool = false

func _ready() -> void:
	hide()
	set_process(false)
	set_process_unhandled_input(false)
	_heading.text = tr(GameText.PERF_TITLE)

func activate() -> void:
	_enabled = true
	set_process_unhandled_input(true)
	_set_open(false)

func _unhandled_input(event: InputEvent) -> void:
	if _enabled and event.is_action_pressed(&"toggle_performance", false):
		_set_open(not visible)
		get_viewport().set_input_as_handled()

func _set_open(open: bool) -> void:
	visible = open
	_window_started_usec = Time.get_ticks_usec()
	_frames = 0
	_next_gpu_usec = 0
	if open:
		# Discover sensors only when requested, never in CI/headless mode.
		if DisplayServer.get_name() != "headless":
			_nvidia = PerformanceMetrics.nvidia_tool()
			_adapter = RenderingServer.get_video_adapter_name()
		_gpu.clear()
		_refresh(0, 0.0)
	# If hidden while sampling, finish collecting exactly that request.
	set_process(open or _worker != null)

func _process(_delta: float) -> void:
	if _worker != null and not _worker.is_alive():
		var result: Variant = _worker.wait_to_finish()
		_worker = null
		if visible:
			_gpu = result if result is Dictionary else {}
	if not visible:
		set_process(_worker != null)
		return
	var now: int = Time.get_ticks_usec()
	_frames += 1
	if _worker == null and not _nvidia.is_empty() and now >= _next_gpu_usec:
		_next_gpu_usec = now + int(PerformanceMetrics.GPU_INTERVAL * 1000000.0)
		_worker = Thread.new()
		if _worker.start(PerformanceMetrics.read_nvidia.bind(_nvidia, _adapter)) != OK:
			_worker = null
			_gpu.clear()
	var elapsed: float = float(now - _window_started_usec) / 1000000.0
	if elapsed >= REFRESH_INTERVAL:
		_refresh(roundi(float(_frames) / elapsed), elapsed * 1000.0 / float(_frames))
		_window_started_usec = now
		_frames = 0

func _refresh(fps: int, frame_ms: float) -> void:
	var frame: String = "%.1f ms" % frame_ms if frame_ms > 0 else tr(GameText.PERF_UNKNOWN)
	var memory: Dictionary = OS.get_memory_info()
	var ram: String = PerformanceMetrics.physical_ram(memory)
	var temperature: String = _metric("temperature", " °C")
	var utilisation: String = _metric("usage", " %")
	var vram: String = tr(GameText.PERF_UNKNOWN)
	if int(_gpu.get("used_mib", -1)) >= 0 and int(_gpu.get("total_mib", -1)) > 0:
		vram = "%.1f / %.1f GiB" % [float(_gpu["used_mib"]) / 1024.0, float(_gpu["total_mib"]) / 1024.0]
	_details.text = "\n".join([
		tr(GameText.PERF_FRAME) % [fps, frame],
		tr(GameText.PERF_CPU) % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
		tr(GameText.PERF_RAM) % ram,
		tr(GameText.PERF_GPU) % [temperature, utilisation],
		tr(GameText.PERF_VRAM) % vram,
		tr(GameText.PERF_DRAW_CALLS) % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	])

func _metric(key: String, suffix: String) -> String:
	var value: int = int(_gpu.get(key, -1))
	return str(value) + suffix if value >= 0 else tr(GameText.PERF_UNKNOWN)

func _exit_tree() -> void:
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
