extends SceneTree
func _initialize()->void: call_deferred("_run")
func _run()->void:
	if FileAccess.file_exists("res://docs/referencias-mapillary-dia.zip") or ResourceLoader.exists("res://tests/test_runner.gd") or ResourceLoader.exists("res://tools/generate_time_map.gd") or ResourceLoader.exists("res://assets/audio/dyna/motor_diesel_ralenti.mp3"):
		push_error("Development references leaked into PCK");quit(1);return
	if not FileAccess.file_exists("res://assets/LICENCIAS.md"):
		push_error("Licenses missing from PCK");quit(1);return
	if change_scene_to_file("res://game/main.tscn")!=OK:quit(1);return
	await process_frame
	await process_frame
	if root.get_node("SceneLoader").start_driving()!=OK:quit(1);return
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if current_scene!=null and current_scene.name=="DrivingSession":
			var truck:Node=current_scene.get("vehicle")
			if not is_instance_valid(truck):push_error("Exported vehicle unavailable");quit(1);return
			for i:int in range(10):await physics_frame
			Input.action_press("accelerate")
			for i:int in range(90):await physics_frame
			Input.action_release("accelerate")
			if truck.speed_kmh()<1.0:push_error("Exported game does not drive");quit(1);return
			print("PCK OK: licenses included, source references excluded, menu->load->drive verified, speed=",truck.speed_kmh())
			root.get_node("SceneLoader").return_to_menu()
			await process_frame
			await process_frame
			quit();return
	push_error("Exported load timed out");quit(1)
