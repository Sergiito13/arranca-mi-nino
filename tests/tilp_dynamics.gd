extends SceneTree
## Phase 1 bench and actual driving session. No position or speed commands
## after the single spawn per trial. --fixed-fps 60 --script ... -- --report=PATH
const HZ := 60
const BUS := preload("res://game/vehicles/bus_tilp_1a1.tscn")
const SESSION := "res://game/vehicles/tilp_phase1.tscn"
const Controller := preload("res://game/vehicles/tilp_drive.gd")

var bus: Controller
var body: CharacterBody3D
var report := {}
var failures := PackedStringArray()
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _xyz(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

func _geometry() -> void:
	var shape: CollisionShape3D = body.get_node("Collision")
	var box: MeshInstance3D = body.get_node("Visual/BodyVolume")
	var size := (shape.shape as BoxShape3D).size
	var low := shape.position - size * 0.5
	var high := shape.position + size * 0.5
	var cfg := bus.config as TilpConfig
	var p := cfg.physical
	_check(size.is_equal_approx(Vector3(2.55, 3.09, 12.18)) and size.is_equal_approx((box.mesh as BoxMesh).size), "box and collision")
	_check(shape.transform == box.transform and is_equal_approx(low.y, 0.28) and is_equal_approx(high.y, 3.37), "clearance and roof")
	_check(is_equal_approx(-low.z - p.wheelbase_m, 2.76) and is_equal_approx(high.z, 3.34), "overhangs")
	var hubs := {}
	for suffix: String in ["FL", "FR", "RL", "RR"]:
		var tyre: CollisionShape3D = body.get_node("Tyre_" + suffix)
		var hub: Node3D = body.get_node("Visual/wheel_" + suffix)
		var mesh := (hub.get_node("Spin/Tyre") as MeshInstance3D).mesh as CylinderMesh
		var cylinder := tyre.shape as CylinderShape3D
		_check(tyre.position == hub.position and is_equal_approx(hub.position.y, cylinder.radius), suffix + " pivot")
		_check(is_equal_approx(2 * cylinder.radius, 1.0435) and is_equal_approx(cylinder.height, 0.295)
				and is_equal_approx(cylinder.height, mesh.height) and is_equal_approx(cylinder.radius, mesh.top_radius), suffix + " rolling dimensions")
		hubs[suffix] = _xyz(hub.position)
	_check(is_equal_approx(hubs.RL[2] - hubs.FL[2], 6.08) and is_equal_approx(hubs.FR[0] - hubs.FL[0], cfg.front_track_m)
			and is_equal_approx(hubs.RR[0] - hubs.RL[0], cfg.rear_track_m), "wheelbase and tracks")
	_check(p.torque_nm(1200) == 1200 and p.torque_nm(1600) == 1200 and p.forward_ratios.size() == 6 and p.rear_drive_fraction == 1, "diesel RWD")
	var eyes: Camera3D = body.get_node("DriverCamera")
	var exterior: Camera3D = body.get_node("ExteriorCamera")
	_check(eyes.position.x < 0 and eyes.position.y == 2.5 and eyes.position.z < -6.08, "left driver's eye")
	_check(eyes.cull_mask == (0xfffff ^ box.layers) and (exterior.cull_mask & box.layers) != 0, "box only excluded from driver view")
	var weights := []
	var accepted := 0
	for count: int in range(52):
		accepted += int(bus.try_load_count(count))
		var slots := bus.cargo.occupied_slots()
		var cg := VehicleDynamics.centre(p, cfg.empty_mass_kg, cfg.bunch_mass_kg, slots, Vector3.ZERO, cfg.load_positions_m)
		var front := bus.mass_kg() * VehicleDynamics.front_load_fraction(p, cg, 0.0)
		_check(front <= 7100 and bus.mass_kg() - front <= 11500 and bus.mass_kg() <= 18000, "static axle loads %d" % count)
		if count in [0, 51]:
			weights.append({"passengers":count, "mass_kg":bus.mass_kg(), "front_kg":front, "rear_kg":bus.mass_kg()-front,
					"cg_m":_xyz(cg), "yaw_inertia_kg_m2":cfg.yaw_inertia(slots, cg)})
	_check(accepted == 52 and weights[0].mass_kg == 12367 and weights[1].mass_kg == 16192 and not bus.try_load_count(52), "occupancy")
	_check(not bus.attach_trailer(1.0, true), "no tow")
	report.geometry = {"box_xyz_m":_xyz(size), "clearance_m":low.y, "roof_m":high.y, "front_overhang_m":-low.z-p.wheelbase_m,
			"rear_overhang_m":high.z, "hubs_m":hubs, "eyes_m":_xyz(eyes.position), "tyre_diameter_m":cfg.tyre_diameter_m,
			"tyre_width_m":cfg.tyre_width_m, "wheelbase_m":p.wheelbase_m, "weights":weights}

func _track(x: float, grade: float) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = WorldLayers.ROAD
	ground.position.x = x
	ground.rotation.x = atan(grade)
	var faces := PackedVector3Array()
	for z: int in range(-1200, 100, 20):
		var a := Vector3(-50, 0, z)
		var b := Vector3(50, 0, z)
		var c := Vector3(50, 0, z + 20)
		var d := Vector3(-50, 0, z + 20)
		faces.append_array(PackedVector3Array([a,b,c,a,c,d]))
	var pavement := ConcavePolygonShape3D.new()
	pavement.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = pavement
	ground.add_child(collider)
	root.add_child(ground)

func _start(count: int, slope := false) -> void:
	var x := 150.0 if slope else 0.0
	var grade := -0.10 if slope else 0.0
	bus.service_vehicle()
	bus.reset_to(Transform3D(Basis(Vector3.RIGHT, atan(grade)), Vector3(x, 0.05, 0)))
	_check(bus.try_load_count(count), "load")
	bus.set_controls(0, 1, 0)
	for i: int in range(17):
		await physics_frame
	_check(body.is_on_floor() and bus.wheel_contacts == 15 and absf(bus.current_grade - grade) < 0.001, "settled on grade")

func _launch(count: int) -> Dictionary:
	await _start(count)
	var samples := []
	var gear_history := []
	var peak := 0.0
	var peak_pitch := 0.0
	var first_shift := 0
	var first_shift_ticks := 0
	var start := body.global_position
	var row := {"kg":bus.mass_kg(), "passengers":count, "samples":samples, "gear_changes":gear_history}
	bus.set_controls(1, 0, 0)
	for tick: int in range(1, HZ * 65 + 1):
		await physics_frame
		var gear: int = bus.powertrain.gear
		var kmh := bus.signed_speed_mps() * 3.6
		if gear_history.is_empty() or gear != gear_history[-1].gear:
			gear_history.append({"gear":gear, "tick":tick, "kmh":kmh, "rpm":bus.powertrain.rpm})
		if bus.powertrain.shift_remaining_s > 0.0:
			if first_shift == 0:
				first_shift = tick
			if tick == first_shift + first_shift_ticks:
				first_shift_ticks += 1
		peak = maxf(peak, bus.longitudinal_accel_mps2)
		peak_pitch = maxf(peak_pitch, absf(rad_to_deg(bus._pitch)))
		if tick <= 5 * HZ and tick % HZ == 0:
			samples.append({"s":tick / float(HZ), "kmh":kmh, "m":start.distance_to(body.global_position),
				"accel_mps2":bus.longitudinal_accel_mps2, "rpm":bus.powertrain.rpm, "gear":gear})
		if kmh >= 79.95 or tick == HZ * 65:
			row.final_kmh = kmh
			row.seconds = float(tick) / HZ
			break
	row.peak_accel_mps2 = peak
	row.peak_pitch_deg = peak_pitch
	row.first_shift_ticks = first_shift_ticks
	row.engine_c = bus.road_state.engine_c
	_check(peak <= 2.201 and samples[4].kmh > 5.0 and samples[4].kmh < 39.6, "heavy launch")
	_check(gear_history.size() >= 6 and first_shift_ticks >= 24 and first_shift_ticks <= 30, "gradual six-speed")
	_check(row.final_kmh > 79.9 and row.final_kmh < 80.1 and peak_pitch > 0.1, "80 km/h limiter and pitch")
	return row

func _descent(count: int, lift: bool) -> Dictionary:
	await _start(count, true)
	bus.set_controls(1, 0, 0)
	for tick: int in range(1200):
		await physics_frame
		if bus.signed_speed_mps() * 3.6 >= 40.0:
			break
	var start := body.global_position
	var initial := bus.signed_speed_mps() * 3.6
	var temp := bus.road_state.brake_c
	var ticks := 0
	var engine := 0.0
	var retarder := 0.0
	var friction := 0.0
	var air := 0
	bus.set_controls(0, 0 if lift else 1, 0)
	for tick: int in range(300 if lift else 600):
		await physics_frame
		ticks += 1
		air += int(not body.is_on_floor())
		engine = maxf(engine, bus.powertrain.engine_brake_mps2)
		retarder = maxf(retarder, bus.powertrain.retarder_mps2)
		friction = maxf(friction, bus.powertrain.service_brake_mps2)
		if not lift and bus.signed_speed_mps() <= 0.01:
			break
	var speed := bus.signed_speed_mps() * 3.6
	_check(initial >= 39.99 and initial < 40.2 and air == 0, "downhill entry at 40 km/h")
	_check(engine > 0 and retarder > 0, "engine brake and retarder")
	_check((lift and friction == 0 and bus.road_state.brake_c == temp) or
			(not lift and speed < 0.1 and speed > -0.1 and bus.road_state.brake_c > temp), "brake work")
	return {"kg":bus.mass_kg(), "grade":bus.current_grade, "lift_only":lift, "initial_kmh":initial, "final_kmh":speed,
			"ticks":ticks, "s":float(ticks) / HZ, "distance_m":start.distance_to(body.global_position),
			"peak_engine_brake_mps2":engine, "peak_retarder_mps2":retarder, "peak_friction_mps2":friction,
			"brake_start_c":temp, "brake_end_c":bus.road_state.brake_c, "air_ticks":air}

func _turn() -> void:
	await _start(0)
	bus.set_controls(0, 0, 1)
	for i: int in range(120):
		await physics_frame
	var left: Node3D = body.get_node("Visual/wheel_FL")
	var right: Node3D = body.get_node("Visual/wheel_FR")
	var hull: CollisionShape3D = body.get_node("Collision")
	var start := body.global_position
	var last := start
	var yaw := 0.0
	var distance := 0.0
	var peak_roll := 0.0
	var max_tyre := -INF
	var min_tyre := INF
	var max_hull := -INF
	var min_hull := INF
	var ticks := 0
	var lost := 0
	for tick: int in range(2400):
		var direction := -body.global_basis.z
		var error := 2.45 - bus.signed_speed_mps()
		bus.set_controls(clampf(0.10 + error, 0.0, 1.0), 0.0, 1.0)
		await physics_frame
		ticks += 1
		var pos := body.global_position
		yaw -= direction.signed_angle_to(-body.global_basis.z, Vector3.UP)
		distance += pos.distance_to(last)
		last = pos
		peak_roll = maxf(peak_roll, absf(rad_to_deg(bus._roll)))
		lost += int(bus.wheel_contacts != 15 or not body.is_on_floor())
		var outer := left.to_global(Vector3(-0.1475, 0, 0))
		min_tyre = minf(min_tyre, outer.x)
		max_tyre = maxf(max_tyre, outer.x)
		for y: float in [-1.545, 1.545]:
			var corner := hull.to_global(Vector3(-1.275, y, -6.09))
			min_hull = minf(min_hull, corner.x)
			max_hull = maxf(max_hull, corner.x)
		if yaw >= TAU:
			break
	var inner := -rad_to_deg(right.rotation.y)
	var diameter := max_tyre - min_tyre
	report.turn = {"ticks":ticks, "seconds":float(ticks) / HZ, "yaw_deg":rad_to_deg(yaw),
			"inner_deg":inner, "outer_deg":-rad_to_deg(left.rotation.y), "tyre_diameter_turn_m":diameter,
			"wall_to_wall_m":max_hull-min_hull, "rear_radius_m":distance / yaw, "return_error_m":last.distance_to(start),
			"max_roll_deg":peak_roll, "support_loss_ticks":lost, "final_kmh":bus.speed_kmh()}
	_check(yaw >= TAU and last.distance_to(start) < 0.08 and lost == 0, "complete physical turning circle")
	_check(absf(diameter - 21.46) < 0.08 and absf(inner - 42.73) < 0.1 and peak_roll > 0.1, "tyre envelope and lean")

func _obstacle() -> void:
	await _start(0)
	var wall := StaticBody3D.new()
	wall.collision_layer = WorldLayers.PROPS
	wall.position = Vector3(0, 2, -35)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(6, 4, 0.12)
	wall.add_child(shape)
	root.add_child(wall)
	var events := []
	bus.contact_observed.connect(func(speed: float) -> void: events.append(speed))
	bus.set_controls(1, 0, 0)
	var min_gap := INF
	var first := -1
	var hull: CollisionShape3D = body.get_node("Collision")
	for tick: int in range(600):
		await physics_frame
		var extent := (hull.global_basis.inverse() * Vector3.BACK).abs().dot(hull.shape.size) * 0.5
		min_gap = minf(min_gap, hull.global_position.z - extent - (wall.position.z + 0.06))
		if first < 0 and not events.is_empty():
			first = tick
		if first >= 0 and tick - first >= HZ:
			break
	_check(first > 0 and min_gap > -0.001 and min_gap < 0.03 and bus.condition_percent() < 100 and bus.speed_kmh() < 0.2, "thin barrier stops bus")
	report.wall = {"impact_mps":events, "min_gap_m":min_gap, "first_tick":first+1, "condition_pct":bus.condition_percent(), "end_kmh":bus.speed_kmh()}
	wall.free()

func _session() -> void:
	var session := (load(SESSION) as PackedScene).instantiate()
	root.add_child(session)
	bus = session.get("vehicle")
	if bus == null:
		_check(false, "session vehicle available")
		session.queue_free()
		return
	body = bus.body
	var chase: Camera3D = session.get_node("ChaseRig/SpringArm/Camera3D")
	var eyes: Camera3D = body.get_node("DriverCamera")
	var box: MeshInstance3D = body.get_node("Visual/BodyVolume")
	var hud: Label = session.get_node("CanvasLayer/HUD").get_node("%Speed")
	for i: int in range(90):
		await physics_frame
	var origin := body.global_position
	var first := chase.current
	var key := InputEventKey.new()
	key.keycode = KEY_V
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	var driver := eyes.current and (eyes.cull_mask & box.layers) == 0
	var view := PhysicsRayQueryParameters3D.create(eyes.global_position, eyes.global_position - eyes.global_basis.z * 50,
			WorldLayers.STATIC_MASK)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(view)
	var visible := false
	for metres: float in [5, 10, 15, 20, 25, 30]:
		var aim := eyes.global_position - body.global_basis.z * metres
		view.from = aim + Vector3.UP * 5
		view.to = aim + Vector3.DOWN * 10
		view.collision_mask = WorldLayers.ROAD
		var surface := body.get_world_3d().direct_space_state.intersect_ray(view)
		if surface.is_empty() or not eyes.is_position_in_frustum(surface.position):
			continue
		view.from = eyes.global_position
		view.to = surface.position + Vector3.UP * 0.1
		view.collision_mask = WorldLayers.BUILDINGS | WorldLayers.PROPS | WorldLayers.TERRAIN
		if body.get_world_3d().direct_space_state.intersect_ray(view).is_empty():
			visible = true
			break
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
	var outside := chase.current and (chase.cull_mask & box.layers) != 0
	Input.action_press("accelerate")
	var peak := 0.0
	var max_error := 0.0
	var walls := 0
	for i: int in range(180):
		await physics_frame
		peak = maxf(peak, bus.speed_kmh())
		max_error = maxf(max_error, absf(hud.text.to_float() - absf(bus.signed_speed_mps()) * 3.6))
		walls += int(body.is_on_wall() or bus.sweep_blocked)
	Input.action_release("accelerate")
	var travel := body.global_position.distance_to(origin)
	_check(first and driver and visible and outside, "session V and road sight line")
	_check(travel > 1 and peak > 4 and max_error < 1 and walls == 0, "session inputs and live speed")
	report.session = {"spawn_xyz":_xyz(origin), "travel_3s_m":travel, "peak_kmh":peak, "hud_error_kmh":max_error,
			"camera_exterior_initial":first, "driver_camera":driver, "road_in_frustum_unoccluded":visible, "exterior_restored":outside,
			"central_ray":str(hit.collider.name) if not hit.is_empty() else "", "blocking_ticks":walls}
	session.queue_free()
	root.get_node("GameState").end_session()
	await process_frame

func _run() -> void:
	_check(Engine.physics_ticks_per_second == HZ, "60 Hz")
	_check(FleetCatalog.scene_for(&"bus_tilp_1a1") == BUS, "independent fleet entry")
	_track(0, 0)
	_track(150, -0.10)
	bus = BUS.instantiate()
	root.add_child(bus)
	body = bus.body
	_geometry()
	await _start(51)
	_check(bus.set_doors(true), "open")
	bus.set_controls(1, 0, 0)
	for i: int in range(90):
		await physics_frame
	_check(bus.speed_kmh() < 0.1 and bus._kneel > 0.069 and bus.set_doors(false), "interlock and kneeling")
	report.launch_empty = await _launch(0)
	report.launch_full = await _launch(51)
	_check(report.launch_empty.samples[4].kmh > report.launch_full.samples[4].kmh, "mass affects acceleration")
	report.brake_empty = await _descent(0, false)
	report.brake_full = await _descent(51, false)
	report.lift_empty = await _descent(0, true)
	report.lift_full = await _descent(51, true)
	_check(report.brake_full.distance_m > report.brake_empty.distance_m, "loaded braking distance")
	await _turn()
	await _obstacle()
	bus.free()
	for n: Node in root.get_children():
		if n is StaticBody3D:
			n.free()
	await physics_frame
	await _session()
	report.checks = checks
	report.failures = failures
	report.passed = failures.is_empty()
	report.hz = HZ
	var result := JSON.stringify(report, "\t")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if not file:
				push_error("Cannot write dynamics report")
				quit(1)
				return
			file.store_string(result)
	print("TILP bench ", checks - failures.size(), "/", checks, " ", failures)
	quit(0 if failures.is_empty() else 1)
