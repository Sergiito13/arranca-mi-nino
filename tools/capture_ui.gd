extends SceneTree

# Capture the actual Godot viewport; run without --headless.
func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var scene_path: String = "res://game/ui/title_screen.tscn"
	var output_path: String = "user://ui-preview.png"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scene="):
			scene_path = argument.trim_prefix("--scene=")
		elif argument.begins_with("--output="):
			output_path = argument.trim_prefix("--output=")
	if not scene_path.begins_with("res://game/") or change_scene_to_file(scene_path) != OK:
		push_error("Unable to load requested UI scene")
		quit(1)
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	if frame == null or frame.is_empty() or frame.save_png(output_path) != OK:
		push_error("Unable to save rendered viewport")
		quit(1)
		return
	print("Saved Godot viewport %s to %s" % [frame.get_size(), output_path])
	quit()
