extends SceneTree
## GPU capture of a real over-speed corner from the normal LP-1 spawn.
## No modification to vehicle state, friction, collision or loss thresholds.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var output: String = "user://"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if change_scene_to_file("res://game/driving_session.tscn") != OK:
		quit(1)
		return
	await process_frame
	await process_frame
	var truck: VehicleDrive = current_scene.get("vehicle")
	var contacts: Array[float] = []
	truck.contact_observed.connect(func(speed: float) -> void: contacts.append(speed))
	for tick: int in range(24):
		await physics_frame
	await RenderingServer.frame_post_draw
	var departure: String = output.path_join("cargo-full.png")
	if root.get_texture().get_image().save_png(departure) != OK:
		quit(1)
		return
	print("Captured ", departure)
	Input.action_press(&"accelerate")
	for tick: int in range(420):
		if tick == 165:
			Input.action_press(&"steer_left")
		await physics_frame
		if truck.cargo.count() < truck.cargo.CAPACITY:
			print("Spill tick ", tick, " speed ", truck.speed_kmh(), " km/h, lateral ", truck.lateral_accel_mps2, " m/s2, contacts ", contacts)
			break
	Input.action_release(&"accelerate")
	Input.action_release(&"steer_left")
	if truck.cargo.count() != truck.cargo.CAPACITY - 1:
		push_error("Expected one real loss on this line")
		quit(1)
		return
	for tick: int in range(22):
		await physics_frame
		if tick in [9, 21]:
			await RenderingServer.frame_post_draw
			var path: String = output.path_join("cargo-%02d.png" % tick)
			if root.get_texture().get_image().save_png(path) != OK:
				quit(1)
				return
			print("Captured ", path)
	quit(0)
