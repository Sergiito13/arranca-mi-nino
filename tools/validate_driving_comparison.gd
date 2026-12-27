extends SceneTree
## Deterministic comparative driver. The only steering commands are VehicleDrive controls.
## Map route is the real LP-1; the obstacle lanes are explicitly synthetic.
const MAP = "res://game/world/subida_al_time/subida_al_time.tscn"
const HZ: int = 60
const CASES: Array[Array] = [["dyna-empty", &"dyna", 0], ["dyna-loaded", &"dyna", 6], ["corsa", &"corsa_cicar", 0]]
var _map: MapRoot
var _curve: Curve3D
var _widths: PackedFloat32Array
var _station := PackedFloat32Array()
var _drive: VehicleDrive
var _body: CharacterBody3D
var _sprung: Node3D
var _capture_dir: String = ""
var _out: String = ""
var _capture_only := false
var _quick := false
var _fixtures_only := false
var _camera: Camera3D
var _checks: int = 0
var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL ", label)

func _run() -> void:
	Engine.max_fps = 0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_out = arg.trim_prefix("--output=")
		if arg.begins_with("--capture-dir="):
			_capture_dir = arg.trim_prefix("--capture-dir=")
		if arg == "--capture-only":
			_capture_only = true
		if arg == "--quick":
			_quick = true
		if arg == "--fixtures-only":
			_fixtures_only = true
	if Engine.physics_ticks_per_second != HZ:
		push_error("Expected physics at 60 ticks/s")
		quit(2)
		return
	if _capture_only and (_capture_dir.is_empty() or DisplayServer.get_name() == "headless"):
		push_error("Capture-only requires a graphics renderer and --capture-dir")
		quit(2)
		return
	if _fixtures_only:
		await _only_fixtures()
		return
	_map = (load(MAP) as PackedScene).instantiate()
	root.add_child(_map)
	var path: Path3D = _map.get_node("TrafficRoutes/lp1_principal")
	_curve = path.curve
	_widths = path.get_meta(&"road_widths_m", PackedFloat32Array())
	if _widths.size() != _curve.point_count:
		push_error("Missing native LP-1 road widths")
		quit(2)
		return
	_station.resize(_curve.point_count)
	for i: int in range(1, _curve.point_count):
		_station[i] = _station[i - 1] + _curve.get_point_position(i).distance_to(_curve.get_point_position(i - 1))
	if _capture_only:
		var lighting: Node = (load("res://game/driving_session.tscn") as PackedScene).instantiate()
		for node_name: String in ["WorldEnvironment", "Sun"]:
			var node: Node = lighting.get_node(node_name)
			lighting.remove_child(node)
			node.owner = null
			root.add_child(node)
		lighting.free()
		_camera = Camera3D.new()
		root.add_child(_camera)
		_camera.current = true
		_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var results: Array[Dictionary] = []
	for spec: Array in CASES:
		await _spawn(spec[1], spec[2])
		var row: Dictionary = await _route(spec[0], spec[2])
		results.append(row)
		print("DRIVE_ROUTE ", JSON.stringify(row))
		_drive.queue_free()
		await process_frame
	if not _capture_only:
		_map.queue_free()
		await process_frame
		_setup_lanes()
		for i: int in range(CASES.size()):
			var spec: Array = CASES[i]
			await _spawn(spec[1], spec[2])
			results[i]["fixture"] = await _fixture(spec[2])
			print("DRIVE_FIXTURE ", spec[0], " ", JSON.stringify(results[i]["fixture"]))
			_drive.queue_free()
			await process_frame
		var loaded: Dictionary = results[1]["fixture"]
		var empty: Dictionary = results[0]["fixture"]
		_check(float(loaded["braking"]["distance_m"]) > float(empty["braking"]["distance_m"]), "loaded Dyna brakes longer on identical 12% grade")
		_check(int(loaded["curb_safe"]["remaining_units"]) == 6, "safe curb retains six bunches")
		_check(int(loaded["bump"]["remaining_units"]) == 6, "bump at low speed retains six bunches")
		_check(float(loaded["start"]["distance_m"]) < float(empty["start"]["distance_m"]), "loaded Dyna launches slower on identical grade")
	var report: Dictionary = {"engine": Engine.get_version_info().string, "physics_hz": HZ, "capture_only": _capture_only, "quick": _quick, "checks": _checks, "failures": _failures, "cases": results}
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		if file == null:
			push_error("Could not write result " + _out)
			quit(2)
			return
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	print("DRIVE_VALIDATION ", _checks - _failures, "/", _checks)
	quit(0 if _failures == 0 else 1)

func _only_fixtures() -> void:
	_setup_lanes()
	for spec: Array in CASES:
		await _spawn(spec[1], spec[2])
		print("DRIVE_FIXTURE ", spec[0], " ", JSON.stringify(await _fixture(spec[2])))
		_drive.queue_free()
		await process_frame
	print("FIXTURES ", _checks - _failures, "/", _checks)
	quit(0 if _failures == 0 else 1)

func _spawn(id: StringName, count: int) -> void:
	_drive = FleetCatalog.scene_for(id).instantiate()
	root.add_child(_drive)
	_body = _drive.body as CharacterBody3D
	_sprung = _body.get_node("Visual/Suspension")
	_drive.set_controls(0, 0, 0)
	_drive.cargo.set_count(count)

func _lane(i: int) -> Vector3:
	var a: Vector3 = _curve.get_point_position(maxi(i - 1, 0))
	var b: Vector3 = _curve.get_point_position(mini(i + 1, _curve.point_count - 1))
	var tangent: Vector3 = Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	return _curve.get_point_position(i) + Vector3(-tangent.z, 0, tangent.x) * (_widths[i] * 0.25)

func _settle(pose: Transform3D, count: int) -> bool:
	_drive.service_vehicle()
	_drive.reset_to(pose)
	_drive.cargo.set_count(count)
	_drive.set_environment(0, Vector3.ZERO)
	_drive.set_road_conditions(VehicleRoadProfile.Surface.AUTO, 0, Vector3.ZERO)
	_drive.set_controls(0, 0, 0)
	for i: int in range(40):
		await physics_frame
		if _body.is_on_floor():
			return true
	return false

func _route(label: String, count: int) -> Dictionary:
	var initial: int = 3
	if _capture_only or _quick:
		while _station[initial] < 900.0:
			initial += 1
	var index: int = initial
	var target: int = _curve.point_count - 4
	var forward: Vector3 = _lane(index + 2) - _lane(index)
	forward.y = 0
	var settled: bool = await _settle(Transform3D(Basis.looking_at(forward.normalized()), _lane(index) + Vector3.UP * 0.35), count)
	_check(settled, label + " grounded at LP-1 start")
	var furthest: int = index
	var stagnant: int = 0
	var walls: int = 0
	var airborne: int = 0
	var last_speed: float = 0.0
	var dips: int = 0
	var max_offset: float = 0.0
	var max_roll: float = 0.0
	var peak_curve_roll: float = 0.0
	var peak_lat: float = 0.0
	var max_grade: float = 0.0
	var max_grade_station: float = _station[initial]
	var max_speed: float = 0.0
	var elapsed_ticks: int = 0
	var status: String = "tick_limit"
	var route_distance: float = _station[target - 1] - _station[initial]
	var next_split: float = 1000.0
	var segment_start_tick: int = 0
	var splits: Array[Dictionary] = []
	var first_anomaly: Dictionary = {}
	if not settled:
		status = "not_grounded"
	else:
		for tick: int in range(100000):
			elapsed_ticks = tick
			var pose: Transform3D = _drive.vehicle_transform()
			var point: Vector3 = pose.origin
			var closest: float = INF
			for i: int in range(maxi(initial, index - 2), mini(target + 1, index + 13)):
				var lane: Vector3 = _lane(i)
				var d: float = Vector2(lane.x - point.x, lane.z - point.z).length_squared()
				if d < closest:
					closest = d
					index = i
			max_offset = maxf(max_offset, sqrt(closest))
			if index > furthest:
				furthest = index
				stagnant = 0
			else:
				stagnant += 1
			var speed: float = _drive.speed_kmh()
			max_speed = maxf(max_speed, speed)
			var roll: float = absf(rad_to_deg(_sprung.rotation.z))
			max_roll = maxf(max_roll, roll)
			peak_lat = maxf(peak_lat, absf(_drive.lateral_accel_mps2))
			if _drive.current_grade > max_grade:
				max_grade = _drive.current_grade
				max_grade_station = _station[index]
			if _body.is_on_wall():
				walls += 1
			if not _body.is_on_floor():
				airborne += 1
			if last_speed >= 8.0 and speed < 3.0:
				dips += 1
			last_speed = speed
			if first_anomaly.is_empty() and (_body.is_on_wall() or not _body.is_on_floor()):
				first_anomaly = {"station_m": _station[index], "tick": tick, "position": str(point), "floor": _body.is_on_floor(), "wall": _body.is_on_wall()}
			var progress_m: float = _station[furthest] - _station[initial]
			while progress_m >= next_split:
				splits.append({"end_m": next_split, "seconds": float(tick - segment_start_tick) / HZ})
				segment_start_tick = tick
				next_split += 1000.0
			if (_capture_only or _quick) and tick >= 900:
				if _capture_only:
					await _capture(label)
				status = "capture_only" if _capture_only else "sampled"
				break
			if furthest >= target - 1:
				status = "completed"
				splits.append({"end_m": route_distance, "seconds": float(tick - segment_start_tick) / HZ})
				break
			if stagnant > 300 or point.y < _curve.get_point_position(index).y - 3.0 or sqrt(closest) > 7.0:
				status = "blocked"
				break
			var lookahead: int = clampi(roundi(2.0 + speed / 13.0), 2, 5)
			var aim: Vector3 = _lane(mini(index + lookahead, target))
			var direction: Vector3 = Vector3(aim.x - point.x, 0, aim.z - point.z).normalized()
			forward = -pose.basis.z
			forward.y = 0
			var angle: float = forward.normalized().signed_angle_to(direction, Vector3.UP)
			var next_dir: Vector3 = _lane(mini(index + lookahead + 3, target)) - aim
			var now_dir: Vector3 = aim - _lane(index)
			var curvature: float = Vector2(now_dir.x, now_dir.z).angle_to(Vector2(next_dir.x, next_dir.z))
			if absf(curvature) > 0.25:
				peak_curve_roll = maxf(peak_curve_roll, roll)
			# Same speed demand as the proven LP-1 controller, normalized for vehicle top speed.
			var fraction: float = lerpf(0.50, 0.13, clampf(maxf(absf(angle) * 1.25, absf(curvature) * 1.1), 0.0, 1.0))
			var throttle: float = fraction * 61.0 / _drive.config.max_forward_kmh
			_drive.set_controls(throttle, 0.0, clampf(-angle * 2.35, -1.0, 1.0))
			await physics_frame
	if not _capture_only:
		_check((status == "sampled" and _quick and _station[furthest] - _station[initial] > 50.0) or (status == "completed" and not _quick), label + " completes LP-1 trial")
		_check(walls == 0 and airborne == 0 and dips == 0, label + " no wall, airborne or speed dip")
		_check(_drive.cargo.count() == count and is_equal_approx(_drive.condition_percent(), 100.0), label + " load retained and no damage")
	return {"case": label, "status": status, "distance_m": _station[furthest] - _station[initial], "route_target_m": route_distance, "ticks": elapsed_ticks, "seconds": float(elapsed_ticks) / HZ, "peak_speed_kmh": max_speed, "peak_solver_grade_percent": max_grade * 100.0, "peak_solver_grade_station_m": max_grade_station, "max_roll_deg": max_roll, "tight_curve_roll_deg": peak_curve_roll, "peak_lateral_mps2": peak_lat, "wall_ticks": walls, "airborne_ticks": airborne, "speed_dips": dips, "max_lane_offset_m": max_offset, "remaining_units": _drive.cargo.count(), "condition_percent": _drive.condition_percent(), "segments": splits, "first_anomaly": first_anomaly}

func _capture(label: String) -> void:
	var pose: Transform3D = _body.global_transform
	_drive.set_physics_process(false)
	_body.get_node("Visual").set_physics_process(false)
	_camera.global_position = pose * Vector3(-4.5, 3.2, 6.0)
	_camera.look_at(pose * Vector3(0, 0.9, 0), Vector3.UP)
	_camera.reset_physics_interpolation()
	for frame: int in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_capture_dir.path_join(label + ".png")) == OK, "capture " + label)

func _floor(label: String, at: Vector3, size: Vector3, angle: float = 0.0, curb: bool = false) -> void:
	var block := StaticBody3D.new()
	block.name = label
	block.rotation.x = angle
	block.position = at - block.basis.y * size.y * 0.5
	block.collision_layer = WorldLayers.ROAD
	if curb:
		block.set_meta(&"vehicle_step", true)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	block.add_child(collider)
	root.add_child(block)

func _setup_lanes() -> void:
	_floor("Launch12Percent", Vector3(100, 0, 0), Vector3(30, 1, 400), atan(0.12))
	_floor("Descent12Percent", Vector3(200, 0, 0), Vector3(30, 1, 400), -atan(0.12))
	_floor("ObstaclesFlat", Vector3.ZERO, Vector3(80, 1, 100))
	_floor("LowCurb", Vector3(0, 0.12, -6), Vector3(5, 0.12, 8), 0, true)
	_floor("OneWheelBump", Vector3(25.72, 0.07, -3), Vector3(0.65, 0.07, 3))
	_floor("FastCurb", Vector3(-15, 0.12, -6), Vector3(5, 0.12, 8), 0, true)

func _fixture(count: int) -> Dictionary:
	var ok: bool = await _settle(Transform3D(Basis.IDENTITY, Vector3(100, 0.65, 0)), count)
	_check(ok, "12% launch lane grounded")
	var origin: Vector3 = _body.position
	_drive.set_controls(1, 0, 0)
	var rollback: float = 0
	for i: int in range(120):
		await physics_frame
		rollback = maxf(rollback, _body.position.z - origin.z)
	var start: Dictionary = {"grade_percent": 12, "seconds": 2, "speed_kmh": _drive.speed_kmh(), "distance_m": origin.z - _body.position.z, "rollback_m": rollback}
	ok = await _settle(Transform3D(Basis.IDENTITY, Vector3(200, 0.65, 0)), count)
	_check(ok, "12% descent lane grounded")
	var reached := false
	_drive.set_controls(40.0 / _drive.config.max_forward_kmh, 0, 0)
	for i: int in range(1000):
		await physics_frame
		if _drive.speed_kmh() >= 39.9:
			reached = true
			break
	_check(reached, "40 km/h braking entry")
	var entry: float = _drive.speed_kmh()
	origin = _body.position
	_drive.set_controls(0, 1, 0)
	var brake_ticks: int = 0
	for i: int in range(600):
		await physics_frame
		brake_ticks = i + 1
		if _drive.signed_speed_mps() <= 0.01:
			break
	_check(_drive.signed_speed_mps() <= 0.01 and _body.is_on_floor(), "downhill service brake stops")
	var brake: Dictionary = {"grade_percent": -12, "entry_kmh": entry, "distance_m": origin.z - _body.position.z, "seconds": float(brake_ticks) / HZ, "remaining_units": _drive.cargo.count(), "temperature_c": _drive.road_state.brake_c}
	var curb: Dictionary = await _obstacle(0.0, 3.0, count, 8.0, 600, -7.0)
	var bump: Dictionary = await _obstacle(25.0, 3.0, count, 9.0, 480, -7.0)
	var fast: Dictionary = await _obstacle(-15.0, 25.0, count, 40.0, 600, -7.0)
	return {"start": start, "braking": brake, "curb_safe": curb, "bump": bump, "curb_fast": fast}

func _obstacle(x: float, z: float, count: int, speed: float, limit: int, finish_z: float) -> Dictionary:
	var ok: bool = await _settle(Transform3D(Basis.IDENTITY, Vector3(x, 0.65, z)), count)
	_check(ok, "obstacle lane grounded")
	_drive.set_controls(speed / _drive.config.max_forward_kmh, 0, 0)
	var max_wheel_difference: float = 0.0
	var max_speed: float = 0.0
	var walls: int = 0
	var passed: bool = false
	for i: int in range(limit):
		await physics_frame
		max_speed = maxf(max_speed, _drive.speed_kmh())
		var left: Node3D = _body.get_node("Visual/FrontLeft")
		var right: Node3D = _body.get_node("Visual/FrontRight")
		max_wheel_difference = maxf(max_wheel_difference, absf(left.position.y - right.position.y))
		if _body.is_on_wall():
			walls += 1
		if _body.position.z < finish_z:
			passed = true
			break
		if _drive.condition_percent() < 100:
			break
	return {"demand_kmh": speed, "peak_kmh": max_speed, "passed": passed, "wall_ticks": walls, "curb_steps": _drive.curb_steps, "max_wheel_difference_m": max_wheel_difference, "remaining_units": _drive.cargo.count(), "lost_units": count - _drive.cargo.count(), "condition_percent": _drive.condition_percent(), "puncture_mask": _drive.road_state.puncture_mask}
