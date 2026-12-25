extends SceneTree
## Pure field checks and actual fixed-tick maneuvers on independent lanes.
const Truck = preload("res://game/vehicles/white_truck.tscn")
const Physical = preload("res://game/vehicles/white_truck_physics.tres")
const Surface = VehicleRoadProfile.Surface
const Zone = VehicleRoadState.Zone
var checks: int = 0
var failures: int = 0
var truck: VehicleDrive
var body: CharacterBody3D
var sprung: Node3D
var output: String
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
	var p: VehicleRoadProfile = Physical.road.duplicate(true)
	var s := VehicleRoadState.new()
	var base: VehiclePhysicalProfile = Physical.duplicate(true)
	base.road = p
	var road: Vector2 = s.grip(p, base, Surface.ASPHALT, 0, 0, 40, 3.5, 0)
	var gravel: Vector2 = s.grip(p, base, Surface.GRAVEL, 0, 0, 40, 3.5, 0)
	var picon: Vector2 = s.grip(p, base, Surface.PICON, 0, 0, 40, 3.5, 0)
	var ice: Vector2 = s.grip(p, base, Surface.ICE, 0, 0, 40, 3.5, 0)
	_check(road.x > gravel.x and gravel.x > picon.x and picon.x > ice.x, "loose and frozen longitudinal grip")
	_check(road.y > gravel.y and gravel.y > picon.y and picon.y > ice.y, "loose and frozen lateral grip")
	var wet: Vector2 = s.grip(p, base, Surface.ASPHALT, 1, 0, 61, 3.5, 0)
	var plane: Vector2 = s.grip(p, base, Surface.ASPHALT, 1, 0.006, 61, 3.5, 0)
	_check(plane.x < wet.x * 0.65 and plane.y < wet.y * 0.65, "standing water at speed aquaplanes")
	_check(s.grip(p, base, Surface.ASPHALT, 1, 0.006, 20, 3.5, 0).is_equal_approx(wet), "low speed wet not aquaplaning")
	p.aquaplaning_depth_m = 0.01
	_check(s.grip(p, base, Surface.ASPHALT, 1, 0.006, 61, 3.5, 0).is_equal_approx(wet), "film threshold")
	p.aquaplaning_depth_m = Physical.road.aquaplaning_depth_m
	p.aquaplaning_kmh = 80
	_check(s.grip(p, base, Surface.ASPHALT, 1, 0.006, 61, 3.5, 0).is_equal_approx(wet), "speed threshold")
	p.aquaplaning_kmh = Physical.road.aquaplaning_kmh
	p.aquaplaning_grip *= 0.5
	_check(s.grip(p, base, Surface.ASPHALT, 1, 0.006, 61, 3.5, 0).x < plane.x, "aquaplaning residual grip")
	_check(s.wade_factor(p, p.wading_depth_m * 0.75) < 1 and s.wade_factor(p, p.wading_depth_m) == 0, "wade depth limits power")
	_check(s.max_grade(p, 0) > s.max_grade(p, 1) and s.slope_allowed(p, 0.36, false, 0) and not s.slope_allowed(p, 0.36, false, 1), "loaded gradient limit")
	p.approach_degrees = 10
	_check(not s.slope_allowed(p, 0.25, false, 0) and s.slope_allowed(p, 0.25, true, 0), "approach angle separately")
	p.departure_degrees = 8
	_check(not s.slope_allowed(p, 0.25, true, 0), "departure angle separately")
	_check(not VehicleTerrain.crest_blocks(base, p, 0, 0.04, 0), "smooth crest safe")
	_check(VehicleTerrain.crest_blocks(base, p, 0, 0.4, 0), "breakover and chassis clearance")
	p.breakover_degrees = 10
	_check(VehicleTerrain.crest_blocks(base, p, 0, 0.1, 0), "breakover angle independently limits crest")
	p.breakover_degrees = 70
	base.clearance_m = 0.08
	_check(VehicleTerrain.crest_blocks(base, p, 0, 0.1, 0), "clearance independently limits crest")
	p.wheel_travel_scale = Vector4(0.5, 1, 1, 1.5)
	_check(VehicleTerrain.wheel_travel(base, 0) < VehicleTerrain.wheel_travel(base, 1) and VehicleTerrain.wheel_travel(base, 3) > VehicleTerrain.wheel_travel(base, 2), "per-wheel travel")
	var rebound: Vector2 = VehicleTerrain.wheel_spring(p, 0.0, 0.0, 0.06, 0.1, 1.0 / 60.0)
	p.wheel_rebound_rate *= 0.5
	_check(VehicleTerrain.wheel_spring(p, 0, 0, 0.06, 0.1, 1.0 / 60.0).x < rebound.x, "rebound response")
	var undamped: Vector2 = VehicleTerrain.wheel_spring(p, 0, 1, 0, 0.10, 1.0 / 60.0)
	p.wheel_damping = 1.8
	_check(absf(VehicleTerrain.wheel_spring(p, 0, 1, 0, 0.10, 1.0 / 60.0).y) < absf(undamped.y), "rebound damping")
	s.elapsed_s = 0
	var gust: Vector3 = s.gust(p, Vector3.ZERO, Vector3(20,0,0))
	s.elapsed_s = p.gust_period_s * 0.25
	_check(s.gust(p, Vector3.ZERO, Vector3(20,0,0)).x > gust.x, "gust phase")
	p.gust_period_s *= 2
	_check(s.gust(p, Vector3.ZERO, Vector3(20,0,0)).x < 20, "gust period")
	p.gust_response = 0.0
	_check(s.gust(p, Vector3.ZERO, Vector3(20,0,0)) == Vector3.ZERO, "gust response")
	_check(VehicleRoadState.fog_density(0.00042, 1, 100, 200) == 0.00042 and VehicleRoadState.fog_density(0.00042, 1, 290, 200) > 0.02, "altitude fog only above threshold")
	s.service()
	for i: int in range(60):
		s.advance_thermal(p, 1, 1474, 1270, 10, 3.0, 1, 0.30, 0.9)
	_check(s.brake_c > p.brake_fade_start_c and s.brake_factor(p) < 1, "thermal brake fade")
	var hot_brakes: float = s.brake_c
	var hot_engine: float = s.engine_c
	var hot_factor: float = s.power_factor(p)
	p.engine_derate_start_c = 90
	p.engine_derate_full_c = 105
	_check(s.power_factor(p) < hot_factor, "engine temperature derating")
	var cold := VehicleRoadState.new()
	p.brake_heat_capacity_j_c *= 2
	p.engine_heat_c_s *= 0.5
	for i: int in range(60):
		cold.advance_thermal(p, 1, 1474, 1270, 10, 3, 1, 0.3, 0.9)
	_check(cold.brake_c < hot_brakes and cold.engine_c < hot_engine, "heat capacity and engine heat rate")
	p.brake_cooling_rate *= 2
	p.engine_cooling_rate *= 2
	var before_cooling: Vector2 = Vector2(cold.brake_c, cold.engine_c)
	cold.advance_thermal(p, 1, 1474, 1270, 25, 0, 0, 0, 0)
	_check(cold.brake_c < before_cooling.x and cold.engine_c < before_cooling.y, "airflow cooling")
	var clutch: float = s.clutch_wear
	s.advance_thermal(p, 1, 1474, 1270, 0.7, 0, 1, 0.3, 0.5)
	_check(s.clutch_wear > clutch, "clutch slip wear on incline")
	s.service()
	for i: int in range(20):
		s.advance_load(p, 0.1, 5, 0, 0.9, true)
	_check(s.load_drift_m < -0.02 and absf(s.load_drift_m) <= p.cargo_drift_limit_m, "sustained cargo shift bounded")
	var old_drift: float = s.load_drift_m
	s.advance_load(p, 0.1, 0, 0, 0.9, true)
	_check(s.load_drift_m == old_drift, "cargo displacement persists until unloaded")
	s.advance_load(p, 0.1, 0, 0, 0.9, false)
	_check(s.load_drift_m == 0, "unloading clears displaced cargo")
	s.service()
	p.rollover_degrees = 30
	p.rollover_dwell_s = 0.5
	s.advance_load(p, 0.2, 8, 25, 1.0, true)
	_check(s.rollover_side == 0, "brief lateral impulse no rollover")
	s.advance_load(p, 0.4, 8, 25, 1.0, true)
	_check(s.rollover_side > 0, "sustained bank and lateral force trigger rollover")
	_check(VehicleRoadState.zone(Vector3(0,0.7,-1.2),Vector3.BACK,0.35) == Zone.FRONT and VehicleRoadState.zone(Vector3(0.8,0.5,0),Vector3.LEFT,0.35) == Zone.SIDE and VehicleRoadState.zone(Vector3(0,0.02,0),Vector3.UP,0.35) == Zone.UNDERBODY and VehicleRoadState.zone(Vector3(0,1.3,1),Vector3.FORWARD,0.35) == Zone.BED, "four impact zones")
	for i: int in range(4):
		s.record_damage(p, i, 10)
		_check(s.zone_damage[i] == 10 * p.zone_damage_scale[i], "zone damage multiplier")
	_check(not s.puncture(p, 2, 3) and s.puncture(p, 2, p.puncture_impact_mps), "puncture threshold and wheel")
	_check(s.puncture_mask == 4 and s.limit_kmh(p, 61) == p.puncture_max_kmh, "puncture speed restriction")
	_check(s.grip(p, base, Surface.ASPHALT, 0, 0, 20, 3.5, 0).x < 1, "puncture grip")
	s.reset_transient()
	_check(s.puncture_mask == 4, "rescue does not repair puncture")
	s.service()
	_check(s.puncture_mask == 0 and s.clutch_wear == 0, "service repairs puncture and clutch")
	_check(s.attach_trailer(p, 2200, true) and not s.attach_trailer(p, 2201, true) and not s.attach_trailer(p, 751, false) and s.attach_trailer(p, 750, false), "Toyota braked/unbraked towing limits")
	_check(s.noise_db(p, 1, 0.3, 1) > s.noise_db(p, 1, 0.3, 0), "load noise")
	p.engine_noise_offset_db = 3.0
	_check(s.noise_db(p, 0, 0, 0) == 3.0, "vehicle noise offset")
	# Individually vary thresholds and rates, without mutating the truck resource.
	var a := VehicleRoadState.new()
	var b := VehicleRoadState.new()
	var q: VehicleRoadProfile = Physical.road.duplicate(true)
	var r: VehicleRoadProfile = q.duplicate(true)
	a.brake_c = 190
	a.engine_c = 120
	b.brake_c = 190
	b.engine_c = 120
	r.brake_fade_start_c += 20
	_check(a.brake_factor(r) > a.brake_factor(q), "fade onset changes braking")
	r.brake_fade_start_c = q.brake_fade_start_c
	r.brake_fade_full_c += 70
	_check(a.brake_factor(r) > a.brake_factor(q), "fade end changes braking")
	r.engine_derate_start_c += 8
	_check(a.power_factor(r) > a.power_factor(q), "thermal derate onset")
	r.engine_derate_start_c = q.engine_derate_start_c
	r.engine_derate_full_c += 20
	_check(a.power_factor(r) > a.power_factor(q), "thermal derate endpoint")
	r.brake_cooling_rate *= 2
	r.engine_cooling_rate *= 2
	a.advance_thermal(q,1,1474,1270,20,0,0,0,0)
	b.advance_thermal(r,1,1474,1270,20,0,0,0,0)
	_check(b.brake_c < a.brake_c, "brake cooling coefficient")
	_check(b.engine_c < a.engine_c, "engine cooling coefficient")
	a.service()
	b.service()
	r.clutch_wear_per_s *= 2
	a.advance_thermal(q,1,1474,1270,1,0,1,0.3,0)
	b.advance_thermal(r,1,1474,1270,1,0,1,0.3,0)
	_check(b.clutch_wear > a.clutch_wear and b.power_factor(q) < a.power_factor(q), "clutch wear coefficient reduces transmitted power")
	a.service()
	b.service()
	r.cargo_drift_delay_s = 1.2
	a.advance_load(q,1,5,0,0.9,true)
	b.advance_load(r,1,5,0,0.9,true)
	_check(absf(a.load_drift_m) > absf(b.load_drift_m), "cargo drift delay")
	r.cargo_drift_delay_s = q.cargo_drift_delay_s
	r.cargo_drift_rate_m_s *= 2
	a.service()
	b.service()
	a.advance_load(q,1,5,0,0.9,true)
	b.advance_load(r,1,5,0,0.9,true)
	_check(absf(b.load_drift_m) > absf(a.load_drift_m), "cargo drift rate")
	r.cargo_drift_limit_m = 0.02
	b.advance_load(r,1,5,0,0.9,true)
	_check(absf(b.load_drift_m) <= r.cargo_drift_limit_m + 0.0001, "cargo drift limit")
	_check(VehicleRoadState.braking_speed(10,1,-2,1,20) > 10 and VehicleRoadState.braking_speed(10,3,-2,1,20) < 10, "insufficient hot/icy braking cannot hold downhill speed")
	var rollback: float = a.rollback_velocity(q,0.2,0,1)
	r.rollback_accel *= 2
	_check(a.rollback_velocity(r,0.2,0,1) < rollback, "rollback acceleration")
	r.rollback_grade = 0.25
	_check(a.rollback_velocity(r,0.2,0,1) == 0, "rollback grade threshold")
	a.attach_trailer(q,1000,true)
	r.tow_drag_mps2 *= 2
	_check(a.tow_resistance(r,1270) > a.tow_resistance(q,1270), "trailer drag coefficient")


func _floor(label: String, at: Vector3, size: Vector3, angle: float = 0, curb: bool = false) -> StaticBody3D:
	var block := StaticBody3D.new()
	block.name = label
	block.rotation.x = angle
	block.position = at - block.basis.y * size.y * 0.5
	block.collision_layer = WorldLayers.ROAD
	if curb:
		block.set_meta(&"vehicle_step", true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	root.add_child(block)
	if not output.is_empty():
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		visual.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#d0bfa5") if curb else Color("#666c74")
		visual.material_override = m
		block.add_child(visual)
	return block

func _setup() -> void:
	_floor("TestAsphalt", Vector3.ZERO, Vector3(80, 1, 300))
	_floor("LowCurb", Vector3(0,0.12,-6), Vector3(5,0.12,8), 0, true)
	_floor("TallCurb", Vector3(15,0.32,-6), Vector3(5,0.32,8), 0, true)
	_floor("UnevenBump", Vector3(25.72,0.07,-3), Vector3(0.65,0.07,3))
	_floor("FastCurb", Vector3(-15,0.12,-6), Vector3(5,0.12,8), 0, true)
	_floor("Descent", Vector3(100,0,0), Vector3(30,1,2500), -atan(0.24))
	_floor("Ascent", Vector3(200,0,0), Vector3(30,1,2500), atan(0.24))
	_floor("SteepAscent", Vector3(300,0,0), Vector3(30,1,300), atan(0.36))
	_floor("Curve", Vector3(-100,0,0), Vector3(200,1,500))
	truck = Truck.instantiate()
	root.add_child(truck)
	body = truck.body as CharacterBody3D
	sprung = body.get_node("Visual/Suspension")
	if output.is_empty():
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#86b5d5")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#e8e7dd")
	world.environment.ambient_light_energy = 0.8
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 50, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	root.add_child(sun)
	camera = Camera3D.new()
	body.add_child(camera)
	camera.current = true
	camera.set_orthogonal(5.2, 0.1, 180)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	caption = Label.new()
	caption.position = Vector2(26, 22)
	caption.add_theme_font_size_override("font_size", 28)
	caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x", 2)
	caption.add_theme_constant_override("shadow_offset_y", 2)
	canvas.add_child(caption)

func _capture(name: String, text: String, offset: Vector3) -> void:
	if output.is_empty():
		return
	camera.position = offset
	camera.basis = Basis.looking_at(Vector3.UP - offset)
	camera.reset_physics_interpolation()
	caption.text = text
	truck.set_physics_process(false)
	body.get_node("Visual").set_physics_process(false)
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "capture " + name)
	body.get_node("Visual").set_physics_process(true)
	truck.set_physics_process(true)

func _ticks(n: int, throttle: float, brake: float, steer: float = 0.0) -> void:
	truck.set_controls(throttle, brake, steer)
	for i: int in range(n):
		await physics_frame

func _reset(x: float, z: float, load_count: int, grade: float = 0.0) -> void:
	truck.service_vehicle()
	truck.attach_trailer(0, false)
	truck.reset_to(Transform3D(Basis.IDENTITY, Vector3(x, -grade * z + 0.7, z)))
	truck.cargo.set_count(load_count)
	truck.set_environment(0, Vector3.ZERO)
	truck.set_road_conditions(Surface.AUTO, 0, Vector3.ZERO)
	await _ticks(40, 0, 0)
	_check(body.is_on_floor(), "test lane grounded %.0f" % x)

func _curb() -> void:
	await _reset(0, 3, 6)
	truck.set_controls(8.0 / 61.0, 0, 0)
	var captured: bool = false
	for i: int in range(600):
		await physics_frame
		if truck.curb_steps > 0 and not captured:
			captured = true
			await _ticks(30, 8.0 / 61.0, 0)
			await _capture("curb-safe", "Bordillo de 12 cm · avance suave\n%.1f km/h · daño %.0f%%" % [truck.speed_kmh(),100-truck.condition_percent()], Vector3(-4.2, 2.4, -4.5))
		if body.position.z < -7.0:
			break
	print("CURB safe steps=", truck.curb_steps, " rise=", truck.last_curb_rise_m, " z=", body.position.z, " condition=", truck.condition_percent())
	_check(truck.curb_steps > 0 and body.position.z < -7.0 and truck.condition_percent() == 100 and body.is_on_floor(), "safe swept curb actually traversed")
	await _reset(15, 3, 6)
	await _ticks(450, 8.0 / 61.0, 0)
	print("CURB tall steps=", truck.curb_steps, " z=", body.position.z, " y=", body.position.y, " last rise=", truck.last_curb_rise_m)
	_check(truck.curb_steps == 0 and body.position.z > -5, "too tall curb is not traversed")
	await _reset(-15, 25, 6)
	await _ticks(220, 1.0, 0)
	truck.set_controls(0, 0, 0)
	for i: int in range(300):
		await physics_frame
		if truck.condition_percent() < 100:
			break
	print("CURB fast condition=", truck.condition_percent(), " puncture=", truck.road_state.puncture_mask, " z=", body.position.z)
	_check(truck.road_state.zone_damage[Zone.UNDERBODY] > 0 or truck.condition_percent() < 100, "fast curb causes actual damage")
	await _capture("curb-fast", "Bordillo · impacto a velocidad excesiva\nDaño %.1f%% · pinchazo %s" % [100-truck.condition_percent(), "sí" if truck.road_state.puncture_mask else "no"], Vector3(-4.2,2.4,-4.5))

func _descent() -> void:
	await _reset(100, 0, 6, -0.24)
	await _ticks(180, 0.65, 0)
	await _capture("descent-cold", "Bajada del 24%% · inicio\nFrenos %.1f °C · %.1f km/h" % [truck.road_state.brake_c,truck.speed_kmh()], Vector3(-5, 2.3, -3.0))
	var cold: float = truck.road_state.brake_c
	var peak: float = cold
	var min_factor: float = 1.0
	var captured_hot: bool = false
	var air_ticks: int = 0
	var air_run: int = 0
	var max_air_run: int = 0
	for i: int in range(5700):
		var speed: float = maxf(0.0,truck.signed_speed_mps())
		var brake: float = clampf((2.3 + (speed - 10.0) * 2.5) / maxf(0.1,9.13 * truck.road_state.brake_factor(truck.config.physical.road)),0,1)
		truck.set_controls(0, brake, 0)
		await physics_frame
		if not body.is_on_floor():
			air_ticks += 1
			air_run += 1
			max_air_run = maxi(max_air_run, air_run)
		else:
			air_run = 0
		peak = maxf(peak, truck.road_state.brake_c)
		min_factor = minf(min_factor, truck.road_state.brake_factor(truck.config.physical.road))
		if min_factor < 0.55 and not captured_hot:
			captured_hot = true
			await _capture("descent-hot", "Bajada del 24%% · frenado sostenido\nFrenos %.1f °C · eficacia %.0f%%" % [truck.road_state.brake_c,100*min_factor], Vector3(-5, 2.3, -3.0))
	print("DESCENT brake ", cold, " peak=", peak, " final=", truck.road_state.brake_c, " minimum factor=", min_factor, " position=", body.position, " air=",air_ticks," max consecutive=",max_air_run," floor=",body.is_on_floor()," capture=",captured_hot)
	_check(peak > cold + 90 and min_factor < 0.55 and max_air_run <= 2 and absf(body.position.y - 0.24 * body.position.z) < 0.6 and captured_hot, "long real downhill heats brakes and fades")

func _ascent(count: int, name: String) -> Vector2:
	await _reset(200, 0, count, 0.24)
	await _ticks(120,1,0)
	var start_speed: float = truck.speed_kmh()
	await _ticks(2100,1,0)
	_check(body.is_on_floor() and truck.cargo.count() == count and body.position.z < -200, "real uphill traversal")
	await _capture(name, "Subida del 24%% · %s\n%.0f kg · motor %.1f °C · %.1f km/h" % ["cargada" if count else "vacía",truck.mass_kg(),truck.road_state.engine_c,truck.speed_kmh()], Vector3(-5,2.3,3.8))
	return Vector2(start_speed, truck.road_state.engine_c)

func _wind(gust: Vector3, name: String) -> Vector2:
	await _reset(-100,0,6)
	truck.set_road_conditions(Surface.PICON,0,gust)
	await _ticks(300,40.0/61.0,0)
	await _ticks(24,40.0/61.0,0,0.58)
	var measured := Vector2(body.position.x + 100,absf(rad_to_deg(sprung.rotation.z)))
	await _capture(name, "Curva sobre picón · %s\nDesplazamiento %.2f m · balanceo %.2f°" % ["ráfagas" if gust.length()>0 else "sin viento",measured.x,measured.y], Vector3(-4.2,2.3,4.0))
	_check(truck.last_surface == Surface.PICON and body.is_on_floor(), "picón used in real contact handling")
	return measured

func _additional_real() -> void:
	await _reset(25,3,6)
	truck.set_controls(9.0 / 61.0,0,0)
	var max_wheel_difference: float = 0.0
	for tick: int in range(480):
		await physics_frame
		var left: Node3D = body.get_node("Visual/FrontLeft")
		var right: Node3D = body.get_node("Visual/FrontRight")
		max_wheel_difference = maxf(max_wheel_difference, absf(left.position.y - right.position.y))
	_check(max_wheel_difference > 0.008 and truck.condition_percent() == 100, "one-sided real bump moves wheel independently")
	print("BUMP travel difference ", max_wheel_difference)

	await _reset(300,0,6,0.36)
	await _ticks(90,1,0)
	_check(truck.signed_speed_mps() < -0.1 and truck.road_state.clutch_wear > 0, "loaded steep hill rolls back, wears clutch")
	await _ticks(90,0,1.0)
	_check(absf(truck.signed_speed_mps()) < 0.15, "brake arrests rollback instead of engaging reverse")
	await _reset(300,0,0,0.36)
	await _ticks(120,1,0)
	_check(truck.signed_speed_mps() > 0.5, "empty truck can climb same slope")
	await _reset(-100,0,6)
	await _ticks(120,1,0)
	var untowed: float = truck.speed_kmh()
	await _reset(-100,0,6)
	_check(truck.attach_trailer(1000,true), "valid trailer accepted")
	await _ticks(120,1,0)
	_check(truck.speed_kmh() < untowed and truck.mass_kg() > 2000, "towed mass slows actual acceleration")
	await _reset(-100,0,6)
	truck.set_road_conditions(Surface.ASPHALT,0.35,Vector3.ZERO)
	await _ticks(180,1,0)
	_check(truck.speed_kmh() < 1.0, "deep water limits actual drive")
	await _reset(-100,0,6)
	truck.road_state.puncture(truck.config.physical.road,0,12)
	await _ticks(300,1,0)
	_check(truck.speed_kmh() <= truck.config.physical.road.puncture_max_kmh + 0.2, "actual punctured top speed")
	truck.reset_to(Transform3D(Basis.IDENTITY,Vector3(-100,0.7,0)))
	_check(truck.road_state.puncture_mask != 0, "puncture survives rescue")
	truck.service_vehicle()
	_check(truck.road_state.puncture_mask == 0, "workshop repairs vehicle")
	await _reset(-100,0,6)
	truck.set_environment(1,Vector3.ZERO)
	truck.set_road_conditions(Surface.ASPHALT,0.006,Vector3.ZERO)
	await _ticks(420,1,0)
	_check(truck.get("_grip").x < 0.45, "actual wheel grip falls at high speed over water")
	await _reset(-100,0,6)
	# Vehicle-specific threshold is changed only in this isolated fixture.
	truck.config = truck.config.duplicate() as VehicleConfig
	truck.config.physical = truck.config.physical.duplicate() as VehiclePhysicalProfile
	truck.config.physical.road = truck.config.physical.road.duplicate() as VehicleRoadProfile
	truck.config.physical.road.rollover_degrees = 32
	truck.config.physical.road.rollover_dwell_s = 0.35
	await _ticks(300,1,0)
	await _ticks(100,1,0,1.0)
	_check(truck.road_state.rollover_side != 0 and truck.condition_percent() < 100 and absf(sprung.rotation.z) > 0.3, "real excessive turn triggers recovery-required rollover")

func _run() -> void:
	Engine.max_fps = 0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			output = arg.trim_prefix("--capture=")
	_fields()
	_setup()
	if "--descent-only" in OS.get_cmdline_user_args():
		await _descent()
		quit(0 if failures == 0 else 1)
		return
	await _curb()
	if "--curb-only" in OS.get_cmdline_user_args():
		quit(0 if failures == 0 else 1)
		return
	await _descent()
	var empty: Vector2 = await _ascent(0,"ascent-empty")
	var loaded: Vector2 = await _ascent(6,"ascent-full")
	print("ASCENT speed2s/temperature empty=", empty, " full=", loaded)
	_check(empty.x > loaded.x and loaded.y > empty.y + 0.5, "cargo reduces uphill acceleration and heats motor more")
	var calm: Vector2 = await _wind(Vector3.ZERO,"wind-calm")
	var windy: Vector2 = await _wind(Vector3(28,0,0),"wind-gust")
	print("WIND calm=", calm, " gust=", windy)
	_check(windy.x > calm.x + 0.1, "actual gust alters curve trajectory")
	await _additional_real()
	print("ROAD ENDURANCE ", checks-failures,"/",checks)
	quit(0 if failures == 0 else 1)
