extends SceneTree
## Capture the actual imported Corsa on the real map (no edits to game scenes).
var output := ""
func _initialize() -> void:
	call_deferred("_run")

func _save(name: String) -> void:
	for frame: int in range(4):
		await process_frame
		await RenderingServer.frame_post_draw
	var filename := output.path_join(name + ".png")
	if root.get_texture().get_image().save_png(filename) != OK:
		push_error("Cannot save " + filename)
		quit(1)
	print("Captured ", name)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	if output.is_empty():
		quit(2)
		return
	root.get_node("SceneLoader").set("_selected_map", load("res://game/world/subida_al_time/subida_al_time.tscn"))
	var session: Node3D = (load("res://game/driving_session.tscn") as PackedScene).instantiate()
	session.set("vehicle_scene", FleetCatalog.scene_for(&"corsa_cicar"))
	root.add_child(session)
	await process_frame
	var drive: VehicleDrive = session.get("vehicle")
	if drive == null:
		push_error("Corsa session failed")
		quit(1)
		return
	for tick: int in range(45):
		await physics_frame
	var world_camera: Camera3D = root.get_camera_3d()
	var review := Camera3D.new()
	root.add_child(review)
	review.current = true
	review.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	review.set_orthogonal(2.0, 0.045, 2000)
	session.get_node("CanvasLayer").visible = false
	var views := [
		["front-three-quarter", Vector3(-3.2, 1.65, -4.7)],
		["rear-three-quarter", Vector3(3.2, 1.8, 4.0)],
		["front", Vector3(0, 0.93, -5)],
		["side", Vector3(-5, 0.93, 0)],
		["rear", Vector3(0, 1.16, 3.5)],
	]
	for view: Array in views:
		var pose: Transform3D = drive.body.global_transform
		review.global_position = pose * view[1]
		review.look_at(pose * Vector3(0, 0.74, 0), Vector3.UP)
		review.reset_physics_interpolation()
		await _save(view[0])
	world_camera.current = true
	review.queue_free()
	session.get_node("CanvasLayer").visible = true
	var start: Vector3 = drive.body.global_position
	Input.action_press("accelerate", 0.35)
	for tick: int in range(120):
		await physics_frame
	Input.action_release("accelerate")
	var travelled: float = drive.body.global_position.distance_to(start)
	print("Corsa real-map driving: ", travelled, " m; speed ", drive.speed_kmh(), " km/h; condition ", drive.condition_percent())
	await _save("driving")
	quit(0 if travelled > 1.0 and drive.body.is_on_floor() and drive.condition_percent() == 100.0 else 1)
