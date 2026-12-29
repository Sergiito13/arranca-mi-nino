extends SceneTree
## --headless --path . --fixed-fps 60 --script res://tests/tilp_puerto.gd -- --report=...
## Independent driving trials. Only the initial spawns set a transform.

const BUS := preload("res://game/vehicles/bus_tilp_1a1.tscn")
const MAP := "res://game/world/subida_al_time/subida_al_time.tscn"
const Route = preload("res://tests/tilp_lp1.gd").Route
const UP := Vector3.UP
const HZ := 60
var map: MapRoot

class Trial:
	var drive: VehicleDrive
	var body: CharacterBody3D
	var box: CollisionShape3D
	var hubs: Array[Node3D] = []
	var last: Vector3
	var opponent_id := 0
	var volume := PhysicsShapeQueryParameters3D.new()
	var result := {
		"ticks":0, "distance_xz_m":0.0, "peak_kmh":0.0, "wall_ticks":0,
		"air_ticks":0, "no_wheel_contact_ticks":0, "partial_support_ticks":0, "sweep_blocked_ticks":0,
		"static_overlap_ticks":0, "wheel_road_misses":0, "wheel_road_rays":0,
		"wheel_off_road_ticks":0, "first_miss":{}, "contact_events":0,
		"vehicle_contacts":0, "max_impact_mps":0.0,
	}

	func _init(bus: VehicleDrive) -> void:
		drive = bus
		body = bus.body as CharacterBody3D
		box = body.get_node("Collision") as CollisionShape3D
		for wheel: String in ["FL", "FR", "RL", "RR"]:
			hubs.append(body.get_node("Visual/wheel_" + wheel) as Node3D)
		volume.shape = box.shape
		volume.collision_mask = WorldLayers.PROPS | WorldLayers.BUILDINGS
		last = body.global_position
		result.start_xyz = [last.x, last.y, last.z]
		result.mass_kg = bus.mass_kg()
		bus.contact_sound_observed.connect(_impact)

	func _impact(id: int, _p: Vector3, _n: Vector3, speed: float, _slip: float) -> void:
		result.contact_events += 1
		result.max_impact_mps = maxf(result.max_impact_mps, speed)
		if id == opponent_id and opponent_id != 0:
			result.vehicle_contacts += 1

	func control(target_kmh: float, steer: float) -> void:
		var error := target_kmh - drive.speed_kmh()
		drive.set_controls(clampf(0.35 + error * 0.3, 0, 1),
			clampf(-0.15 * (error + 1.5), 0, 1), clampf(steer, -1, 1))

	func sample() -> void:
		var p := body.global_position
		result.ticks += 1
		result.distance_xz_m += (p - last).slide(UP).length()
		last = p
		result.peak_kmh = maxf(result.peak_kmh, drive.speed_kmh())
		var contacts := int(drive.get("wheel_contacts"))
		result.air_ticks += int(not body.is_on_floor())
		result.no_wheel_contact_ticks += int(contacts == 0)
		result.partial_support_ticks += int(contacts != 0 and contacts != 15)
		result.wall_ticks += int(body.is_on_wall())
		result.sweep_blocked_ticks += int(drive.get("sweep_blocked"))
		var space := body.get_world_3d().direct_space_state
		volume.transform = box.global_transform
		result.static_overlap_ticks += int(not space.intersect_shape(volume, 1).is_empty())
		var missed := false
		for hub: Node3D in hubs:
			var q := hub.global_position
			var ray := PhysicsRayQueryParameters3D.create(q + UP * 0.15, q - UP * 0.75, WorldLayers.ROAD)
			result.wheel_road_rays += 1
			if space.intersect_ray(ray).is_empty():
				missed = true
				result.wheel_road_misses += 1
				if result.first_miss.is_empty():
					result.first_miss = {"tick":result.ticks, "wheel":hub.name, "hub_xyz":[q.x, q.y, q.z],
						"rear_axle_xyz":[p.x, p.y, p.z], "kmh":drive.speed_kmh()}
		result.wheel_off_road_ticks += int(missed)

	# Projection of the entire pitched/rolled collision box, including its roof.
	func span(axis: Vector3, origin: Vector3) -> Vector2:
		var centre := axis.dot(box.global_position - origin)
		var half := (box.global_basis.inverse() * axis).abs().dot((box.shape as BoxShape3D).size) * 0.5
		return Vector2(centre - half, centre + half)

	func clean() -> bool:
		return result.wall_ticks + result.air_ticks + result.no_wheel_contact_ticks + result.partial_support_ticks + result.sweep_blocked_ticks == 0 \
			and result.static_overlap_ticks + result.wheel_road_misses + result.contact_events == 0 \
			and is_equal_approx(drive.condition_percent(), 100.0)

	func finish() -> Dictionary:
		result.condition_percent = drive.condition_percent()
		result.end_xyz = [last.x, last.y, last.z]
		result.end_kmh = drive.speed_kmh()
		result.time_s = float(result.ticks) / HZ
		drive.free()
		return result

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if Engine.physics_ticks_per_second != HZ:
		push_error("Expected 60 Hz physics")
		quit(1)
		return
	map = (load(MAP) as PackedScene).instantiate()
	root.add_child(map)
	await physics_frame
	await physics_frame
	var report := {"hz":HZ, "map":MAP, "scene":BUS.resource_path}
	var section := _straight()
	if section.is_empty():
		push_error("LP-1 two-lane straight missing")
		quit(1)
		return
	report.crossing = await _meeting(section, false)
	report.head_on = await _meeting(section, true)
	report.roundabout = await _port(true)
	report.quay_turn = await _port(false)
	# A blocked return is evidence of a map limit, never a successful return.
	var ring: Dictionary = report.roundabout
	report.return_limit_observed = ring.status == "wheel_off_road" and ring.peak_abs_steer > 0.99 \
		and ring.ring.max_outer_radius_m < ring.ring.constant_turn_outer_tyre_radius_m
	var passed: bool = report.crossing.passed and report.head_on.passed and report.quay_turn.passed \
		and (ring.passed or report.return_limit_observed)
	report.required_trials_passed = passed
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if not file:
				push_error("Cannot write TILP report")
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t", true, true))
			file.close()
	print("TILP PUERTO ", JSON.stringify(report))
	quit(0 if passed else 1)

func _spawn(p: Vector3, direction: Vector3) -> VehicleDrive:
	var bus := BUS.instantiate() as VehicleDrive
	root.add_child(bus)
	bus.reset_to(Transform3D(Basis.looking_at(direction.slide(UP).normalized()), p + UP * 0.35))
	return bus

# Search in metres, not point counts. Bound centreline deviation and width at
# every vertex between the endpoints, including the space behind each bus.
func _straight() -> Dictionary:
	var path := map.get_node("TrafficRoutes/lp1_principal") as Path3D
	var road := Route.new(path)
	var widths := road.widths
	var points := road.points
	var station := road.stations
	for i: int in range(points.size()):
		if widths[i] < 6.6:
			continue
		var j := station.bsearch(station[i] + 60.0)
		if j >= points.size():
			break
		var forward := (points[j] - points[i]).slide(UP).normalized()
		var right := forward.cross(UP)
		var width := widths[i]
		var error := 0.0
		for k: int in range(i, j+1):
			width = minf(width, widths[k])
			error = maxf(error, absf(right.dot(points[k] - points[i])))
		if width >= 6.6 and error < 0.001:
			return {"a":points[i], "b":points[j], "forward":forward, "right":right,
				"geometry":{"s_xz_m":[station[i], station[j]], "min_width_m":width,
					"max_axis_deviation_m":error, "indices":[i,j]}}
	return {}

# Separating-axis test on all 15 box axes. A single frontal projection
# would misread opposed suspension pitches on the sloped road.
func _separation(a: Trial, b: Trial) -> float:
	var u := a.box.global_basis
	var v := b.box.global_basis
	var axes: Array[Vector3] = [u.x, u.y, u.z, v.x, v.y, v.z]
	for i: int in range(3):
		for j: int in range(3):
			var cross := u[i].cross(v[j])
			if cross.length_squared() > 0.000001:
				axes.append(cross.normalized())
	var best := -INF
	for axis: Vector3 in axes:
		var sa := a.span(axis, a.box.global_position)
		var sb := b.span(axis, a.box.global_position)
		best = maxf(best, maxf(sb.x - sa.y, sa.x - sb.y))
	return best

func _meeting(section: Dictionary, collision: bool) -> Dictionary:
	var f: Vector3 = section.forward
	var side: Vector3 = section.right
	var w: float = section.geometry.min_width_m
	var axis_error: float = section.geometry.max_axis_deviation_m
	var up := _spawn(section.a.lerp(section.b, 0.1) + side*w*0.25, f)
	var down := _spawn(section.b.lerp(section.a, 0.1) + side*w*(0.25 if collision else -0.25), -f)
	for tick: int in range(HZ):
		await physics_frame
	var a := Trial.new(up)
	var b := Trial.new(down)
	a.opponent_id = b.body.get_instance_id()
	b.opponent_id = a.body.get_instance_id()
	var row := {"section":section.geometry, "side_by_side_ticks":0, "outside_lane_ticks":0,
		"minimum_lane_margin_m":INF, "minimum_front_gap_m":INF, "minimum_lateral_gap_m":INF,
		"minimum_meeting_speed_kmh":INF, "cleared":false, "hit_tick":-1}
	if collision:
		row.sat_tolerance_m = 0.001
		row.overlap_ticks = 0
		row.contact_trace = []
	for tick: int in range(20 * HZ):
		a.control(18.0, 0.0)
		b.control(18.0, 0.0)
		await physics_frame
		a.sample()
		b.sample()
		var left := a.span(side, section.a)
		var right := b.span(side if collision else -side, section.a)
		var margin := minf(minf(left.x, right.x), w * 0.5 - maxf(left.y, right.y)) - axis_error
		var sa := a.span(f, section.a)
		var sb := b.span(f, section.a)
		row.minimum_lane_margin_m = minf(row.minimum_lane_margin_m, margin)
		row.outside_lane_ticks += int(margin < 0.0 or minf(sa.x, sb.x) < 0.0 or maxf(sa.y, sb.y) > 60.0)
		if collision:
			# Test actual front planes on a grade, not a plan-view overlap
			# of the two sloped hulls. Continue applying power after impact.
			var gap := _separation(a, b)
			if gap < row.minimum_front_gap_m:
				row.minimum_front_gap_m = gap
				row.closest_tick = tick + 1
			row.overlap_ticks += int(gap < -row.sat_tolerance_m)
			if gap < 0.4 and row.contact_trace.size() < 12:
				row.contact_trace.append({"tick":tick + 1, "sat_m":gap, "up_kmh":up.speed_kmh(), "down_kmh":down.speed_kmh()})
			if row.hit_tick < 0 and a.result.vehicle_contacts + b.result.vehicle_contacts > 0:
				row.hit_tick = tick + 1
			if row.hit_tick >= 0 and tick + 1 - row.hit_tick >= HZ:
				break
		elif sa.x > sb.y + 1.0:
			row.cleared = true
			break
		elif sa.y >= sb.x and sb.y >= sa.x:
			row.side_by_side_ticks += 1
			row.minimum_lateral_gap_m = minf(row.minimum_lateral_gap_m, left.x + right.x)
			row.minimum_meeting_speed_kmh = minf(row.minimum_meeting_speed_kmh, minf(up.speed_kmh(), down.speed_kmh()))
	if collision:
		row.passed = row.hit_tick > 0 and row.overlap_ticks == 0 and row.minimum_front_gap_m < 0.10 \
			and a.result.peak_kmh > 8.0 and b.result.peak_kmh > 8.0 and row.outside_lane_ticks == 0 \
			and a.result.static_overlap_ticks + b.result.static_overlap_ticks == 0 \
			and a.result.wheel_road_misses + b.result.wheel_road_misses == 0
	else:
		row.passed = row.cleared and row.side_by_side_ticks > 0 and row.outside_lane_ticks == 0 \
			and row.minimum_lateral_gap_m > 0.0 and row.minimum_meeting_speed_kmh > 5.0 and a.clean() and b.clean()
	for key: String in ["minimum_front_gap_m", "minimum_lateral_gap_m", "minimum_meeting_speed_kmh"]:
		if not is_finite(row[key]):
			row.erase(key)
	row.uphill = a.finish()
	row.downhill = b.finish()
	return row

# Sight points through the first exit onto puerto_muelle in local XZ metres
# from the ring centre. The driver looks 6 m ahead and requests curvature
# from the observed rear axle pose. No waypoints are applied to the vehicle.
const QUAY := [
	Vector2(-11.2, -108), Vector2(-2.05, -97), Vector2(2.4, -92), Vector2(6.1, -87),
	Vector2(8, -80), Vector2(9.3, -74), Vector2(10.05, -66), Vector2(9.3, -58),
	Vector2(4, -40), Vector2(0.5, -28), Vector2(-2.4, -19), Vector2(-3.9, -14),
	Vector2(-4.75, -8), Vector2(-6, -4), Vector2(-7.2, 0), Vector2(-10.8, 5),
	Vector2(-12.9, 10), Vector2(-14.2, 17), Vector2(-16.3, 24),
	Vector2(-19.75, 31), Vector2(-26.7, 50)
]

func _aim(p: Vector3, forward: Vector3, returning: bool) -> Vector3:
	if returning and (p.z > -5.0 or (p.x > 4.0 and p.z > -14.0)):
		if p.x > 4.0 and p.z < 1.0:
			return Vector3(7.5, 0.0, -14.0)
		var angle := atan2(p.z, -p.x) + 0.85
		return Vector3(-cos(angle), 0.0, sin(angle)) * 6.1
	var z := p.z + forward.z * 6.0
	for i: int in range(1, QUAY.size()):
		var a: Vector2 = QUAY[i-1]
		var b: Vector2 = QUAY[i]
		if z <= b.y:
			return Vector3(lerpf(a.x, b.x, inverse_lerp(a.y, b.y, z)), 0, z)
	return Vector3(QUAY[-1].x, 0, QUAY[-1].y)

func _port(returning: bool) -> Dictionary:
	var circle := map.get_node("TrafficRoutes/puerto_glorieta") as Path3D
	var width: float = circle.get_meta("road_widths_m")[0]
	var count := circle.curve.point_count - 1
	var centre := Vector3.ZERO
	for i: int in range(count):
		centre += circle.to_global(circle.curve.get_point_position(i)) / float(count)
	var radius := 0.0
	for i: int in range(count):
		radius = maxf(radius, (circle.to_global(circle.curve.get_point_position(i)) - centre).slide(UP).length())
	var entry := map.get_node("TrafficRoutes/lp120_puerto") as Path3D
	var s := entry.curve.get_baked_length() - (36.0 if returning else 110.0)
	var start := entry.to_global(entry.curve.sample_baked(s))
	var heading := (entry.to_global(entry.curve.sample_baked(s + 5.0)) - start).slide(UP).normalized()
	if not returning:
		# Begin in the right lane on the last bridge approach.
		start += heading.cross(UP) * 1.75
	var bus := _spawn(start, heading)
	for tick: int in range(HZ):
		await physics_frame
	var trial := Trial.new(bus)
	var cfg := bus.config as TilpConfig
	var r := cfg.physical.steering_radius_m()
	var limits := {"centre_xyz":[centre.x, centre.y, centre.z], "width_m":width,
		"max_axis_radius_m":radius, "max_outer_radius_m":radius + width*0.5,
		"constant_turn_outer_tyre_radius_m":cfg.outer_diameter_m * 0.5,
		"constant_turn_front_corner_radius_m":Vector2(r + cfg.width_m*0.5, cfg.physical.wheelbase_m + cfg.front_overhang_m).length()}
	var row := {"ring":limits, "target":"puerto_salida" if returning else "puerto_muelle",
		"status":"timeout", "max_heading_deg":0.0, "min_heading_deg":0.0, "peak_abs_steer":0.0}
	var yaw := 0.0
	for tick: int in range(100 * HZ):
		var p := trial.body.global_position - centre
		var direction := (-trial.body.global_basis.z).slide(UP).normalized()
		var aim := (_aim(p, direction, returning) - p).slide(UP)
		var curvature := 2.0 * aim.dot(direction.cross(UP)) / maxf(aim.length_squared(), 0.01)
		var lock := float(bus.call("steering_lock_rad"))
		trial.control(7.0, atan(cfg.physical.wheelbase_m * curvature) / lock)
		await physics_frame
		trial.sample()
		yaw += rad_to_deg(direction.signed_angle_to((-trial.body.global_basis.z).slide(UP).normalized(), UP))
		row.max_heading_deg = maxf(row.max_heading_deg, yaw)
		row.min_heading_deg = minf(row.min_heading_deg, yaw)
		row.peak_abs_steer = maxf(row.peak_abs_steer, absf(bus.steering_input()))
		var local := trial.last - centre
		if not trial.clean():
			row.status = "wheel_off_road" if trial.result.wheel_road_misses > 0 else "contact_or_support_loss"
			break
		if (returning and local.x > 4.0 and local.z < -10.0 and yaw > 140.0) \
				or (not returning and local.x < -20.0 and local.z > 36.0):
			row.status = "completed"
			break
	row.passed = row.status == "completed" and row.max_heading_deg - row.min_heading_deg > 45.0
	row.drive = trial.finish()
	return row
