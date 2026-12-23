extends SceneTree

# Desktop-only check, no settings file writes. This process owns its window.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Display smoke must use the actual desktop renderer")
		quit(1)
		return
	var preferences: Node = root.get_node("VideoPreferences")
	var baseline: Dictionary = preferences.get("current").duplicate()
	var draft: Dictionary = baseline.duplicate()
	draft["mode"] = 0
	draft["resolution"] = preferences.supported_resolutions()[0]
	draft["quality"] = 1
	draft["vsync"] = false
	draft["fps"] = 30
	draft["brightness"] = 70
	var applied: bool = preferences.apply_runtime(draft) == OK
	for frame: int in range(6):
		await process_frame
	var target: Vector2i = VideoConfig.RESOLUTIONS[int(draft["resolution"])]
	var dimmer: ColorRect = preferences.get("_dimmer") as ColorRect
	var windowed: bool = root.mode == Window.MODE_WINDOWED and root.size == target
	var sync_disabled: bool = DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
	var rendering: bool = root.msaa_3d == Viewport.MSAA_2X and Engine.max_fps == 30 and absf(dimmer.color.a - 0.3) < 0.001
	print("Desktop mode: %s resolution: %s VSync: %s MSAA: %s FPS cap: %s dimmer: %.2f" % [root.mode, root.size, DisplayServer.window_get_vsync_mode(), root.msaa_3d, Engine.max_fps, dimmer.color.a])
	# Check fullscreen on this short-lived test window; never change OS resolution.
	draft["mode"] = 1
	var fullscreen_applied: bool = preferences.apply_runtime(draft) == OK
	for frame: int in range(6):
		await process_frame
	var fullscreen: bool = root.mode == Window.MODE_FULLSCREEN and root.size == preferences.native_resolution()
	print("Fullscreen mode: %s native resolution: %s window: %s" % [root.mode, preferences.native_resolution(), root.size])
	preferences.apply_runtime(baseline)
	var success: bool = applied and windowed and sync_disabled and rendering and fullscreen_applied and fullscreen
	if not success:
		push_error("Desktop video settings did not match actual display state")
	quit(0 if success else 1)
