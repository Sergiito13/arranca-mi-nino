extends SceneTree
## Compare the actual route scene to the new geographic source (not its labels).
## The normalized source is part of the map; test both directions of geometric
## fidelity so missing sections and invented sections cannot silently pass.
const MAP_DIR: String = "res://game/world/subida_al_time/"
const MAX_XY_ERROR_M: float = 2.0
const MAX_LENGTH_ERROR_FRACTION: float = 0.015

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var input: String = MAP_DIR + "manifiesto-mapa.json"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source="): input = argument.trim_prefix("--source=")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(input))
	if not source is Dictionary or not source.has_all(["origin", "road_points", "scale_factor", "route"]):
		push_error("Missing normalized geographic map source"); quit(1); return
	var scene: PackedScene = load(MAP_DIR + "subida_al_time.tscn")
	var map: MapRoot = scene.instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	var errors: Array[String] = []
	for error: String in map.validation_errors(): errors.append(error)
	if not map.manifest.is_geographic or not is_equal_approx(map.manifest.scale_factor, 1.0): errors.append("Source/game scale is not 1:1")
	if not is_equal_approx(map.manifest.origin_elevation_m, float(source.origin.elevation_m)): errors.append("Manifest elevation origin mismatch")
	if not is_equal_approx(map.manifest.origin_latitude_deg, float(source.origin.lat)) or not is_equal_approx(map.manifest.origin_longitude_deg, float(source.origin.lon)): errors.append("Manifest geographic origin mismatch")
	var route: Path3D = map.get_node_or_null("TrafficRoutes/lp1_principal") as Path3D
	if route == null or route.curve == null or route.curve.point_count < 2: push_error("Missing LP-1 path"); quit(1); return
	var source_points := PackedVector2Array()
	var game_points := PackedVector2Array()
	for row: Array in source.road_points:
		source_points.append(Vector2(float(row[0]), -float(row[1])))
	for i: int in range(route.curve.point_count):
		var p: Vector3 = route.curve.get_point_position(i)
		game_points.append(Vector2(p.x, p.z))
	var forward: float = _maximum_distance(source_points, game_points)
	var reverse: float = _maximum_distance(game_points, source_points)
	var source_length: float = _length(source_points)
	var game_length: float = _length(game_points)
	var distance_error: float = absf(game_length - source_length) / maxf(1.0, source_length)
	if maxf(forward,reverse) > MAX_XY_ERROR_M: errors.append("Route XY differs from measured alignment by >2m")
	if distance_error > MAX_LENGTH_ERROR_FRACTION: errors.append("Route length diverges from source by >1.5%")
	if game_points[0].distance_to(source_points[0]) > MAX_XY_ERROR_M or game_points[-1].distance_to(source_points[-1]) > MAX_XY_ERROR_M: errors.append("Route start/end not at measured endpoints")
	print("GEODATA source points=%d game points=%d source length=%.2fm game length=%.2fm source→game=%.3fm game→source=%.3fm deviation=%.3f%%" % [source_points.size(), game_points.size(), source_length, game_length, forward, reverse, distance_error * 100.0])
	for error: String in errors: push_error(error)
	print("Geographic route validation: %s (%d issues)" % ["PASS" if errors.is_empty() else "FAIL", errors.size()])
	map.queue_free()
	await process_frame
	quit(0 if errors.is_empty() else 1)

func _length(points: PackedVector2Array) -> float:
	var result: float = 0.0
	for index: int in range(points.size() - 1): result += points[index].distance_to(points[index + 1])
	return result

func _maximum_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var maximum: float = 0.0
	for p: Vector2 in a:
		var nearest: float = INF
		for index: int in range(b.size() - 1):
			var first: Vector2 = b[index]
			var second: Vector2 = b[index + 1]
			var ab: Vector2 = second - first
			var t: float = clampf((p-first).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
			nearest = minf(nearest, p.distance_squared_to(first+ab*t))
		maximum = maxf(maximum, sqrt(nearest))
	return maximum
