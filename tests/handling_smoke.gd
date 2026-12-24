extends SceneTree
## Fixed inputs, actual chassis, a flat braking lane and a thin barrier.
## Run with --fixed-fps 30/60/120. Physics stays on the project clock.
const AudioObserver = preload("res://game/audio/vehicle_audio.gd")
var audio: Node3D
var sound_contacts: Array[Dictionary] = []
var truck: VehicleDrive
var chassis: CharacterBody3D
var sprung: Node3D
var failures: int = 0
var checks: int = 0
var losses: Array[int] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _obstacle(at: Vector3, size: Vector3, layer: int) -> void:
	var surface := StaticBody3D.new()
	surface.position = at
	surface.collision_layer = layer
	var box := BoxShape3D.new()
	box.size = size
	var collider := CollisionShape3D.new()
	collider.shape = box
	surface.add_child(collider)
	root.add_child(surface)

func _drive(seconds: float, throttle: float, brake: float, steering: float = 0.0) -> void:
	truck.set_controls(throttle, brake, steering)
	for i: int in range(roundi(seconds * Engine.physics_ticks_per_second)):
		await physics_frame

func _reset(at: Vector3 = Vector3.ZERO) -> void:
	truck.reset_to(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.08))
	losses.clear()
	sound_contacts.clear()
	await _drive(0.35, 0.0, 0.0)

func _loose_count() -> int:
	var total: int = 0
	for child: Node in truck.get_children():
		if child is RigidBody3D and not child.is_queued_for_deletion():
			total += 1
			_check(child.collision_layer == 0 and child.collision_mask == WorldLayers.STATIC_MASK, "Loose cargo must not collide with vehicles or the camera")
	return total

func _run() -> void:
	_obstacle(Vector3(0, -0.5, 0), Vector3(500, 1, 500), WorldLayers.ROAD)
	_obstacle(Vector3(-60, 1.5, -55), Vector3(14, 3, 0.10), WorldLayers.PROPS)
	truck = preload("res://game/vehicles/white_truck.tscn").instantiate()
	root.add_child(truck)
	chassis = truck.body as CharacterBody3D
	sprung = chassis.get_node("Visual/Suspension")
	audio = AudioObserver.new()
	audio.configure(truck)
	chassis.add_child(audio)
	truck.contact_sound_observed.connect(func(id: int, point: Vector3, normal: Vector3, speed: float, tangent: float) -> void:
		sound_contacts.append({"id": id, "point": point, "normal": normal, "speed": speed, "tangent": tangent}))
	truck.cargo.lost.connect(func(slot: int, _side: float) -> void: losses.append(slot))
	await _reset()
	var stop_lamp: StandardMaterial3D = sprung.get_node("BrakeLamps").material_override
	var reverse_lamp: StandardMaterial3D = sprung.get_node("ReverseLamps").material_override
	var wheel: Node3D = chassis.get_node("Visual/FrontLeft/Wheel")
	var full: float = truck.mass_kg()
	_check(truck.cargo.count() == 6 and full > truck.config.empty_mass_kg, "Six bunches have physical mass")
	await _drive(2.0, 1, 0)
	_check(absf(wheel.rotation.x) > 0.03 and stop_lamp.emission_energy_multiplier == 0.0, "Wheel turns with travel and brake lamps stay off")
	var two_seconds: float = truck.signed_speed_mps()
	_check(sprung.rotation.x > 0.003, "Acceleration transfers load rearwards")
	await _drive(3.0, 1, 0)
	_check(absf(truck.speed_kmh() - truck.config.max_forward_kmh) < 0.2, "Top speed")
	_check(not audio.get("_dynamics").sliding, "no tyre sound on full-speed straight")
	var start: float = chassis.position.z
	truck.set_controls(0, 1, 0)
	for i: int in range(3 * Engine.physics_ticks_per_second):
		await physics_frame
		if truck.signed_speed_mps() <= 0.01:
			break
	var braking: float = start - chassis.position.z
	_check(braking > 14.5 and braking < 16.3, "Full load braking distance from 61 km/h")
	_check(stop_lamp.emission_energy_multiplier > 0.0 and reverse_lamp.emission_energy_multiplier == 0.0, "Only the brake lamps light up while stopping")
	_check(sprung.rotation.x < -0.005, "Brake dive")
	await _drive(0.10, 0, 1)
	_check(absf(truck.signed_speed_mps()) < 0.01, "Brake to a stop before reverse")
	await _drive(2.5, 0, 1)
	_check(absf(truck.signed_speed_mps() * 3.6 + truck.config.max_reverse_kmh) < 0.12, "Reverse speed is bounded")
	_check(stop_lamp.emission_energy_multiplier == 0.0 and reverse_lamp.emission_energy_multiplier > 0.0, "The reverse lamps follow signed motion")
	_check(losses.is_empty(), "A normal stop or reverse should keep all fruit")

	await _reset()
	await _drive(5.0, 1, 0)
	await _drive(0.3, 1, 0, 1)
	_check(wheel.get_parent().rotation.y < -0.25 and absf(chassis.get_node("Visual/RearLeft").rotation.y) < 0.01, "Only front wheels steer")
	_check(losses.is_empty(), "A short correction is safe")
	_check(sprung.rotation.z > 0.009 and chassis.is_on_floor(), "Body lean is visual only")
	var yaw: float = chassis.rotation.y
	await _drive(0.6, 1, 0, 1)
	var rate: float = absf(angle_difference(yaw, chassis.rotation.y)) / 0.6
	_check(audio.get("_dynamics").sliding and audio.get("_dynamics").slip_volume > 0.0, "real saturated corner produces skid sound telemetry")
	_check(rate > 0.45 and rate < 0.60, "Loaded turn saturates below unrestricted yaw at speed")
	_check(losses == [4] and truck.cargo.count() == 5, "Right turn releases the outer rear bunch first")
	_check(not sprung.get_node("Bunch4").visible and _loose_count() == 1, "The released fruit leaves the bed")
	_check(is_equal_approx(full - truck.mass_kg(), truck.config.bunch_mass_kg), "Mass tracks actual cargo")
	await _drive(0.8, 1, 0, 1)
	_check(losses.size() == 1, "Restraint cooldown")
	await _drive(11.0, 1, 0, 1)
	_check(losses.size() == 6 and truck.cargo.count() == 0 and _loose_count() <= 3, "No duplicate losses or unbounded bodies")
	await _drive(7.0, 0, 1)
	_check(_loose_count() == 0 and chassis.is_on_floor(), "Loose bodies expire, truck stays planted")

	await _reset(Vector3(-60, 0, -51))
	await _drive(2.0, 1, 0)
	_check(losses.is_empty(), "Low-speed bump is harmless")
	_check(is_equal_approx(truck.condition_percent(), 100.0), "Low-speed bump does not damage the chassis")
	await _reset(Vector3(-60, 0, 0))
	await _drive(6.5, 1, 0)
	var shape: ConvexPolygonShape3D = (chassis.get_node("Collision") as CollisionShape3D).shape
	var nose_z: float = INF
	for point: Vector3 in shape.points:
		nose_z = minf(nose_z, chassis.to_global(point).z)
	# Compare the actual front of the collider to the near face of the wall.
	# Centre position depends on the vehicle's length; contact tolerance does not.
	_check(absf(nose_z - (-54.95)) < 0.12 and chassis.is_on_floor(), "Thin barrier holds without launching the truck")
	_check(losses.size() == 1 and _loose_count() == 1, "Single high-speed impact, even while pushing against a wall")
	_check(sound_contacts.size() == 1 and sound_contacts[0].speed >= 6.0 and sound_contacts[0].point.z < -1.15, "discrete frontal contact has location and intensity")
	var damaged: float = truck.condition_percent()
	_check(damaged < 100.0 and damaged > 0.0 and truck.engine_condition_factor() < 1.0, "A real high-speed impact damages the chassis and reduces engine power")
	await _drive(1.0, 1, 0)
	_check(is_equal_approx(truck.condition_percent(), damaged), "Sustained wall contact cannot repeatedly damage the chassis")
	await _reset()
	_check(_loose_count() == 0 and truck.cargo.count() == 6 and truck.speed_kmh() == 0.0, "Reset clears debris, speed and cooldown")
	_check(is_equal_approx(truck.condition_percent(), 100.0) and is_equal_approx(truck.engine_condition_factor(), 1.0), "Reset restores condition and power")
	for i: int in range(6):
		_check(sprung.get_node("Bunch%d" % i).visible, "Reset restores each visual slot")

	# Isolate mass from road and input differences by using the same spawn.
	for i: int in range(6):
		truck.cargo.advance(2.0, truck.config, 0.0, 12.0)
	await _drive(2.0, 1, 0)
	var empty_speed: float = truck.signed_speed_mps()
	_check(empty_speed > two_seconds + 0.75, "The unloaded vehicle accelerates faster")
	await _drive(3.0, 1, 0)
	start = chassis.position.z
	await _drive(1.7, 0, 1)
	var empty_braking: float = start - chassis.position.z
	_check(empty_braking < braking - 1.0, "The unloaded vehicle stops sooner")
	print("Handling %d/%d, %.0f Hz physics, loaded/empty at 2s %.2f/%.2f m/s, braking %.2f/%.2f m, loaded yaw %.3f rad/s" % [checks-failures, checks, Engine.physics_ticks_per_second, two_seconds, empty_speed, braking, empty_braking, rate])
	quit(0 if failures == 0 else 1)
