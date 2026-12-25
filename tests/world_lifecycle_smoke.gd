extends SceneTree
## Same-process regression for cancellation and resource ownership.
func _initialize() -> void: call_deferred("_run")

func _wait_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			for i: int in range(10): await process_frame
			return true
	return false

func _run() -> void:
	var loader: Node = root.get_node("SceneLoader")
	if change_scene_to_file("res://game/main.tscn") != OK or not await _wait_scene("res://game/main.tscn"):
		_fail("Menu unavailable"); return
	# Cancel after letting the loader start its threaded request.
	if loader.start_driving() != OK:
		_fail("Cannot begin cancelled load"); return
	await process_frame
	await process_frame
	await process_frame
	if loader.return_to_menu() != OK or not await _wait_scene("res://game/main.tscn"):
		_fail("Cancelled load did not return to menu"); return
	var deadline: int = Time.get_ticks_msec()+30000
	while not loader.get("_retired_jobs").is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not loader.get("_retired_jobs").is_empty() or loader.has_pending_load():
		_fail("Threaded job not drained after cancellation"); return
	var menu_resources: float = 0.0
	for i: int in range(2):
		if loader.start_driving() != OK or not await _wait_scene("res://game/driving_session.tscn"):
			_fail("Driving session load failed"); return
		var world: Node = current_scene.get("active_map")
		if not is_instance_valid(world) or not is_instance_valid(current_scene.get("vehicle")) or loader.get("_prepared_map") != null:
			_fail("Prepared map not transferred"); return
		var active_resources: float = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
		if loader.return_to_menu() != OK or not await _wait_scene("res://game/main.tscn"):
			_fail("Return to menu failed"); return
		var resources: float = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
		if is_instance_valid(world) or loader.get("_selected_map") != null or loader.get("_prepared_map") != null or resources >= active_resources * 0.5:
			_fail("Map remained resident after exit"); return
		if i == 0: menu_resources = resources
		elif resources > menu_resources + 20:
			_fail("Resources grow between reentries"); return
		print("Lifecycle ",i+1,": resources ",active_resources," -> ",resources)
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
