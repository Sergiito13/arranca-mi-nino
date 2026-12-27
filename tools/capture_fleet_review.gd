extends SceneTree
## Render actual FleetCatalog vehicles on the practice pad with the exact light
## nodes from the production driving session. No materials, meshes or saves edited.
const IDS: Array[StringName] = [&"dyna", &"bus_tilp", &"lancia_037", &"corsa_cicar"]
const ANGLES: Array[Vector3] = [Vector3(-1, 0.42, -1.3), Vector3(1, 0.42, 1.3), Vector3(0, 0.10, -1), Vector3(-1, 0.10, 0), Vector3(0, 0.10, 1)]
const NAMES: Array[String] = ["front-three-quarter", "rear-three-quarter", "front", "side", "rear"]
var _out: String = ""
var _camera: Camera3D
var _manifest: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_out = arg.trim_prefix("--output=")
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		push_error("A graphics renderer and --output are required")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK and not DirAccess.dir_exists_absolute(_out):
		push_error("Cannot create output directory")
		quit(2)
		return
	var lighting: Node = (load("res://game/driving_session.tscn") as PackedScene).instantiate()
	for node_name: String in ["WorldEnvironment", "Sun"]:
		var node: Node = lighting.get_node(node_name)
		lighting.remove_child(node)
		node.owner = null
		root.add_child(node)
	lighting.free()
	var track: MapRoot = (load("res://game/world/test_track.tscn") as PackedScene).instantiate()
	root.add_child(track)
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.current = true
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for id: StringName in IDS:
		var drive: VehicleDrive = FleetCatalog.scene_for(id).instantiate()
		root.add_child(drive)
		drive.reset_to(Transform3D(Basis.IDENTITY, Vector3(5, 0.75, 4)))
		drive.cargo.set_count(6 if id == &"dyna" else 0)
		drive.set_controls(0, 0, 0)
		var body: CharacterBody3D = drive.body as CharacterBody3D
		for i: int in range(45):
			await physics_frame
		if not body.is_on_floor():
			push_error("Vehicle was not grounded: " + str(id))
			quit(1)
			return
		drive.set_physics_process(false)
		var visual: Node3D = body.get_node("Visual")
		visual.set_physics_process(false)
		var points: PackedVector3Array = _mesh_corners(visual)
		if points.is_empty():
			push_error("Vehicle has no visible mesh bounds: " + str(id))
			quit(1)
			return
		var bounds := AABB(points[0], Vector3.ZERO)
		for point: Vector3 in points:
			bounds = bounds.expand(point)
		var center: Vector3 = bounds.get_center()
		for i: int in range(ANGLES.size()):
			var angle: Vector3 = ANGLES[i]
			# Bus reference depicts the doors; retain its passenger side profile.
			if i == 3 and id == &"bus_tilp":
				angle.x = 1.0
			_camera.global_position = center + angle.normalized() * 12.0
			_camera.look_at(center, Vector3.UP)
			var inv: Transform3D = _camera.global_transform.affine_inverse()
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			for point: Vector3 in points:
				var p: Vector3 = inv * point
				low = low.min(Vector2(p.x, p.y))
				high = high.max(Vector2(p.x, p.y))
			var span: Vector2 = high - low
			var aspect: float = float(root.size.x) / float(root.size.y)
			_camera.set_orthogonal(maxf(span.y, span.x / aspect) * 1.20, 0.05, 2000)
			_camera.reset_physics_interpolation()
			for frame: int in range(3):
				await process_frame
				await RenderingServer.frame_post_draw
			var filename: String = str(id) + "-" + NAMES[i] + ".png"
			var image: Image = root.get_texture().get_image()
			if image.save_png(_out.path_join(filename)) != OK:
				push_error("Cannot save " + filename)
				quit(1)
				return
			_manifest.append({"vehicle": str(id), "view": NAMES[i], "file": filename, "resolution": [image.get_width(), image.get_height()], "model_bounds_m": str(bounds.size), "orthographic_size": _camera.size, "grounded": body.is_on_floor()})
			print("CAPTURE ", filename)
		drive.queue_free()
		await process_frame
	var file := FileAccess.open(_out.path_join("manifest.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot save capture manifest")
		quit(1)
		return
	file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_video_adapter_name(), "lighting": "WorldEnvironment and Sun from driving_session.tscn", "location": "test_track practice pad", "views": _manifest}, "\t") + "\n")
	file.close()
	print("FLEET_VIEWS ", _manifest.size(), "/", IDS.size() * NAMES.size())
	quit(0 if _manifest.size() == IDS.size() * NAMES.size() else 1)

func _mesh_corners(visual: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or str(mesh.get_path()).contains("/RoadContactShadow/"):
			continue
		var box: AABB = mesh.get_aabb()
		for i: int in range(8):
			points.append(mesh.global_transform * box.get_endpoint(i))
	return points
