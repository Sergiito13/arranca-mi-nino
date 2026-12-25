extends SceneTree
## Inspect the exact game vehicle under neutral lighting. No new asset,
## no map or game state changes. Gameplay comparisons use capture_truck.gd.
var _output := "user://"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	var stage := Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#f1f0ee")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f5f4ed")
	environment.ambient_light_energy = 0.81
	world.environment = environment
	stage.add_child(world)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60)
	var floor_instance := MeshInstance3D.new()
	floor_instance.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#b4b4b4")
	floor_material.metallic_specular = 0.0
	floor_material.roughness = 0.95
	floor_instance.material_override = floor_material
	stage.add_child(floor_instance)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, 142, 0)
	key.light_color = Color("#fff9f0")
	key.light_energy = 0.68
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 15.0
	key.shadow_blur = 3.0
	key.shadow_opacity = 0.36
	stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-42, -38, 0)
	fill.light_color = Color("#e7f2ff")
	fill.light_energy = 0.28
	stage.add_child(fill)
	var truck: VehicleDrive = preload("res://game/vehicles/white_truck.tscn").instantiate()
	stage.add_child(truck)
	truck.set_physics_process(false)
	var visual: Node3D = truck.body.get_node("Visual")
	visual.set_physics_process(false)
	visual.get_node("RoadContactShadow").follow_ground(visual.get("_hubs"), preload("res://game/vehicles/truck_dimensions.gd").TYRE_RADIUS, true)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	var target := Vector3(0, 1.36, 0)
	var positions: Array[Vector3] = [Vector3(0,1.36,-5.7),Vector3(-6,1.36,0),Vector3(0,1.36,5.7),Vector3(-6.95,2.02,-4.75)]
	var labels: Array[String] = ["truck-front", "truck-side", "truck-rear", "truck-three-quarter"]
	for i: int in range(positions.size()):
		camera.position = positions[i]
		camera.look_at(target, Vector3.UP)
		camera.set_orthogonal((778.0 if i == 3 else 720.0) * preload("res://game/vehicles/truck_dimensions.gd").METRES_PER_PIXEL, 0.1, 150.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame.save_png(_output.path_join(labels[i] + ".png")) != OK:
			quit(1)
			return
		print("Studio inspection, actual game asset: ", labels[i])
	if "--details" in OS.get_cmdline_user_args():
		var detail_targets: Array[Vector3] = [Vector3(-0.57,0.72,-1.5),Vector3(-0.82,1.27,-0.75),Vector3(0.48,0.72,1.5)]
		var detail_positions: Array[Vector3] = [Vector3(-2.32,1.22,-5.7),Vector3(-6,1.27,-0.75),Vector3(2.05,1.16,5.7)]
		var detail_labels: Array[String] = ["detail-headlamp","detail-door","detail-rear-lamp"]
		var detail_sizes: Array[float] = [0.77,2.13,0.83]
		for i: int in range(detail_labels.size()):
			camera.position = detail_positions[i]
			camera.look_at(detail_targets[i],Vector3.UP)
			camera.set_orthogonal(detail_sizes[i],0.1,150.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var detail := root.get_texture().get_image()
			if detail.save_png(_output.path_join(detail_labels[i] + ".png")) != OK:
				quit(1)
				return
			print("Studio inspection, actual game asset: ", detail_labels[i])
	stage.queue_free()
	await process_frame
	quit(0)
