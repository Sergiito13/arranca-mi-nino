extends SceneTree
## GPU-only inspection of the production driving scene. Run compare_time_gps.ps1.
## The source images are never imported or drawn in Godot.
const INDEX := "res://docs/referencias-mapillary/indice.json"
const SESSION := "res://game/driving_session.tscn"
const SHOTS := [2, 7, 13, 17, 30, 34, 37, 47, 55, 60, 66, 72, 79, 86, 93, 100, 104, 111, 117, 126]
const SIZE := Vector2i(1024, 768)
const EYE_M := 1.50
const FOV_DEG := 62.0
const HEADER := "photo,sample,direction,lateral_m,bearing,delta,compass,x,z,road_y,file,lat,lon,id,pitch_deg,eye_m,vfov_deg,render"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or not args[0].is_valid_identifier():
		push_error("Use a GPU and one review name, e.g. -- r1")
		quit(1)
		return
	var folder := ProjectSettings.globalize_path("res://.time-review/").path_join(args[0])
	if DirAccess.dir_exists_absolute(folder) or not FileAccess.file_exists(INDEX):
		push_error("Use a new review folder and extract " + INDEX + " first")
		quit(1)
		return
	var index_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not index_data is Dictionary or index_data.get("images", []).size() != 132:
		push_error("Expected the 132 original Mapillary entries")
		quit(1)
		return

	# Keep the original lighting and full-screen grade. The camera, 4:3 viewport
	# and hidden HUD only exist in this process. No changes to video preferences.
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var session := (load(SESSION) as PackedScene).instantiate()
	viewport.add_child(session)
	await process_frame
	var map := session.get("active_map") as MapRoot
	if map == null or map.manifest.map_id != &"subida_al_time":
		push_error("Expected the LP-1 driving scene")
		quit(1)
		return
	var curve := (map.get_node("TrafficRoutes/lp1_principal") as Path3D).curve
	session.get_node("CanvasLayer").visible = false
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.fov = FOV_DEG
	camera.far = 6000.0
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Cannot create " + folder)
		quit(1)
		return
	var csv := FileAccess.open(folder.path_join("samples.csv"), FileAccess.WRITE)
	if csv == null:
		push_error("Cannot write samples.csv")
		quit(1)
		return
	csv.store_line(HEADER)
	var images: Array = index_data["images"]
	for number: int in range(images.size()):
		var entry: Dictionary = images[number]
		var position := _project(entry, map.manifest)
		var heading := float(entry["compass"])
		var match_data := _nearest(position, curve, heading)
		var pitch := float(match_data["pitch"])
		var render_name := ""
		if number in SHOTS:
			render_name = "godot-%03d.png" % number
			camera.position = Vector3(position.x, float(match_data["height"]) + EYE_M, position.y)
			# North is -Z. Positive compass angles turn toward +X.
			camera.rotation_degrees = Vector3(pitch, -heading, 0.0)
			camera.reset_physics_interpolation()
			await process_frame
			await RenderingServer.frame_post_draw
			var frame := viewport.get_texture().get_image()
			if viewport.get_camera_3d() != camera or frame == null or frame.get_size() != SIZE \
					or frame.save_png(folder.path_join(render_name)) != OK:
				push_error("Capture failed for " + render_name)
				quit(1)
				return
			print("Captured ", render_name, " at ", camera.position, " compass ", heading)
		csv.store_csv_line(PackedStringArray([
			str(number), "%.2f" % match_data["sample"], "+" if absf(match_data["delta"]) < 90.0 else "-",
			"%.3f" % match_data["lateral"], "%.3f" % match_data["bearing"], "%.3f" % match_data["delta"],
			"%.3f" % heading, "%.4f" % position.x, "%.4f" % position.y, "%.4f" % match_data["height"],
			entry["file"], "%.7f" % entry["lat"], "%.7f" % entry["lon"], str(entry["id"]),
			"%.3f" % pitch, str(EYE_M), str(FOV_DEG), render_name
		]))
	csv.close()
	print("Completed ", SHOTS.size(), " GPS views in ", folder)
	quit(0)

func _project(entry: Dictionary, manifest: MapManifest) -> Vector2:
	# Same local metric frame as generate_time_map._prepare_bounds().
	var east := (float(entry["lon"]) - manifest.origin_longitude_deg) * 111320.0
	var north := (float(entry["lat"]) - manifest.origin_latitude_deg) * 110540.0
	return Vector2(east * cos(deg_to_rad(manifest.origin_latitude_deg)), -north) * manifest.scale_factor

func _nearest(pos: Vector2, curve: Curve3D, heading: float) -> Dictionary:
	# Project onto the generated road only for height, tangent and reporting.
	# There is no centering or snapping of the actual camera's GPS XZ or yaw.
	var best := INF
	var nearest := 0
	var weight := 0.0
	for i: int in range(curve.point_count - 1):
		var a := curve.get_point_position(i)
		var b := curve.get_point_position(i + 1)
		var segment := Vector2(b.x - a.x, b.z - a.z)
		var offset := pos - Vector2(a.x, a.z)
		var proportion := clampf(offset.dot(segment) / segment.length_squared(), 0.0, 1.0)
		var error := (offset - proportion * segment).length_squared()
		if error >= best:
			continue
		best = error
		nearest = i
		weight = proportion
	var start := curve.get_point_position(nearest)
	var end := curve.get_point_position(nearest + 1)
	var span := Vector2(end.x - start.x, end.z - start.z)
	var relative := pos - Vector2(start.x, start.z)
	var bearing := fposmod(rad_to_deg(atan2(span.x, -span.y)), 360.0)
	var delta := wrapf(heading - bearing, -180.0, 180.0)
	var height := lerpf(start.y, end.y, weight)
	var grade := _view_grade(curve, nearest, weight, absf(delta) < 90.0)
	# Estimated from road vanishing points near y=525 and y=495 at 768px.
	# Neither pitch nor lens calibration is available in the index.
	var mount_angle := 12.5 if absf(delta) < 90.0 else 10.0
	return {
		"sample": nearest + weight, "lateral": span.normalized().cross(relative),
		"bearing": bearing, "delta": delta, "height": height,
		"pitch": mount_angle + rad_to_deg(atan(grade))
	}

func _view_grade(curve: Curve3D, segment: int, fraction: float, forward: bool) -> float:
	# Smooth the estimated tilt across ten spans (about 20 game metres).
	# The raw two-metre slope can flip sign just after a summit, e.g. photo 030.
	var position := curve.get_point_position(segment).lerp(curve.get_point_position(segment + 1), fraction)
	var first_height := position.y
	var distance := 0.0
	var step := 1 if forward else -1
	var index := segment + 1 if forward else segment
	for i: int in range(10):
		if index < 0 or index >= curve.point_count:
			break
		var next := curve.get_point_position(index)
		distance += Vector2(next.x - position.x, next.z - position.z).length()
		position = next
		index += step
	return (position.y - first_height) / maxf(distance, 0.001)
