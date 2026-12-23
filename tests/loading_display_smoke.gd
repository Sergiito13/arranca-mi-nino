extends SceneTree

# Desktop-only smoke: observe real loading frames, then leave without saving.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	if change_scene_to_file("res://game/main.tscn") != OK:
		quit(1)
		return
	await process_frame
	await process_frame
	var play: Button = current_scene.get_node("%NewGameButton")
	play.pressed.emit()
	var observed: Array[int] = []
	for frame: int in range(360):
		await process_frame
		if current_scene != null and current_scene.name == &"LoadingScreen":
			var bar: ProgressBar = current_scene.get_node("%Progress")
			var value: int = roundi(bar.value)
			if observed.is_empty() or observed.back() != value:
				observed.append(value)
		elif current_scene != null and current_scene.name == &"DrivingSession":
			var map: MapRoot = current_scene.get_node("MapSlot").get_child(0) as MapRoot
			var valid: bool = map != null and map.manifest.map_id == &"subida_al_time" and 100 in observed
			print("Desktop measured progress: ", observed, "; correct Time map: ", valid)
			quit(0 if valid else 1)
			return
	push_error("Desktop loading did not complete")
	quit(1)
