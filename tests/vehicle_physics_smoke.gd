extends SceneTree
## Deterministic field checks plus real physics, same inputs and initial speeds.
## Optional --capture=<dir> renders the actual truck on the same test course.
const PROFILE = preload("res://game/vehicles/white_truck_physics.tres")
const Dynamics = preload("res://game/vehicles/vehicle_dynamics.gd")
const Truck = preload("res://game/vehicles/white_truck.tscn")
var checks: int = 0
var failures: int = 0
var truck: VehicleDrive
var body: CharacterBody3D
var sprung: Node3D
var floor_body: StaticBody3D
var output: String = ""
var camera: Camera3D
var caption: Label

func _initialize() -> void:
	call_deferred("_run")

func _check(valid: bool, label: String) -> void:
	checks += 1
	if not valid:
		failures += 1
		push_error(label)

func _fields() -> void:
	var p: VehiclePhysicalProfile = PROFILE.duplicate(true)
	var full := PackedByteArray([1, 1, 1, 1, 1, 1])
	var empty := PackedByteArray([0, 0, 0, 0, 0, 0])
	_check(is_equal_approx(p.torque_nm(1200), 300.0) and is_equal_approx(p.torque_nm(2600), 300.0), "documented torque plateau")
	_check(p.torque_nm(990) > p.torque_nm(780) and p.torque_nm(990) < p.torque_nm(1200), "torque interpolation")
	_check(p.torque_nm(3400) > 290 and p.torque_nm(3400) < 300, "rated-power torque endpoint")
	_check(is_equal_approx(p.ratio_for_gear(1), 4.313) and is_equal_approx(p.ratio_for_gear(5), 0.838) and is_equal_approx(p.ratio_for_gear(-1), 4.22), "forward and reverse gearbox")
	_check(is_equal_approx(p.final_drive, 3.727) and p.rear_drive_fraction == 1.0, "real differential and RWD")
	var limit: float = p.speed_limit_mps(5)
	p.maximum_rpm *= 0.5
	_check(is_equal_approx(p.speed_limit_mps(5), limit * 0.5), "RPM limiter changes top speed")
	p.maximum_rpm = PROFILE.maximum_rpm
	var drag: float = Dynamics.engine_drag(p, 2600, 2, 1270)
	p.engine_braking_nm *= 2.0
	_check(is_equal_approx(Dynamics.engine_drag(p, 2600, 2, 1270), drag * 2.0), "engine braking torque")
	var accel: float = Dynamics.drive_accel(p, 2000, 5, 1474, 1.0, 0.56)
	_check(Dynamics.drive_accel(p, 2000, 1, 1474, 1.0, 0.56) > accel, "gear torque affects acceleration")
	p.final_drive *= 0.5
	_check(Dynamics.drive_accel(p, 2000, 5, 1474, 1.0, 0.56) < accel, "differential affects wheel torque")
	p.final_drive = PROFILE.final_drive
	p.rolling_radius_m *= 1.3
	_check(Dynamics.drive_accel(p, 2000, 5, 1474, 1.0, 0.56) < accel, "rolling radius affects wheel torque")
	p.rolling_radius_m = PROFILE.rolling_radius_m
	p.transmission_efficiency *= 0.8
	_check(Dynamics.drive_accel(p, 2000, 5, 1474, 1.0, 0.56) < accel, "transmission efficiency")
	p.transmission_efficiency = PROFILE.transmission_efficiency
	p.arcade_power_assist *= 0.5
	_check(Dynamics.drive_accel(p, 2000, 5, 1474, 1.0, 0.56) < accel, "arcade power assist")
	p.arcade_power_assist = PROFILE.arcade_power_assist
	var rear: float = Dynamics.drive_accel(p, 2000, 1, 1474, 0.6, 0.70)
	p.rear_drive_fraction = 0.0
	_check(Dynamics.drive_accel(p, 2000, 1, 1474, 0.6, 0.70) > rear, "driven axle depends on weight distribution")
	var dry: Vector2 = Dynamics.grip(p, false, 0.0, p.nominal_pressure_bar, 0.0)
	var wet: Vector2 = Dynamics.grip(p, false, 1.0, p.nominal_pressure_bar, 0.0)
	var dirt: Vector2 = Dynamics.grip(p, true, 0.0, p.nominal_pressure_bar, 0.0)
	_check(dry == Vector2.ONE and wet.x < dry.x and wet.y < dry.y and dirt.x < dry.x and dirt.y < dry.y, "asphalt, rain and dirt have separate grip")
	_check(Dynamics.grip(p, true, 1.0, p.nominal_pressure_bar, 0.0).x < dirt.x, "wet dirt")
	_check(Dynamics.grip(p, false, 0.0, 2.0, 0.0).y < dry.y, "pressure affects grip")
	_check(Dynamics.grip(p, false, 0.0, p.nominal_pressure_bar, 0.8).x < dry.x, "wear affects grip")
	var model = preload("res://game/audio/dyna_engine_model.gd").new()
	p.upshift_rpm = 1700.0
	p.downshift_rpm = 900.0
	model.configure(p)
	for i: int in range(120):
		model.advance(4.0, 1.0, 1.0 / 60.0)
	_check(model.gear > 1, "custom gear upshift threshold")
	for i: int in range(120):
		model.advance(0.5, 0.0, 1.0 / 60.0)
	_check(model.gear == 1, "custom gear downshift threshold")
	var cg_empty: Vector3 = Dynamics.centre(p, 1270, 34, empty)
	var cg_full: Vector3 = Dynamics.centre(p, 1270, 34, full)
	_check(cg_full.y > cg_empty.y and cg_full.z > cg_empty.z, "cargo raises and moves CG rearward")
	_check(Dynamics.centre(p, 1270, 68, full).y > cg_full.y, "cargo mass participates in moments")
	var asymmetric := PackedByteArray([0, 1, 0, 1, 0, 1])
	_check(Dynamics.centre(p, 1270, 34, asymmetric).x > 0.0, "individual slot positions affect CG")
	_check(Dynamics.centre(p, 1270, 34, full, Vector3(p.cargo_shift_m, 0, 0)).x > cg_full.x, "cargo shift")
	_check(Dynamics.front_load_fraction(p, cg_full, -5.0) > Dynamics.front_load_fraction(p, cg_full, 5.0), "longitudinal load transfer")
	var wider := p.duplicate() as VehiclePhysicalProfile
	wider.cargo_slot_spacing_m.x *= 2.0
	_check(Dynamics.centre(wider, 1270, 34, asymmetric).x > Dynamics.centre(p, 1270, 34, asymmetric).x, "slot spacing affects moment")
	wider.cargo_centre_m.y += 0.5
	_check(Dynamics.centre(wider, 1270, 34, full).y > cg_full.y, "cargo position affects moment")
	var response: float = Dynamics.yaw_response(p, 1270, 204, cg_full)
	p.yaw_inertia_kg_m2 *= 2.0
	_check(Dynamics.yaw_response(p, 1270, 204, cg_full) < response, "yaw inertia")
	var air: Vector3 = Dynamics.aerodynamic_accel(p, Vector3(20, 0, 15), 1270)
	_check(air.x > 0.0 and air.z > 0.0 and Dynamics.aerodynamic_accel(p, Vector3(-20, 0, -15), 1270).is_equal_approx(-air), "signed relative wind drag")
	p.frontal_area_m2 *= 2.0
	p.side_area_m2 *= 2.0
	_check(Dynamics.aerodynamic_accel(p, Vector3(20, 0, 15), 1270).is_equal_approx(air * 2.0), "both aerodynamic areas")
	p.drag_coefficient *= 0.5
	p.side_drag_coefficient *= 0.5
	_check(Dynamics.aerodynamic_accel(p, Vector3(20, 0, 15), 1270).is_equal_approx(air), "both drag coefficients")
	var lean: Vector2 = Dynamics.suspension_target(p, cg_full, -5, 5)
	_check(absf(lean.y) > absf(Dynamics.suspension_target(p, cg_empty, -5, 5).y), "higher CG increases roll")
	p.front_spring_n_m *= 2.0
	_check(Dynamics.suspension_target(p, cg_full, -5, 5).length() < lean.length(), "front spring stiffness")
	p.rear_spring_n_m *= 2.0
	_check(Dynamics.suspension_target(p, cg_full, -5, 5).length() < lean.length() * 0.6, "rear spring stiffness")
	p.roll_compliance = 0.5
	_check(Dynamics.suspension_target(p, cg_full, -5, 5).y < lean.y * 0.3, "roll compliance")
	var compression: float = Dynamics.compression_m(PROFILE, 2000, 0.5)
	p.front_travel_m = 0.01
	p.rear_travel_m = 0.01
	_check(Dynamics.compression_m(p, 2000, 0.5) <= 0.01001 and compression > 0.01, "axle travel stop")
	p.front_travel_m = 0.095
	p.rear_travel_m = 0.095
	p.clearance_m = 0.04
	_check(is_zero_approx(Dynamics.compression_m(p, 2000, 0.5)), "clearance bounds compression")
	var brake: float = Dynamics.brake_accel(p, 10.0, wet.x, 0.62)
	p.arcade_abs = false
	_check(Dynamics.brake_accel(p, 10.0, wet.x, 0.62) < brake, "ABS prevents locked-axle penalty")
	var bias: float = Dynamics.brake_accel(p, 10.0, 1.0, 0.62)
	p.front_brake_fraction = 0.9
	_check(Dynamics.brake_accel(p, 10.0, 1.0, 0.62) < bias, "front/rear brake distribution")
	var radius: float = p.steering_radius_m()
	p.minimum_turn_radius_m *= 2.0
	_check(p.steering_radius_m() > radius, "minimum turning radius")
	p.minimum_turn_radius_m = 1.0
	p.max_wheel_angle_degrees = 10.0
	_check(p.steering_radius_m() > radius, "wheel angle limits radius")
	var longer: float = p.steering_radius_m()
	p.wheelbase_m *= 2.0
	_check(p.steering_radius_m() > longer, "wheelbase limits radius")

func _stage() -> void:
	floor_body = StaticBody3D.new()
	floor_body.position.y = -0.5
	floor_body.collision_layer = WorldLayers.ROAD
	var box := BoxShape3D.new()
	box.size = Vector3(500, 1, 500)
	var collider := CollisionShape3D.new()
	collider.shape = box
	floor_body.add_child(collider)
	root.add_child(floor_body)
	truck = Truck.instantiate()
	root.add_child(truck)
	body = truck.body as CharacterBody3D
	sprung = body.get_node("Visual/Suspension")
	if output.is_empty():
		return
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(500, 500)
	plane.mesh = mesh
	plane.position.y = 0.01
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#777b79")
	plane.material_override = material
	root.add_child(plane)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("#8ab6d0")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("#e8e7dd")
	sky.environment.ambient_light_energy = 0.75
	root.add_child(sky)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 35, 0)
	light.light_color = Color("#ffdeaa")
	light.light_energy = 1.2
	light.shadow_enabled = true
	root.add_child(light)
	camera = Camera3D.new()
	body.add_child(camera)
	camera.current = true
	camera.set_orthogonal(4.5, 0.1, 150.0)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ui := CanvasLayer.new()
	root.add_child(ui)
	caption = Label.new()
	caption.position = Vector2(24, 20)
	caption.add_theme_font_size_override("font_size", 28)
	caption.add_theme_color_override("font_color", Color.WHITE)
	caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x", 2)
	caption.add_theme_constant_override("shadow_offset_y", 2)
	ui.add_child(caption)

func _ticks(count: int, throttle: float, brake: float, steer: float = 0.0) -> void:
	truck.set_controls(throttle, brake, steer)
	for i: int in range(count):
		await physics_frame

func _reset(load_count: int, wet: float = 0.0, wind: Vector3 = Vector3.ZERO, dirt: bool = false) -> void:
	floor_body.collision_layer = WorldLayers.TERRAIN if dirt else WorldLayers.ROAD
	truck.reset_to(Transform3D(Basis.IDENTITY, Vector3.UP * 0.08))
	truck.cargo.set_count(load_count)
	truck.set_environment(wet, wind)
	await _ticks(25, 0, 0)

func _reach(kmh: float) -> void:
	truck.set_controls(kmh / truck.config.max_forward_kmh, 0, 0)
	for tick: int in range(600):
		await physics_frame
		if absf(truck.speed_kmh() - kmh) < 0.15:
			break
	_check(absf(truck.speed_kmh() - kmh) < 0.25, "reached controlled approach speed")

func _capture(name: String, title: String, offset: Vector3) -> void:
	if output.is_empty():
		return
	camera.position = offset
	camera.basis = Basis.looking_at(Vector3.UP - offset)
	camera.reset_physics_interpolation()
	caption.text = title
	# Hold the measured tick during the render; do not advance the physical trial.
	truck.set_physics_process(false)
	body.get_node("Visual").set_physics_process(false)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "capture " + name)
	body.get_node("Visual").set_physics_process(true)
	truck.set_physics_process(true)

func _braking(load_count: int, wet: float, name: String) -> float:
	await _reset(load_count, wet)
	await _reach(61.0)
	var start: float = body.position.z
	truck.set_controls(0, 1, 0)
	for i: int in range(360):
		await physics_frame
		if i == 19 and not name.is_empty():
			var text: String = "%s | Frenada desde 61 km/h\n%.0f kg · %.1f km/h · cabeceo %.2f°" % ["Cargada" if load_count else "Vacía", truck.mass_kg(), truck.speed_kmh(), rad_to_deg(sprung.rotation.x)]
			await _capture(name, text, Vector3(-5.6, 1.9, -1.0))
		if truck.signed_speed_mps() <= 0.01:
			break
	_check(body.is_on_floor() and truck.cargo.count() == load_count and truck.condition_percent() == 100.0, "braking safe")
	return start - body.position.z

func _corner(count: int, name: String) -> float:
	await _reset(count)
	await _reach(40.0)
	await _ticks(24, 40.0 / truck.config.max_forward_kmh, 0, 0.72)
	var lean: float = absf(rad_to_deg(sprung.rotation.z))
	var text: String = "%s | Curva a 40 km/h\n%.0f kg · balanceo %.2f°" % ["Cargada" if count else "Vacía", truck.mass_kg(), lean]
	await _capture(name, text, Vector3(-4.2, 2.2, 4.5))
	_check(body.is_on_floor() and truck.cargo.count() == count, "controlled curve intact")
	return lean

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		Engine.max_fps = 0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			output = arg.trim_prefix("--capture=")
	_fields()
	_stage()
	var empty_brake: float = await _braking(0, 0.0, "brake-empty")
	var full_brake: float = await _braking(6, 0.0, "brake-full")
	var wet_brake: float = await _braking(6, 1.0, "")
	_check(full_brake > empty_brake + 1.0, "loaded braking distance grows")
	_check(wet_brake > full_brake + 3.0, "wet braking distance grows")
	var empty_lean: float = await _corner(0, "corner-empty")
	var full_lean: float = await _corner(6, "corner-full")
	_check(full_lean > empty_lean * 1.08, "loaded vehicle visibly leans more")
	await _reset(6, 0.0)
	await _reach(40)
	await _ticks(24, 40.0 / truck.config.max_forward_kmh, 0, 1.0)
	var dry_rate: float = absf(body.rotation.y)
	await _reset(6, 1.0)
	await _reach(40)
	await _ticks(24, 40.0 / truck.config.max_forward_kmh, 0, 1.0)
	_check(absf(body.rotation.y) < dry_rate, "wet turning saturates earlier")
	await _reset(6, 0.0, Vector3.ZERO, true)
	await _reach(40)
	await _ticks(24, 40.0 / truck.config.max_forward_kmh, 0, 1.0)
	_check(absf(body.rotation.y) < dry_rate, "terrain contacts reduce lateral grip")
	await _reset(6, 0.0, Vector3(25, 0, 0))
	await _reach(40)
	await _ticks(120, 40.0 / truck.config.max_forward_kmh, 0)
	var drift: float = body.position.x
	_check(drift > 0.10 and body.is_on_floor(), "wind physically pushes the rolling truck")
	_check(truck.tyre_wear > truck.config.physical.initial_wear, "actual driven distance increases wear")
	truck.set_tyre_condition(2.0, 0.6)
	_check(is_equal_approx(truck.tyre_pressure_bar, 2) and is_equal_approx(truck.tyre_wear, 0.6), "local tyre state is mutable per vehicle")
	_check(truck.powertrain.profile == truck.config.physical, "physics and presentation share configured RPM state")
	print("Physical profile %d/%d; stopping at 61 km/h empty %.2f m, filled %.2f m, wet filled %.2f m; 40 km/h corner roll %.2f/%.2f deg; wet/dirt reduced yaw; crosswind drift %.2f m" % [checks-failures, checks, empty_brake, full_brake, wet_brake, empty_lean, full_lean, drift])
	quit(0 if failures == 0 else 1)
