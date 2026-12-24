extends Node

const SAVE_PATH: String = "user://video_settings_v1.json"
const QUALITY_MODES: Array[Viewport.MSAA] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]

var current: Dictionary = VideoConfig.defaults()
var _dimmer: ColorRect

func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_dimmer = ColorRect.new()
	_dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dimmer.color = Color.TRANSPARENT
	layer.add_child(_dimmer)
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stored: Dictionary = VideoConfig.read(SAVE_PATH)
	if not stored.is_empty():
		apply_runtime(stored)
	else:
		# Preserve the launch window chosen by Godot/CLI on first run.
		current = normalized(current)
		_apply_rendering(current)

func native_resolution() -> Vector2i:
	return Vector2i(1280, 720) if DisplayServer.get_name() == "headless" else DisplayServer.screen_get_size()

func supported_resolutions() -> Array[int]:
	var choices: Array[int] = []
	if DisplayServer.get_name() == "headless":
		for index: int in range(VideoConfig.RESOLUTIONS.size()):
			choices.append(index)
		return choices
	var available: Vector2i = DisplayServer.screen_get_usable_rect().size
	for index: int in range(VideoConfig.RESOLUTIONS.size()):
		var size: Vector2i = VideoConfig.RESOLUTIONS[index]
		if size.x <= available.x and size.y + 32 <= available.y:
			choices.append(index)
	if choices.is_empty():
		choices.append(0)
	return choices

func normalized(data: Dictionary) -> Dictionary:
	var validated: Dictionary = VideoConfig.validate(data)
	if validated.is_empty():
		return {}
	var supported: Array[int] = supported_resolutions()
	if not int(validated["resolution"]) in supported:
		validated["resolution"] = supported.back()
	return validated

func apply_and_save(data: Dictionary, path: String = SAVE_PATH) -> Error:
	var validated: Dictionary = normalized(data)
	if validated.is_empty():
		return ERR_INVALID_DATA
	var error: Error = VideoConfig.write(path, validated)
	if error != OK:
		return error
	return apply_runtime(validated)

func apply_runtime(data: Dictionary) -> Error:
	var validated: Dictionary = normalized(data)
	if validated.is_empty():
		return ERR_INVALID_DATA
	current = validated
	if DisplayServer.get_name() != "headless":
		var window: Window = get_window()
		if int(current["mode"]) == 1:
			if window.mode != Window.MODE_FULLSCREEN:
				window.mode = Window.MODE_FULLSCREEN
		else:
			var target_size: Vector2i = VideoConfig.RESOLUTIONS[int(current["resolution"])]
			var resize: bool = window.mode != Window.MODE_WINDOWED or window.size != target_size
			if resize:
				window.mode = Window.MODE_WINDOWED
				window.size = target_size
				var bounds: Rect2i = DisplayServer.screen_get_usable_rect()
				window.position = bounds.position + (bounds.size - window.size) / 2
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if current["vsync"] else DisplayServer.VSYNC_DISABLED)
	_apply_rendering(current)
	return OK

func _apply_rendering(data: Dictionary) -> void:
	Engine.max_fps = int(data["fps"])
	get_viewport().msaa_3d = QUALITY_MODES[int(data["quality"])]
	_dimmer.color = Color(0.0, 0.0, 0.0, 1.0 - float(data["brightness"]) / 100.0)
