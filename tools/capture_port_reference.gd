extends SceneTree
const PlantSectors = preload("res://game/world/plant_sector_stream.gd")
## Reference camera for the running map. Inputs are measured source metres in
## the same projection as the manifest, not adjusted for visual appearance.
## Render with Godot (GPU), -- --input=<json> --output=<directory>.
var _input: String = ""
var _output: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--input="): _input = argument.trim_prefix("--input=")
		if argument.begins_with("--output="): _output = argument.trim_prefix("--output=")
	if _input.is_empty() or _output.is_empty():
		push_error("Missing --input and --output"); quit(1); return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_input))
	if not parsed is Array or parsed.size() < 10:
		push_error("Expected >= 10 reference camera records"); quit(1); return
	if change_scene_to_file("res://game/driving_session.tscn") != OK: quit(1); return
	await process_frame
	await process_frame
	await physics_frame
	var session: Node3D = current_scene as Node3D
	var map: MapRoot = session.get("active_map") as MapRoot
	if map == null: push_error("Reference map failed to load"); quit(1); return
	var route: Path3D = map.get_node_or_null("TrafficRoutes/lp120_puerto") as Path3D
	if route == null or route.curve == null: push_error("Reference route unavailable"); quit(1); return
	# The comparison is a street-level photograph, not a HUD or vehicle render.
	# Only the inspection instance is changed; production scenes are untouched.
	session.get_node("CanvasLayer").visible = false
	var vehicle: Node3D = session.get("vehicle") as Node3D
	if vehicle != null:
		vehicle.visible = false
		vehicle.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := Camera3D.new()
	session.add_child(camera)
	camera.near = 0.06
	camera.far = 12000.0
	camera.current = true
	DirAccess.make_dir_recursive_absolute(_output)
	var records: Array[Dictionary] = []
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size = Vector2i(1280,720)
	# Move the normal streaming origin to each camera; do not reveal unloaded sectors.
	session.set_process(false)
	session.set_physics_process(false)
	var invalid: int = 0
	for item: Variant in parsed:
		if not item is Dictionary or not item.has_all(["id", "east_m", "north_m", "heading_deg"]):
			invalid += 1; continue
		var id: String = str(item.id)
		if not id.is_valid_filename(): invalid += 1; continue
		var factor: float = map.manifest.scale_factor
		var position := Vector3(float(item.east_m) * factor, 0.0, -float(item.north_m) * factor)
		var match_on_route: Dictionary = _closest_on_route(route.curve, position)
		var closest: Vector3 = match_on_route.point
		var tangent: Vector3 = match_on_route.tangent
		var off_m: float = Vector2(position.x - closest.x, position.z - closest.z).length() / factor
		# Camera elevation is estimated from the road deck and declared height;
		# GPS horizontal position and heading are preserved exactly.
		var height: float = float(item.get("camera_height_m", 1.65))
		var pitch: float = float(item.get("pitch_deg", -2.0))
		var vertical_fov: float = float(item.get("vertical_fov_deg", 53.0))
		if off_m > 20.0 or not is_finite(off_m) or height < 0.8 or height > 4.0:
			push_warning("Reference too far from selected LP-120: " + id); invalid += 1; continue
		var bearing: float = deg_to_rad(float(item.heading_deg))
		var heading := Vector3(sin(bearing),0,-cos(bearing))
		var horizontal := Vector3(tangent.x,0,tangent.z).normalized()
		var travel: float = 1.0 if heading.dot(horizontal)>=0.0 else -1.0
		var widths: PackedFloat32Array = route.get_meta(&"road_widths_m", PackedFloat32Array())
		if widths.size() != route.curve.point_count:
			push_error("Missing route lane metadata"); quit(1); return
		var n: int = match_on_route.index
		var width: float = lerpf(widths[n],widths[n+1],match_on_route.fraction)
		var side := Vector3(-horizontal.z,0,horizontal.x)
		var lane_fraction := 0.25 if width >= 4.7 else 0.0
		var vehicle_lane := closest + side * (width*lane_fraction*travel)
		# The camera is behind a windscreen in these photos. GPS offsets can
		# place it inside a wall or field; preserve its measured station and
		# heading, use the expected road lane, and publish the lateral shift.
		var gps_shift: float = Vector2(position.x-vehicle_lane.x,position.z-vehicle_lane.z).length()/factor
		position=vehicle_lane+Vector3.UP*height*factor
		# Dashcam pitch follows road grade plus the declared relative tilt.
		pitch += rad_to_deg(atan2(tangent.y,Vector2(tangent.x,tangent.z).length()))*travel
		var down: float = deg_to_rad(pitch)
		var direction := Vector3(sin(bearing) * cos(down), sin(down), -cos(bearing) * cos(down))
		camera.position = position
		camera.look_at(position + direction, Vector3.UP)
		camera.fov = vertical_fov
		camera.reset_physics_interpolation()
		(session.get("plant_sectors") as PlantSectors).prime(position, position)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var frame: Image = root.get_texture().get_image()
		var filename: String = id + ".png"
		if frame == null or frame.is_empty() or frame.save_png(_output.path_join(filename)) != OK:
			push_error("Capture failed: " + id); invalid += 1; continue
		records.append({"id": id, "game": filename, "source": item.get("file", ""), "source_east_m": item.east_m, "source_north_m": item.north_m, "heading_deg": item.heading_deg, "road_offset_m": off_m, "gps_lateral_adjustment_m": gps_shift, "camera_height_m_estimated": height, "pitch_deg_estimated": pitch, "vertical_fov_deg_estimated": vertical_fov, "game_position": [position.x, position.y, position.z]})
		print("REFERENCE %s offset=%.2fm heading=%.2f" % [id, off_m, float(item.heading_deg)])
	var metadata := FileAccess.open(_output.path_join("captures.json"), FileAccess.WRITE)
	if metadata != null:
		metadata.store_string(JSON.stringify(records, "  "))
		metadata.close()
	print("Captured %d reference viewpoints, %d invalid" % [records.size(), invalid])
	quit(0 if records.size() >= 10 and invalid == 0 else 1)

func _closest_on_route(curve: Curve3D, query: Vector3) -> Dictionary:
	var best: float = INF
	var closest := {"point":Vector3.ZERO,"index":0,"fraction":0.0,"tangent":Vector3.FORWARD}
	for index: int in range(curve.point_count - 1):
		var a: Vector3 = curve.get_point_position(index)
		var b: Vector3 = curve.get_point_position(index + 1)
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var aq := Vector2(query.x - a.x, query.z - a.z)
		var t: float = clampf(aq.dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var point: Vector3 = a.lerp(b, t)
		var distance: float = Vector2(point.x - query.x, point.z - query.z).length_squared()
		if distance < best:
			best = distance
			closest = {"point":point,"index":index,"fraction":t,"tangent":(b-a).normalized()}
	return closest
