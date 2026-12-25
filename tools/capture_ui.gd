extends SceneTree

# Capture the actual Godot viewport; run without --headless.
func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var scene_path: String = "res://game/ui/title_screen.tscn"
	var output_path: String = "user://ui-preview.png"
	var loading_previews: bool = false
	var drive_sample: bool = false
	var performance_panel: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--output="):
			output_path = argument.trim_prefix("--output=")
		elif argument == "--loading-previews":
			loading_previews = true
		elif argument == "--drive-sample":
			drive_sample = true
		elif argument == "--performance-panel":
			performance_panel = true
	if not scene_path.begins_with("res://game/") or change_scene_to_file(scene_path) != OK:
		push_error("Unable to load requested UI scene")
		quit(1)
		return
	await process_frame
	await process_frame
	if loading_previews:
		if current_scene == null or not current_scene.has_method("present_preview"):
			push_error("Loading previews need the dedicated loading screen")
			quit(1)
			return
		var fractions: Array[float] = [0.84, 0.62, 0.78, 0.42]
		for index: int in range(LoadingCatalog.count()):
			current_scene.call("present_preview", index, fractions[index])
			await process_frame
			await RenderingServer.frame_post_draw
			var card: LoadingCard = current_scene.get("active_card") as LoadingCard
			var preview: Image = root.get_texture().get_image()
			var path: String = output_path.path_join("loading-%s.png" % card.card_id)
			if preview == null or preview.is_empty() or preview.save_png(path) != OK:
				push_error("Unable to save loading preview")
				quit(1)
				return
			print("Saved Godot viewport %s to %s" % [preview.get_size(), path])
		quit()
		return
	if performance_panel:
		var action: InputEventAction = InputEventAction.new()
		action.action = &"toggle_performance"
		action.pressed = true
		Input.parse_input_event(action)
		await process_frame
		action.pressed = false
		Input.parse_input_event(action)
	if drive_sample:
		if current_scene == null or current_scene.name != &"DrivingSession":
			push_error("Drive sample requires the real driving session")
			quit(1)
			return
		Input.action_press(&"accelerate")
		for tick: int in range(75):
			await physics_frame
		Input.action_release(&"accelerate")
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	if frame == null or frame.is_empty() or frame.save_png(output_path) != OK:
		push_error("Unable to save rendered viewport")
		quit(1)
		return
	print("Saved Godot viewport %s to %s" % [frame.get_size(), output_path])
	quit()
