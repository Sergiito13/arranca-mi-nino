extends SceneTree
## --headless --fixed-fps 60 --script res://tests/tilp_lp1.gd -- --report=PATH
## --from-m=... or --until-m=... selects an isolated diagnostic, never a pass.
## Only the initial spawn sets a transform. The controller reads the real pose,
## and the game integrates every movement, collision, gear change and slope.
const MAP := "res://game/world/subida_al_time/subida_al_time.tscn"
const BUS := "res://game/vehicles/bus_tilp_1a1.tscn"
const HZ := 60
const WHEELBASE := 6.08
const HALF_WIDTH := 1.275

# Measure on the original horizontal polyline, never the offset lane or 3D bake.
class Route:
	var points := PackedVector3Array()
	var widths: PackedFloat32Array
	var stations := PackedFloat64Array()
	var length := 0.0

	func _init(path: Path3D) -> void:
		widths = path.get_meta(&"road_widths_m", PackedFloat32Array())
		for i: int in range(path.curve.point_count):
			var p := path.to_global(path.curve.get_point_position(i))
			if i > 0:
				length += (p - points[i - 1]).slide(Vector3.UP).length()
			points.append(p)
			stations.append(length)

	func segment(s: float) -> int:
		return clampi(stations.bsearch(s) - 1, 0, points.size() - 2)

	func fraction(i: int, s: float) -> float:
		return clampf((s - stations[i]) / (stations[i + 1] - stations[i]), 0.0, 1.0)

	func sample(s: float) -> Vector3:
		var i := segment(s)
		return points[i].lerp(points[i + 1], fraction(i, s))

	func width(s: float) -> float:
		var i := segment(s)
		return lerpf(widths[i], widths[i + 1], fraction(i, s))

	func right(s: float) -> Vector3:
		return (sample(s + 3.0) - sample(s - 3.0)).cross(Vector3.UP).normalized()

	func curvature(s: float) -> float:
		var a := (sample(s) - sample(s - 4.0)).slide(Vector3.UP)
		var b := (sample(s + 4.0) - sample(s)).slide(Vector3.UP)
		if a.length_squared() < 0.01 or b.length_squared() < 0.01:
			return 0.0
		return -2.0 * a.normalized().cross(b.normalized()).y / maxf((a + b).length(), 0.1)

	func project(p: Vector3, s_guess: float, window := 15.0) -> float:
		var best := INF
		var nearest := s_guess
		for i: int in range(segment(s_guess - window), segment(s_guess + window) + 1):
			var delta := (points[i + 1] - points[i]).slide(Vector3.UP)
			var offset := (p - points[i]).slide(Vector3.UP)
			var f := clampf(offset.dot(delta) / delta.length_squared(), 0.0, 1.0)
			var d2 := (offset - f * delta).length_squared()
			if d2 < best:
				best = d2
				nearest = lerpf(stations[i], stations[i + 1], f)
		return nearest

var route: Route
var bus: VehicleDrive
var body: CharacterBody3D
var space: PhysicsDirectSpaceState3D
var hull: CollisionShape3D
var wheels: Array[Node3D] = []
var road_ray := PhysicsRayQueryParameters3D.new()
var envelope := PhysicsShapeQueryParameters3D.new()
var lane := PackedFloat32Array()
var speeds := PackedFloat32Array()
var bends: Array[Dictionary] = []
var anomalies := {}
var ticks := 0
var station := 0.0
var impact_count := 0
var peak_impact := 0.0
var impact_this_tick := false
var events: Array[Dictionary] = []
var support_histogram := {}
var worst_gap_at := {}
var no_floor_samples: Array[Dictionary] = []
var level_peak_m := 0.0
var level_peak_at := {}
var level_ticks := 0
var wheel_misses := [0, 0, 0, 0]
var seam_hits := 0
var worst_gap := 0.0
var counts := {
	"wall": 0, "air": 0, "impact": 0, "blocked_sweep": 0, "obstacle_overlap": 0,
	"missing_support": 0, "no_wheel_support": 0, "partial_support": 0,
	"wheel_off_road": 0, "rear_axle_off_road": 0,
	"body_outside_nominal_width": 0, "body_in_opposite_lane": 0,
}
var peaks := {"offtracking_m": 0.0, "nose_swing_m": 0.0, "tail_swing_m": 0.0}
var peak_at := {}
var front_trace := PackedVector2Array()
var rear_trace := PackedVector2Array()
var nose_trace := PackedVector2Array()
var min_margin := INF
var max_incursion := 0.0

func _initialize() -> void:
	call_deferred("_run")

# The right lane is preferred. A long vehicle needs part of the opposing lane
# on bends. Reserve ~ (nose^2 - wheelbase^2) / 2R on the outside of the bend.
func _plan() -> void:
	var raw := PackedFloat32Array()
	var curves := PackedFloat32Array()
	var vertical_curvatures := PackedFloat32Array()
	for s: float in route.stations:
		var k := route.curvature(s)
		curves.append(k)
		var dy := route.sample(s + 4.0).y + route.sample(s - 4.0).y - 2.0 * route.sample(s).y
		var vertical_k := absf(dy) / 16.0 if s >= 4.0 and s <= route.length - 4.0 else 0.0
		vertical_curvatures.append(vertical_k)
		if absf(k) < 0.05:
			continue
		if bends.is_empty() or s > bends[-1].end_m + 24.0 or signf(k) != bends[-1].sign:
			bends.append({"start_m": s, "end_m": s, "sign": signf(k), "radius_m": INF,
				"ticks": 0, "max_kmh": 0.0, "min_margin_m": null, "offtracking_m": 0.0})
		var bend := bends[-1]
		bend.end_m = s
		if 1.0 / absf(k) < bend.radius_m:
			bend.radius_m = 1.0 / absf(k)
			bend.apex_m = s
			bend.width_m = route.width(s)
			bend.position = _xyz(route.sample(s))
	for bend: Dictionary in bends:
		bend.start_m -= 14.0
		bend.end_m += 14.0
		var turn := 0.0
		for i: int in range(route.segment(bend.start_m), route.segment(bend.end_m) + 1):
			turn += curves[i] * (route.stations[i + 1] - route.stations[i])
		bend.turn_deg = rad_to_deg(turn)
		bend.hairpin = absf(bend.turn_deg) >= 120.0
	for i: int in range(curves.size()):
		var k := 0.0
		var speed := 7.0
		for j: int in range(maxi(0, i - 5), mini(curves.size(), i + 19)):
			if j <= i + 5:
				k = maxf(k, absf(curves[j]))
			# Allow 0.85 m/s² lateral demand and 1.2 m/s² approach braking.
			var ahead := maxf(0.0, route.stations[j] - route.stations[i] - 12.0)
			# Slow before sharp vertical curves too, limiting pitch rate to
			# roughly 2.5 degrees/s so the rear axle stays on the road.
			var lateral_cap := sqrt(0.85 / maxf(0.001, absf(curves[j])))
			var pitch_cap := deg_to_rad(2.5) / maxf(0.001, vertical_curvatures[j])
			var cap := minf(lateral_cap, pitch_cap)
			speed = minf(speed, sqrt(cap * cap + 2.4 * ahead))
		speeds.append(speed)
		var w := route.widths[i]
		raw.append(clampf(w * 0.5 - HALF_WIDTH - 0.16 - 22.0 * k, 0.0, w * 0.25))
	for i: int in range(raw.size()):
		var value := 0.0
		var total := 0.0
		for j: int in range(maxi(0, i - 10), mini(raw.size(), i + 11)):
			var weight := exp(-float((i - j) * (i - j)) / 18.0)
			value += raw[j] * weight
			total += weight
		lane.append(value / total)

func _aim(s: float) -> Vector3:
	var i := route.segment(s)
	return route.sample(s) + route.right(s) * lerpf(lane[i], lane[i + 1], route.fraction(i, s))

func _control(front: Vector3, front_s: float) -> void:
	# Front axle tangent plus cross-track correction. No target yaw/position
	# is written to the vehicle. Steering authority changes with actual speed.
	var tangent := (_aim(front_s + 3.1) - _aim(front_s - 2.9)).slide(Vector3.UP).normalized()
	var error := (_aim(front_s) - front).dot(tangent.cross(Vector3.UP))
	var forward := -body.global_basis.z.slide(Vector3.UP).normalized()
	var wheel := -forward.signed_angle_to(tangent, Vector3.UP) + atan(0.28 * error)
	var lock: float = bus.call("steering_lock_rad")
	var i := route.segment(station)
	var goal := lerpf(speeds[i], speeds[i + 1], route.fraction(i, station))
	var diff := goal - bus.signed_speed_mps()
	var throttle := clampf(0.10 + 0.9 * diff + 5.0 * bus.current_grade, 0.035, 1.0)
	var brake := clampf((-diff - 0.35) * 0.65, 0.0, 0.85)
	bus.set_controls(throttle if brake == 0.0 else 0.0, brake, clampf(wheel / lock, -1.0, 1.0))

func _xyz(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

func _location() -> Dictionary:
	var k := absf(route.curvature(station))
	return {"tick": ticks, "s_m": station, "position": _xyz(body.global_position),
		"width_m": route.width(station), "radius_m": 1.0 / k if k > 0.00001 else null,
		"grade": bus.current_grade, "speed_kmh": bus.speed_kmh(), "steer": bus.steering_input()}

func _count(key: String, detail := "") -> void:
	counts[key] += 1
	if not anomalies.has(key):
		anomalies[key] = _location()
		anomalies[key]["detail"] = detail

func _on_impact(mps: float) -> void:
	impact_this_tick = true
	impact_count += 1
	peak_impact = maxf(peak_impact, mps)

func _on_contact(id: int, point: Vector3, normal: Vector3, speed: float, tangent: float) -> void:
	var collider := instance_from_id(id) as CollisionObject3D
	var e := _location()
	e.tick = ticks + 1
	e.local_point = _xyz(point)
	e.local_normal = _xyz(normal)
	e.impact_mps = speed
	e.tangent_mps = tangent
	if collider != null:
		e.collider = str(collider.get_path())
		e.layer = collider.collision_layer
	if events.size() < 30:
		events.append(e)
		print("LP1 IMPACT ", e)

func _road_height(p: Vector3) -> float:
	road_ray.from = p + Vector3.UP * 0.2
	road_ray.to = p - Vector3.UP * 1.0
	var hit := space.intersect_ray(road_ray)
	return hit.position.y if not hit.is_empty() else INF

func _probe() -> void:
	var level := float(bus.get("level_m"))
	if level > 0.001:
		level_ticks += 1
	if level > level_peak_m:
		level_peak_m = level
		level_peak_at = _location()
	var no_floor := not body.is_on_floor()
	var gaps := PackedFloat32Array()
	if body.is_on_wall():
		var names := PackedStringArray()
		for i: int in range(body.get_slide_collision_count()):
			var c := body.get_slide_collision(i)
			if c.get_collider() is Node:
				names.append(str(c.get_collider().name))
		_count("wall", str(names))
	if impact_this_tick:
		_count("impact")
		impact_this_tick = false
	if bus.get("sweep_blocked"):
		_count("blocked_sweep")
	var mask := int(bus.get("wheel_contacts"))
	var key := str(mask)
	support_histogram[key] = support_histogram.get(key, 0) + 1
	if mask != 15:
		_count("missing_support", key)
		_count("partial_support" if mask != 0 else "no_wheel_support", key)
	envelope.transform = hull.global_transform
	var hits := space.intersect_shape(envelope, 1)
	if not hits.is_empty():
		_count("obstacle_overlap", str(hits[0].collider.name))
	var missing := PackedStringArray()
	for i: int in range(4):
		var p := wheels[i].global_position
		var h := _road_height(p)
		if not is_finite(h):
			# Same edge precision check as time_route_coverage. All four
			# neighbours must hit the road at tyre height.
			var confirmed := true
			for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				h = _road_height(p + axis * 0.02)
				if absf(p.y - 0.52175 - h) > 0.18:
					confirmed = false
					break
			if not confirmed:
				wheel_misses[i] += 1
				missing.append(str(wheels[i].name))
				if no_floor:
					gaps.append(NAN)
				continue
			seam_hits += 1
		if no_floor:
			gaps.append(p.y - 0.52175 - h)
		var gap := absf(p.y - 0.52175 - h)
		if gap > worst_gap:
			worst_gap = gap
			worst_gap_at = _location()
			worst_gap_at.wheel = str(wheels[i].name)
	if not missing.is_empty():
		_count("wheel_off_road", str(missing))
	if no_floor:
		_count("air", key)
		if no_floor_samples.size() < 30:
			var sample := _location()
			sample.mask = mask
			sample.vertical_velocity_mps = body.get_real_velocity().y
			sample.gaps_m_FL_FR_RL_RR = gaps
			no_floor_samples.append(sample)

# Actual lateral traces in road coordinates. Compare each axle and overhang
# centre at the SAME chainage, not the instantaneous steering radius.
func _record(trace: PackedVector2Array, s: float, p: Vector3) -> float:
	var offset := (p - route.sample(s)).dot(route.right(s))
	if (trace.is_empty() or s > trace[-1].x + 0.001) and s > 0.0 and s < route.length:
		trace.append(Vector2(s, offset))
	return offset

func _difference(trace: PackedVector2Array, s: float, offset: float, key: String) -> float:
	if trace.size() < 2 or s < trace[0].x or s > trace[-1].x:
		return 0.0
	var left := 0
	var right := trace.size() - 1
	while right > left + 1:
		var middle := (left + right) >> 1
		if trace[middle].x < s:
			left = middle
		else:
			right = middle
	var t := inverse_lerp(trace[left].x, trace[right].x, s)
	var distance := absf(offset - lerpf(trace[left].y, trace[right].y, t))
	if distance > peaks[key]:
		peaks[key] = distance
		peak_at[key] = s
	return distance

func _measure(front: Vector3, front_s: float) -> void:
	# Include sprung pitch, roll and crossfall in the measured hull footprint.
	var pose := hull.global_transform
	var nose := pose * Vector3(0, -1.545, -6.09)
	var tail := pose * Vector3(0, -1.545, 6.09)
	var nose_s := route.project(nose, station + 8.84, 5.0)
	var tail_s := route.project(tail, station - 3.34, 3.0)
	_record(nose_trace, nose_s, nose)
	var front_offset := _record(front_trace, front_s, front)
	var rear_offset := _record(rear_trace, station, body.global_position)
	var tail_offset := (tail - route.sample(tail_s)).dot(route.right(tail_s))
	var cut := _difference(front_trace, station, rear_offset, "offtracking_m")
	_difference(nose_trace, front_s, front_offset, "nose_swing_m")
	_difference(rear_trace, tail_s, tail_offset, "tail_swing_m")
	if absf(rear_offset) > 0.5 * route.width(station):
		_count("rear_axle_off_road")
	var margin := INF
	var incursion := 0.0
	for z: float in [-8.84, -WHEELBASE, -3.04, 0.0, 3.34]:
		for x: float in [-HALF_WIDTH, HALF_WIDTH]:
			var p := pose * Vector3(x, -1.545, z + 2.75)
			var s := route.project(p, station - z, 4.0)
			var offset := (p - route.sample(s)).dot(route.right(s))
			incursion = maxf(incursion, -offset)
			margin = minf(margin, 0.5 * route.width(s) - absf(offset))
	if margin < 0.0:
		_count("body_outside_nominal_width")
	if incursion > 0.0:
		_count("body_in_opposite_lane")
	max_incursion = maxf(max_incursion, incursion)
	min_margin = minf(min_margin, margin)
	for bend: Dictionary in bends:
		if station >= bend.start_m and station <= bend.end_m:
			bend.ticks += 1
			bend.max_kmh = maxf(bend.max_kmh, bus.speed_kmh())
			bend.offtracking_m = maxf(bend.offtracking_m, cut)
			bend.min_margin_m = margin if bend.min_margin_m == null else minf(bend.min_margin_m, margin)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = 0
	var until_m := INF
	var from_m := 0.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--from-m="):
			from_m = arg.trim_prefix("--from-m=").to_float()
		if arg.begins_with("--until-m="):
			until_m = arg.trim_prefix("--until-m=").to_float()
	var map := (load(MAP) as PackedScene).instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	await physics_frame
	route = Route.new(map.get_node("TrafficRoutes/lp1_principal"))
	if route.widths.size() != route.points.size() or absf(route.length - 6110.56) > 0.05 or Engine.physics_ticks_per_second != HZ:
		push_error("Expected LP1 horizontal polyline, measured widths and 60 Hz")
		quit(1)
		return
	_plan()
	space = map.get_world_3d().direct_space_state
	bus = (load(BUS) as PackedScene).instantiate() as VehicleDrive
	root.add_child(bus)
	body = bus.body as CharacterBody3D
	hull = body.get_node("Collision")
	envelope.shape = hull.shape
	envelope.collision_mask = WorldLayers.PROPS | WorldLayers.BUILDINGS
	road_ray.collision_mask = WorldLayers.ROAD
	for suffix: String in ["FL", "FR", "RL", "RR"]:
		wheels.append(body.get_node("Visual/wheel_" + suffix))
	var direction := _aim(from_m + WHEELBASE) - _aim(from_m)
	if from_m == 0.0:
		direction = direction.slide(Vector3.UP)
	direction = direction.normalized()
	bus.reset_to(Transform3D(Basis.looking_at(direction), _aim(from_m) + Vector3.UP * 0.35))
	for i: int in range(HZ):
		await physics_frame
	station = route.project(body.global_position, from_m)
	var start := _location()
	var settled := body.is_on_floor()
	var last := body.global_position
	var distance := 0.0
	var furthest := station
	var stale := 0
	var peak := 0.0
	var peak_step := 0.0
	var status := "tick_limit"
	var front := body.global_transform * Vector3(0, 0, -WHEELBASE)
	var front_s := route.project(front, station + WHEELBASE)
	var initial_front_s := front_s
	var start_ms := Time.get_ticks_msec()
	var milestones := []
	var milestone := (floorf(station / 500.0) + 1.0) * 500.0
	var max_step_at := {}
	var frame_us := 0
	var probe_us := 0
	var measure_us := 0
	bus.contact_observed.connect(_on_impact)
	bus.contact_sound_observed.connect(_on_contact)
	while ticks < 150000:
		_control(front, front_s)
		var before := Time.get_ticks_usec()
		await physics_frame
		frame_us += Time.get_ticks_usec() - before
		ticks += 1
		var p := body.global_position
		var step := (p - last).slide(Vector3.UP).length()
		distance += step
		last = p
		station = route.project(p, station, 2.0)
		front = body.global_transform * Vector3(0, 0, -WHEELBASE)
		front_s = route.project(front, station + WHEELBASE, 3.0)
		if station > furthest + 0.1:
			furthest = station
			stale = 0
		else:
			stale += 1
		peak = maxf(peak, bus.speed_kmh())
		if step > peak_step:
			peak_step = step
			max_step_at = _location()
		before = Time.get_ticks_usec()
		_probe()
		probe_us += Time.get_ticks_usec() - before
		before = Time.get_ticks_usec()
		_measure(front, front_s)
		measure_us += Time.get_ticks_usec() - before
		if station >= until_m:
			status = "diagnostic_only"
			break
		if station >= milestone:
			milestone += 500.0
			milestones.append(_location())
			print("LP1 station ", station, " tick ", ticks, " counts ", counts)
		if step > 0.5 or stale > 600 or p.distance_to(route.sample(station)) > 6.0:
			status = "blocked_or_discontinuous"
			break
		# End at the physical front axle. Driving the rear axle to this point
		# would intentionally run the front tyres past the 20 cm road end cap.
		if front_s >= route.length:
			status = "end_reached" if from_m == 0.0 and not is_finite(until_m) else "diagnostic_only"
			break
	var finish := _location()
	bus.set_controls(0, 1, 0)
	var passed: bool = settled and not is_finite(until_m) and status == "end_reached"
	passed = passed and start.s_m < 0.2 and is_equal_approx(bus.condition_percent(), 100.0)
	for key: String in ["wall", "air", "impact", "blocked_sweep", "obstacle_overlap", "missing_support", "wheel_off_road", "rear_axle_off_road"]:
		if counts[key] != 0:
			passed = false
	var report := {
		"route": "lp1_principal", "status": status, "passed": passed, "settled": settled,
		"hz": HZ, "ticks": ticks, "simulation_s": float(ticks) / HZ, "wall_ms": Time.get_ticks_msec() - start_ms,
		"profiling_us": {"frame": frame_us, "probes": probe_us, "traces": measure_us},
		"from_m": from_m, "until_m": until_m if is_finite(until_m) else null,
		"start": start, "finish": finish, "front_start_m": initial_front_s, "front_end_m": front_s,
		"axis_length_m": route.length, "axis_coverage_pct": 100.0 * (front_s - start.s_m) / route.length,
		"rear_progress_m": station - start.s_m, "rear_distance_xz_m": distance,
		"max_step_at": max_step_at, "max_step_xz_m": peak_step, "mean_kmh": distance * 3.6 * HZ / ticks, "max_kmh": peak,
		"mass_kg": bus.mass_kg(), "condition_pct": bus.condition_percent(), "brake_c": bus.road_state.brake_c,
		"engine_c": bus.road_state.engine_c, "impact_events": impact_count, "peak_impact_mps": peak_impact,
		"pavement_backfaces": int(bus.get("pavement_backfaces")),
		"snap_retries": bus.get("snap_retries"), "snap_recovered": bus.get("snap_recovered"),
		"level_peak_m": level_peak_m, "level_peak_at": level_peak_at, "level_above_mm_ticks": level_ticks,
		"no_floor_samples": no_floor_samples,
		"contacts": events, "support_masks": support_histogram, "worst_gap_at": worst_gap_at,
		"wheel_rays": ticks * 4, "wheel_misses_FL_FR_RL_RR": wheel_misses,
		"confirmed_seams": seam_hits, "max_abs_tyre_to_road_vertical_gap_m": worst_gap,
		"ticks_by_event": counts, "first_events": anomalies, "min_nominal_body_margin_m": min_margin,
		"max_opposing_lane_incursion_m": max_incursion, "trace_peaks": peaks, "peak_chainage_m": peak_at,
		"bends": bends, "milestones": milestones,
	}
	var result := JSON.stringify(report, "\t")
	var saved := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if not file:
				push_error("Cannot save LP1 report")
				passed = false
			else:
				file.store_string(result)
				saved = true
	if not saved:
		print(result)
	print("LP1 ", status, " passed=", passed, " end=", finish, " counts=", counts, " peaks=", peaks)
	quit(0 if passed else 1)
