extends SceneTree
## --headless --fixed-fps 60 --script res://tests/tilp_limits.gd -- --report=PATH
## Isolated lanes, with one initial spawn per case. Speed and heading always
## evolve from the game's input, ground contacts and fixed physics ticks.
const BUS := preload("res://game/vehicles/bus_tilp_1a1.tscn")
const Surface = VehicleRoadProfile.Surface
const HZ := 60
const DT := 1.0 / HZ
const FULL := 51

var bus: VehicleDrive
var body: CharacterBody3D
var report := {}
var failures := PackedStringArray()
var checks := 0
var discomfort_events := 0
var air_ticks := 0
var blocked_ticks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _lane(x: float, grade: float) -> void:
	var road := StaticBody3D.new()
	road.rotation.x = atan(grade)
	road.position = Vector3.RIGHT * x - road.basis.z * 480.0
	road.collision_layer = WorldLayers.ROAD
	var shape := CollisionShape3D.new()
	# 20 m cells keep wheel contact normals stable over the full descent.
	var pavement := PlaneMesh.new()
	pavement.size = Vector2(80, 1100)
	pavement.subdivide_depth = 54
	pavement.subdivide_width = 3
	shape.shape = pavement.create_trimesh_shape()
	road.add_child(shape)
	root.add_child(road)

func _start(x: float, grade: float, passengers: int = 0) -> void:
	bus.service_vehicle()
	bus.reset_to(Transform3D(Basis(Vector3.RIGHT, atan(grade)), Vector3(x, 0.03, 0)))
	_check(bus.try_load_count(passengers), "load %d at %.0f" % [passengers, x])
	bus.set_environment(0.0, Vector3.ZERO)
	bus.set_road_conditions(Surface.AUTO, 0.0, Vector3.ZERO)
	bus.set_controls(0, 1, 0)
	# Settle without holding brake long enough to command reverse.
	for i: int in range(16):
		await physics_frame
	_check(body.is_on_floor() and absf(bus.current_grade - grade) < 0.001, "settled on %.2f" % grade)

func _tick() -> void:
	await physics_frame
	if not body.is_on_floor():
		air_ticks += 1
	if body.is_on_wall() or bus.get("sweep_blocked"):
		blocked_ticks += 1

func _hold(frames: int, throttle: float, brake: float) -> void:
	bus.set_controls(throttle, brake, 0)
	for i: int in range(frames):
		await _tick()

func _grades() -> void:
	var grades := []
	for i: int in range(3):
		var grade: float = [0.22, 0.16, 0.18][i]
		var count: int = 0 if i == 0 else FULL
		await _start(100.0 * (i + 1), grade, count)
		var start := body.global_position
		await _hold(4 * HZ, 1, 0)
		var speed := bus.signed_speed_mps()
		var result := {"requested_grade": grade, "measured_grade": bus.current_grade,
			"mass_kg": bus.mass_kg(), "speed_4s_mps": speed, "advance_xz_m": start.z - body.global_position.z,
			"engine_c": bus.road_state.engine_c, "clutch_wear": bus.road_state.clutch_wear}
		if i < 2:
			_check(speed > 0.5 and body.global_position.z < -1.0, "starts at grade %.2f" % grade)
		else:
			_check(speed < -0.5 and bus.road_state.clutch_wear > 0.0, "loaded rollback and clutch wear")
			await _hold(2 * HZ, 0, 1)
			result.held_mps = bus.signed_speed_mps()
			_check(absf(bus.signed_speed_mps()) < 0.05 and bus.powertrain.gear > 0, "brake holds rollback")
		grades.append(result)
	report.grades = grades

func _descent() -> void:
	# Coast into the test using gravity. A feedback controller maintains
	# 14 m/s using ONLY the service pedal, including once hot.
	await _start(400, -0.24, FULL)
	bus.set_controls(0, 0, 0)
	for i: int in range(20 * HZ):
		await _tick()
		if bus.signed_speed_mps() >= 14.0:
			break
	_check(bus.signed_speed_mps() >= 14.0, "gravity reaches brake test speed")
	var start := body.global_position
	var road := bus.config.physical.road
	var state := bus.road_state
	var rated_brake := bus.config.braking_mps2 * bus.config.empty_mass_kg / bus.mass_kg()
	var cold := state.brake_c
	var peak := cold
	var min_factor := 1.0
	var min_speed := INF
	var max_speed := 0.0
	var cold_pedal := 0.0
	var hot_pedal := 0.0
	var work_j := 0.0
	var fade_s := -1.0
	for tick: int in range(60 * HZ):
		var speed := bus.signed_speed_mps()
		var factor := state.brake_factor(road)
		var command := clampf((2.16 + 2.0 * (speed - 14.0)) / (rated_brake * factor), 0.0, 1.0)
		bus.set_controls(0, command, 0)
		await _tick()
		peak = maxf(peak, state.brake_c)
		min_factor = minf(min_factor, factor)
		if factor < 0.999 and fade_s < 0.0:
			fade_s = tick * DT
		min_speed = minf(min_speed, speed)
		max_speed = maxf(max_speed, speed)
		var average_speed := (speed + bus.signed_speed_mps()) * 0.5
		work_j += bus.powertrain.service_brake_mps2 * average_speed * bus.mass_kg() * DT
		if tick < 5 * HZ:
			cold_pedal += command / (5 * HZ)
		elif tick >= 55 * HZ:
			hot_pedal += command / (5 * HZ)
	_check(min_speed > 12.5 and max_speed < 15.5, "continuous loaded descent")
	_check(peak > road.brake_fade_start_c and min_factor < 0.6, "friction heat and fade")
	_check(hot_pedal > cold_pedal + 0.1, "hot brakes demand more pedal")
	report.descent = {"mass_kg": bus.mass_kg(), "grade": -0.24, "seconds": 60,
		"distance_m": start.distance_to(body.global_position), "min_mps": min_speed, "max_mps": max_speed,
		"cold_c": cold, "peak_c": peak, "fade_at_s": fade_s, "min_factor": min_factor, "friction_work_j": work_j,
		"mean_pedal_first_5s": cold_pedal, "mean_pedal_last_5s": hot_pedal}

func _reverse() -> void:
	await _start(0, 0)
	await _hold(2, 0, 0)
	var start := body.global_position
	var engagement_tick := -1
	var before := 0.0
	for tick: int in range(1, HZ + 1):
		await _hold(1, 0, 1)
		if bus.powertrain.gear == -1:
			engagement_tick = tick
			break
		before = bus.signed_speed_mps()
	_check(absf(before) < 0.02, "stationary before reverse")
	_check(engagement_tick == 22, "reverse engages after 0.35 s dwell")
	await _hold(5 * HZ, 0, 1)
	var speed := bus.signed_speed_mps() * 3.6
	_check(absf(speed + 12.0) < 0.15 and body.global_position.z > start.z, "reverse speed limit")
	report.reverse = {"speed_before_engagement_mps": before, "engagement_tick": engagement_tick,
		"signed_kmh": speed, "distance_m": body.global_position.z - start.z}

func _adhesion() -> void:
	await _start(0, 0)
	var samples := {}
	for row: Array in [["dry", Surface.ASPHALT, 0.0], ["wet", Surface.ASPHALT, 1.0],
			["dirt", Surface.DIRT, 0.0], ["gravel", Surface.GRAVEL, 0.0], ["ice", Surface.ICE, 0.0]]:
		bus.set_environment(row[2], Vector3.ZERO)
		bus.set_road_conditions(row[1], 0, Vector3.ZERO)
		await _hold(2, 0, 0)
		var grip: Vector2 = bus.get("_grip")
		samples[row[0]] = [grip.x, grip.y]
	_check(samples.dry[0] > samples.wet[0] and samples.wet[0] > samples.dirt[0]
			and samples.dirt[0] > samples.gravel[0] and samples.gravel[0] > samples.ice[0], "surface grip")
	bus.set_road_conditions(Surface.ASPHALT, 0.0, Vector3.ZERO)
	bus.set_controls(1, 0, 0)
	for tick: int in range(60 * HZ):
		await _tick()
		if bus.speed_kmh() >= 75.0:
			break
	bus.set_road_conditions(Surface.ASPHALT, 0.006, Vector3.ZERO)
	await _hold(3, 1, 0)
	var water: Vector2 = bus.get("_grip")
	_check(bus.speed_kmh() >= 74.5 and water.x < samples.wet[0] * 0.5, "aquaplaning")
	samples.aquaplaning = {"speed_kmh": bus.speed_kmh(), "water_m": 0.006, "grip": [water.x, water.y]}
	report.grip = samples

func _puncture() -> void:
	await _start(0, 0)
	var road := bus.config.physical.road
	var state := bus.road_state
	# Inject the tyre fault through the existing damage API before departure.
	_check(not state.puncture(road, 0, 6.9) and state.puncture(road, 0, 7.0), "puncture threshold")
	await _hold(6 * HZ, 1, 0)
	var speed := bus.signed_speed_mps() * 3.6
	_check(state.puncture_mask == 1 and absf(speed - road.puncture_max_kmh) < 0.15, "puncture limiter")
	report.puncture = {"initial_fault": "FL", "speed_kmh": speed, "mask": state.puncture_mask}

func _comfort() -> void:
	await _start(0, 0, FULL)
	discomfort_events = 0
	bus.set_controls(1, 0, 0)
	for tick: int in range(12 * HZ):
		await _tick()
		if bus.signed_speed_mps() >= 10.0:
			break
	var peak := 0.0
	bus.set_controls(0.3, 0, 1)
	for tick: int in range(90):
		await _tick()
		peak = maxf(peak, absf(bus.lateral_accel_mps2))
		if discomfort_events > 0:
			break
	_check(peak > bus.config.comfort_limit_mps2 and discomfort_events > 0 and bus.comfort_score < 100.0,
			"passenger discomfort at excessive lateral acceleration")
	_check(bus.cargo.count() == FULL and bus.road_state.rollover_side == 0.0, "passengers retained")
	report.comfort = {"peak_lateral_mps2": peak, "events": discomfort_events,
		"score": bus.comfort_score, "passengers": bus.cargo.count()}

func _run() -> void:
	Engine.max_fps = 0
	_check(Engine.physics_ticks_per_second == HZ, "60 Hz physics")
	_lane(0, 0)
	_lane(100, 0.22)
	_lane(200, 0.16)
	_lane(300, 0.18)
	_lane(400, -0.24)
	bus = BUS.instantiate()
	root.add_child(bus)
	body = bus.body as CharacterBody3D
	bus.passenger_discomfort.connect(func(_value: float) -> void: discomfort_events += 1)
	await _grades()
	await _descent()
	await _reverse()
	await _adhesion()
	await _puncture()
	await _comfort()
	_check(air_ticks == 0 and blocked_ticks == 0, "uninterrupted ground contact after settling")
	report.hz = HZ
	report.air_ticks = air_ticks
	report.blocked_ticks = blocked_ticks
	report.checks = checks
	report.failures = failures
	report.passed = failures.is_empty()
	var json := JSON.stringify(report, "\t")
	print("TILP LIMITS ", json)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if not file:
				push_error("Cannot write limits report")
				quit(1)
				return
			file.store_string(json)
	quit(0 if failures.is_empty() else 1)
