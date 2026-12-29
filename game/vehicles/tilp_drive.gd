extends "res://game/vehicles/arcade_drive.gd"
## Rear axle at ground level. Controls and telemetry use VehicleDrive in SI.
## Only this scene owns this solver. No map, route or autopilot dependencies.
const BusConfig = preload("res://game/vehicles/tilp_config.gd")
const CoachRig = preload("res://game/vehicles/tilp_visual.gd")
const Gearbox = preload("res://game/vehicles/tilp_powertrain.gd")
const WHEELS := ["FL", "FR", "RL", "RR"]
const DOWN := Vector3.DOWN
const SUPPORT_MASK := WorldLayers.ROAD | WorldLayers.TERRAIN | WorldLayers.PROPS
const CORNER_STEP_M := 0.035

@onready var _spec: BusConfig = config as BusConfig
@onready var _hull: CollisionShape3D = $Chassis/Collision
@onready var _box: MeshInstance3D = $Chassis/Visual/BodyVolume
@onready var _coach: CoachRig = $Chassis/Visual/Coach
@onready var _eyes: Camera3D = $Chassis/DriverCamera
var _outside: Camera3D
var _tyres: Array[CollisionShape3D] = []
var _hubs: Array[Node3D] = []
var _neutral := PackedVector3Array()
var _springs: Array[Vector2] = []
var _rest_box: Transform3D
var _rest_eyes: Transform3D
var _hull_query := PhysicsShapeQueryParameters3D.new()
var _probe := PhysicsRayQueryParameters3D.new()
var _bank: float
var _slip: float
var _kneel: float
var level_m: float
var _level_probe := PhysicsRayQueryParameters3D.new()
var _rack: float
var _roll: float
var _pitch: float
var _ground_basis := Basis.IDENTITY
var _last_ground := false
var _free_motion := Vector3.ZERO
var _sweep_tick := -1
var pavement_backfaces := 0
var snap_retries := 0
var snap_recovered := 0
var wheel_contacts: int = 0
var sweep_blocked: bool = false
var yaw_inertia_kg_m2: float = 0.0

func _ready() -> void:
	powertrain = Gearbox.new()
	super._ready()
	_rest_box = _hull.transform
	_rest_eyes = _eyes.transform
	_coach.bind(_chassis, _eyes)
	_hull_query.shape = _hull.shape
	_hull_query.exclude = [_chassis.get_rid()]
	_hull_query.collision_mask = WorldLayers.VEHICLE_MASK
	_probe.collision_mask = SUPPORT_MASK
	_level_probe.collision_mask = WorldLayers.ROAD
	for suffix: String in WHEELS:
		var tyre := _chassis.get_node("Tyre_" + suffix) as CollisionShape3D
		_tyres.append(tyre)
		_hubs.append(_chassis.get_node("Visual/wheel_" + suffix))
		_neutral.append(tyre.position)
		_springs.append(Vector2.ZERO)
	# Reserve a different render bit per test vehicle so the driver sees
	# oncoming buses as well as the road. No world layers are switched off.
	var layer := 1 << 19
	for sibling: Node in get_tree().get_nodes_in_group(&"tilp_volumes"):
		if (sibling as MeshInstance3D).layers == layer:
			layer >>= 1
	_box.add_to_group(&"tilp_volumes")
	_box.layers = layer
	_eyes.cull_mask = 0xfffff ^ layer
	_outside = get_viewport().get_camera_3d()
	if _outside == null or _outside == _eyes:
		_outside = $Chassis/ExteriorCamera
		_outside.make_current()

func set_doors(open: bool) -> bool:
	if open:
		if not super.set_doors(true):
			return false
		_coach.requested_open = true
		return true
	_coach.requested_open = false
	# Keep VehicleDrive locked until every panel has actually closed.
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	# Traffic instances can share the viewport. Only the player's session
	# (or the standalone coach's own camera) should receive keyboard commands.
	if _outside != $Chassis/ExteriorCamera and get_parent().get("vehicle") != self:
		return
	if event.keycode == KEY_B:
		set_doors(not _coach.requested_open)
	elif event.keycode == KEY_V:
		if _eyes.current:
			_outside.make_current()
		elif _outside.current:
			_eyes.make_current()
	else:
		return
	get_viewport().set_input_as_handled()

func reset_to(spawn: Transform3D) -> void:
	super.reset_to(spawn)
	_coach.reset()
	_last_ground = false
	_slope_reset()
	_roll = 0.0
	_pitch = 0.0
	_kneel = 0.0
	level_m = 0.0
	_slip = 0.0
	_rack = 0.0
	wheel_contacts = 0
	sweep_blocked = false
	_sweep_tick = -1
	pavement_backfaces = 0
	snap_retries = 0
	snap_recovered = 0
	_hull.transform = _rest_box
	_box.transform = _rest_box
	_eyes.transform = _rest_eyes
	for i: int in range(4):
		_springs[i] = Vector2.ZERO
		_tyres[i].position = _neutral[i]
		_tyres[i].rotation = Vector3(0, 0, PI / 2)
		_hubs[i].position = _neutral[i]
		_hubs[i].rotation = Vector3.ZERO
		_hubs[i].get_node("Spin").rotation = Vector3.ZERO

func _slope_reset() -> void:
	_ground_basis = _chassis.global_basis
	_bank = 0.0
	current_grade = 0.0

func steering_lock_rad() -> float:
	var t := clampf((absf(_speed) - config.steering_reference_mps) / (config.max_forward_kmh / MPS_TO_KMH - config.steering_reference_mps), 0.0, 1.0)
	var p := config.physical
	return atan(p.wheelbase_m / p.steering_radius_m()) * lerpf(1.0, config.high_speed_steering_factor, t)

func _loads(dt: float) -> void:
	var p := config.physical
	var shift := Vector3(-lateral_accel_mps2, 0, longitudinal_accel_mps2) * (p.cargo_shift_m / 9.81)
	_cargo_shift = _cargo_shift.lerp(shift.limit_length(p.cargo_shift_m), 1.0 - exp(-5.0 * dt))
	var slots := cargo.occupied_slots()
	centre_of_mass_m = VehicleDynamics.centre(p, config.empty_mass_kg, config.bunch_mass_kg, slots,
			_cargo_shift + Vector3.RIGHT * road_state.load_drift_m, config.load_positions_m)
	yaw_inertia_kg_m2 = _spec.yaw_inertia(slots, centre_of_mass_m)
	var air := road_state.gust(p.road, wind_mps, wind_gust_mps) - _chassis.velocity
	_air_accel = VehicleDynamics.aerodynamic_accel(p, _chassis.global_basis.inverse() * air, mass_kg())
	var wet := maxf(road_wetness, float(standing_water_m >= p.road.aquaplaning_depth_m))
	_grip = road_state.grip(p.road, p, last_surface, wet, standing_water_m, absf(_speed) * MPS_TO_KMH, tyre_pressure_bar, tyre_wear)

## Fit pitch and crossfall from the two axles. Do not feed chassis pitch back
## into the grade calculation or allow a single missing ray to invent a slope.
func _surface(dt: float) -> void:
	var space := _chassis.get_world_3d().direct_space_state
	var heights := Vector4.ZERO
	var sampled := 0
	wheel_contacts = 0
	for i: int in range(4):
		var contact := _chassis.to_global(_neutral[i] + DOWN * _neutral[i].y)
		_probe.from = contact + Vector3.UP * 1.25
		_probe.to = contact + DOWN * 1.35
		var hit := space.intersect_ray(_probe)
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		heights[i] = hit.position.y
		sampled |= 1 << i
		var gap: float = (_tyres[i].global_position - hit.position).dot(hit.normal) - _neutral[i].y
		if absf(gap) <= 0.035:
			wheel_contacts |= 1 << i
	var p := config.physical
	if sampled == 15:
		var run := p.wheelbase_m * _chassis.global_basis.z.slide(Vector3.UP).length()
		current_grade = (heights.x + heights.y - heights.z - heights.w) / (2.0 * maxf(run, 0.1))
		_bank = atan(0.5 * ((heights.y - heights.x) / _spec.front_track_m + (heights.w - heights.z) / _spec.rear_track_m))
		var tangent := -_chassis.global_basis.z.slide(Vector3.UP).normalized() + Vector3.UP * current_grade
		_ground_basis = Basis.looking_at(tangent.normalized()) * Basis(Vector3.BACK, _bank)
		# Axle articulation about the fitted plane, with pneumatic levelling.
		for i: int in range(4):
			var across: float = (heights[i] - heights[i ^ 1]) * 0.5
			var target: float = across - _neutral[i].x * sin(_bank)
			var travel := VehicleTerrain.wheel_travel(p, i, road_state.zone_damage[VehicleRoadState.Zone.UNDERBODY])
			var state := _springs[i]
			_springs[i] = VehicleTerrain.wheel_spring(p.road, state.x, state.y, target, travel / 1.632, dt)
	else:
		_ground_basis = _chassis.global_basis

func _steering_step(dt: float) -> float:
	var p := config.physical
	var lock := steering_lock_rad()
	var goal := _steering * lock if not doors_open and road_state.rollover_side == 0 else 0.0
	var gain := config.steering_response * p.yaw_inertia_kg_m2 / yaw_inertia_kg_m2
	var eased := lerpf(_rack, goal, 1.0 - exp(-gain * dt))
	_rack = move_toward(_rack, eased, deg_to_rad(config.steering_degrees_per_second) * dt)
	_wheel = clampf(_rack / lock, -1.0, 1.0)
	var request := _speed * tan(_rack) / p.wheelbase_m
	var lat_limit := minf(config.lateral_limit_mps2, _grip.y * 9.81) * lerpf(1.0, 0.78, _brake)
	var rate_limit := lat_limit / maxf(0.1, absf(_speed))
	tyre_demand_ratio = absf(request) / rate_limit
	tyre_applied_ratio = minf(1.0, tyre_demand_ratio)
	return clampf(request, -rate_limit, rate_limit)

func _wheels(dt: float, yaw_rate: float) -> void:
	for i: int in range(4):
		var x := _neutral[i].x
		var z := _neutral[i].z
		var angle := atan(-z * tan(_rack) / (config.physical.wheelbase_m - x * tan(_rack)))
		_tyres[i].position.y = _neutral[i].y + _springs[i].x
		_tyres[i].rotation = Vector3(0, -angle, PI / 2)
		_hubs[i].position = _tyres[i].position
		_hubs[i].rotation.y = -angle
		var travel := ((_speed - x * yaw_rate) * cos(angle) - z * yaw_rate * sin(angle)) * dt
		_hubs[i].get_node("Spin").rotate_x(-travel / _neutral[i].y)

func _suspension(dt: float) -> Transform3D:
	var p := config.physical
	var sprung := VehicleDynamics.suspension_target(p, centre_of_mass_m, longitudinal_accel_mps2, lateral_accel_mps2)
	var gain := 1.0 - exp(-config.suspension_rate * dt)
	_pitch = lerpf(_pitch, deg_to_rad(config.pitch_degrees) * clampf(sprung.x * 5.0, -1.0, 1.0), gain)
	_roll = lerpf(_roll, deg_to_rad(config.roll_degrees) * clampf(sprung.y * 4.0, -1.0, 1.0), gain)
	_kneel = lerpf(_kneel, config.kneeling_m if doors_open else 0.0, gain)
	var pivot := centre_of_mass_m
	var tilt := Basis(Vector3.BACK, _roll) * Basis(Vector3.RIGHT, _pitch)
	return Transform3D(tilt, pivot - tilt * pivot + DOWN * _kneel)

## Pneumatic ride-height compensation. The neutral body still has its exact
## 0.28 m design clearance. A bounded actuator extends the suspension (up
## to 0.12 m of the 0.18 m travel), never moves the axle/body root or disables
## a collision. Probe continuous road surface, not buildings, props or walls.
## This is an estimated low-speed levelling aid, not a factory measurement.
func _ride_height(pose: Transform3D, dt: float) -> float:
	var p := config.physical
	var limit := minf(p.front_travel_m, p.rear_travel_m) * (2.0 / 3.0)
	var goal := 0.0
	if _last_ground and not doors_open:
		var space := _chassis.get_world_3d().direct_space_state
		# Anticipate one second of slow manoeuvring, to let the air springs
		# extend at a finite rate before an approach/departure transition.
		var tangent := -pose.basis.z
		var horizon := clampf(absf(_speed), 0.5, 5.0) * signf(_speed)
		for ahead: float in [0.0, horizon * 0.5, horizon]:
			for z: float in [-6.09, -3.33, 0.0, 3.34, 6.09]:
				for x: float in [-1.25, 0.0, 1.25]:
					var floor_point := pose * Vector3(x, -1.545, z) + tangent * ahead
					_level_probe.from = floor_point + Vector3.UP * 0.65
					_level_probe.to = floor_point - Vector3.UP * 0.55
					var hit := space.intersect_ray(_level_probe)
					if not hit.is_empty() and hit.normal.y > 0.7:
						goal = maxf(goal, (hit.position.y - floor_point.y + 0.045) / maxf(pose.basis.y.y, 0.7))
	goal = clampf(goal, 0.0, limit)
	level_m = move_toward(level_m, goal, (0.30 if goal > level_m else 0.12) * dt)
	return level_m
## move_and_slide sweeps translation for all five shapes. Subdivide the
## angular part as well, including attitude changes at the two overhangs.
func _pose(yaw: float, dt: float) -> bool:
	var next := _ground_basis.rotated(Vector3.UP, -yaw).orthonormalized()
	var sprung := _suspension(dt)
	var neutral := Transform3D(next, _chassis.global_position) * sprung * _rest_box
	sprung.origin.y += _ride_height(neutral, dt)
	var target := sprung * _rest_box
	var before := _hull.global_transform
	var after := Transform3D(next, _chassis.global_position) * target
	var turn := before.basis.get_rotation_quaternion().angle_to(after.basis.get_rotation_quaternion())
	var steps := maxi(1, ceili((before.origin.distance_to(after.origin) + turn * 6.5) / CORNER_STEP_M))
	for j: int in range(1, steps + 1):
		_hull_query.transform = before.interpolate_with(after, float(j) / steps)
		var contacts := _chassis.get_world_3d().direct_space_state.intersect_shape(_hull_query, 1)
		if not contacts.is_empty():
			_sound_contact_id = contacts[0].collider_id
			_sound_contact_point = Vector3(0, _spec.height_m * 0.5, -8.84 if _speed >= 0 else 3.34)
			_sound_contact_normal = Vector3.BACK * signf(_speed)
			_sound_contact_tangent = 0.0
			return false
	_chassis.global_basis = next
	_hull.transform = target
	_box.transform = target
	_coach.transform = sprung
	_eyes.transform = sprung * _rest_eyes
	return true

func _is_pavement_backface() -> bool:
	if not _chassis.is_on_floor() or _chassis.is_on_wall() or not _step_collider is CollisionObject3D:
		return false
	if not (_step_collider.collision_layer & WorldLayers.ROAD) or _sound_contact_normal.y > -0.97:
		return false
	for tyre: CollisionShape3D in _tyres:
		var offset := _sound_contact_point - tyre.position
		if absf(offset.y + 0.5 * _spec.tyre_diameter_m) < 0.05 and offset.slide(Vector3.UP).length() < 0.28:
			return true
	return false

func _impact(speed: float) -> void:
	var road := config.physical.road
	var damage := maxf(0.0, speed - config.damage_threshold_mps) * config.damage_percent_per_mps
	var point := _sound_contact_point
	var zone := VehicleRoadState.zone(point - _rest_box.origin * Vector3(0, 0, 1), _sound_contact_normal, config.physical.clearance_m)
	road_state.record_damage(road, zone, damage)
	_record_impact(speed)
	if point.y < config.physical.clearance_m:
		road_state.puncture(road, int(point.x >= 0) + (2 if point.z > config.physical.axle_midpoint_z_m else 0), speed)
	contact_observed.emit(speed)
	contact_sound_observed.emit(_sound_contact_id, point, _sound_contact_normal, speed, _sound_contact_tangent)

## Two kinematic bodies may see each other's *previous* transform within
## the same physics tick. Sweep relative motion, then apply only our share
## of the safe time of travel. The normal slide solver still runs afterwards.
func _traffic_sweep(dt: float) -> float:
	var motion := _chassis.velocity * dt
	_free_motion = motion
	_sweep_tick = Engine.get_physics_frames()
	if motion.is_zero_approx():
		return 0.0
	var space := _chassis.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = WorldLayers.VEHICLES
	query.exclude = [_chassis.get_rid()]
	query.transform = _hull.global_transform
	query.shape = _hull.shape
	query.margin = 0.006
	query.motion = motion.normalized() * (motion.length() + 65.0 * dt)
	var ahead := space.cast_motion(query)
	if ahead[0] >= 1.0:
		return 0.0
	var probe := query.motion.normalized() * (query.motion.length() * ahead[1] + 0.005)
	query.transform = _hull.global_transform.translated(probe)
	query.motion = Vector3.ZERO
	var contacts := space.intersect_shape(query, 1)
	if contacts.is_empty():
		return 0.0
	var other := contacts[0].collider as CharacterBody3D
	var other_motion := other.get_real_velocity() * dt if other != null else Vector3.ZERO
	if other != null and other.get_parent().get_script() == get_script():
		var peer := other.get_parent()
		if peer.get("_sweep_tick") == _sweep_tick:
			other_motion = peer.get("_free_motion")
	query.transform = _hull.global_transform
	query.motion = motion - other_motion
	var interval := space.cast_motion(query)
	if interval[0] >= 1.0:
		return 0.0
	var speed := absf(_speed)
	_chassis.velocity *= interval[0]
	_sound_contact_id = contacts[0].collider_id
	_sound_contact_point = Vector3(0, _spec.height_m * 0.5, -8.84 if _speed >= 0 else 3.34)
	_sound_contact_normal = Vector3.BACK * signf(_speed)
	_sound_contact_tangent = 0.0
	return speed

## Probe from the leading axle on each side, in the local road plane.
func _curb_ahead(motion: Vector3) -> Dictionary:
	if motion.length_squared() < 0.000001:
		return {}
	var travel := motion.normalized()
	var normal := _chassis.global_basis.y
	var space := _chassis.get_world_3d().direct_space_state
	_curb_probe.collision_mask = SUPPORT_MASK
	_level_probe.collision_mask = WorldLayers.ROAD
	for i: int in range(2):
		var tyre := _tyres[i if _speed >= 0 else i + 2]
		var point := tyre.global_position - normal * _neutral[i].y
		_curb_probe.from = point + normal * 0.035
		_curb_probe.to = _curb_probe.from + travel * (config.physical.rolling_radius_m + motion.length())
		var hit := space.intersect_ray(_curb_probe)
		if hit.is_empty() or not VehicleTerrain.is_step(hit.collider):
			continue
		var lip: Vector3 = hit.position + travel * 0.07
		_curb_probe.from = lip + normal * 0.8
		_curb_probe.to = lip - normal * 0.15
		var top := space.intersect_ray(_curb_probe)
		if not top.is_empty() and top.collider == hit.collider:
			return {"id": hit.collider_id, "height": (top.position - point).dot(normal)}
	return {}

func _curb_stop(motion: Vector3) -> bool:
	var step := _curb_ahead(motion)
	if step.is_empty():
		_curb_contact_id = 0
		return false
	var road := config.physical.road
	var excess := absf(_speed) - road.curb_safe_kmh / MPS_TO_KMH
	var blocked: bool = step.height > road.curb_height_m + 0.003 or excess > 0.0
	if _curb_contact_id != step.id:
		_curb_contact_id = step.id
		if blocked:
			var shock := maxf(0.0, excess * 4.0)
			road_state.record_damage(road, VehicleRoadState.Zone.UNDERBODY, shock)
			_apply_damage(shock)
			road_state.puncture(road, int(_wheel > 0), absf(_speed))
		else:
			curb_steps += 1
			last_curb_rise_m = step.height
	return blocked

func _physics_process(delta: float) -> void:
	var grounded := _last_ground and _chassis.is_on_floor()
	var p := config.physical
	var previous := _speed
	_surface(delta)
	if grounded:
		last_surface = _ground_surface() if surface_override == VehicleRoadProfile.Surface.AUTO else surface_override
	_loads(delta)
	_speed = powertrain.step(self, _speed, _grip.x, _air_accel.z, delta, grounded)
	var rate := _steering_step(delta) if grounded else 0.0
	_crest_tick = (_crest_tick + 1) % 6
	if grounded and _crest_tick == 0:
		_crest_blocked = VehicleTerrain.crest_under_body(_chassis, p, p.road, _speed < 0)
	if _crest_blocked:
		_speed = move_toward(_speed, clampf(_speed, -p.road.curb_safe_kmh / 3.6, p.road.curb_safe_kmh / 3.6), config.braking_mps2 * delta)
	sweep_blocked = not _pose(rate * delta, delta)
	if _coach.advance(delta, _wheel) and doors_open:
		# Discard the interlock's synthetic full-brake input. Otherwise a
		# caller that stops polling could select reverse after the dwell.
		_throttle = 0.0
		_brake = 0.0
		_steering = 0.0
		super.set_doors(false)
	var impact := 0.0
	if sweep_blocked:
		impact = absf(_speed)
		_speed = 0.0
		rate = 0.0
	var forward := -_chassis.global_basis.z
	if grounded:
		_slip *= exp(-config.grip_per_second * _grip.y * config.empty_mass_kg / mass_kg() * delta)
		if absf(_speed) > 0.3:
			_slip += _air_accel.x * delta
		# Midpoint of the rear axle's arc. Do not retain the old heading
		# as lateral slip, which would move the pivot away from that axle.
		var tangent := forward.rotated(Vector3.UP, rate * delta * 0.5)
		_chassis.velocity = tangent * _speed + _chassis.global_basis.x * _slip
		if _curb_stop(_chassis.velocity * delta):
			_speed = 0.0
			_chassis.velocity = Vector3.ZERO
	else:
		_chassis.velocity.y = maxf(-MAX_GRAVITY_FALL_MPS, _chassis.velocity.y - config.gravity_mps2 * delta)
	_wheels(delta, rate)
	if not sweep_blocked and grounded:
		impact = _traffic_sweep(delta)
	var intended := _chassis.velocity
	_chassis.move_and_slide()
	if grounded and not _chassis.is_on_floor():
		_chassis.apply_floor_snap()
		# Across pitched triangle seams a world-vertical cast can miss the
		# tyre contact. Retry along the measured road normal for at most
		# 2.5 cm, only after full support, never at a wall or in free fall.
		if not _chassis.is_on_floor() and wheel_contacts == 15 and not _chassis.is_on_wall():
			snap_retries += 1
			var up := _chassis.up_direction
			var reach := _chassis.floor_snap_length
			_chassis.up_direction = _ground_basis.y.normalized()
			_chassis.floor_snap_length = minf(reach, 0.025)
			_chassis.apply_floor_snap()
			if not _chassis.is_on_floor():
				# At the edge of the 1 mm recovery margin a tyre on a
				# pitched face may be neither separated nor penetrating
				# within solver precision. Query again with 2 mm more
				# recovery clearance, never changing the moving hull.
				var margin := _chassis.safe_margin
				_chassis.safe_margin = margin + 0.002
				_chassis.apply_floor_snap()
				_chassis.safe_margin = margin
			_chassis.up_direction = up
			_chassis.floor_snap_length = reach
			snap_recovered += int(_chassis.is_on_floor())
	_last_ground = _chassis.is_on_floor()
	if not sweep_blocked and impact == 0.0:
		impact = _blocking_speed(intended)
		# Jolt can return a downward-facing second triangle at a paved
		# seam under a tyre. Movement has already been resolved. Never
		# turn this into a wall strike or discard an actual side contact.
		if impact > 0.0 and _is_pavement_backface():
			pavement_backfaces += 1
			impact = 0.0
	if impact > 0.0:
		if not _touching_wall and impact > CONTACT_EPSILON_MPS:
			_impact(impact)
		_speed = 0.0
		_slip = 0.0
	_touching_wall = impact > 0.0
	var actual := _chassis.get_real_velocity()
	tyre_sound_grounded = grounded and _last_ground and not _touching_wall
	tyre_local_velocity = _chassis.global_basis.inverse() * actual
	longitudinal_accel_mps2 = clampf((_speed - previous) / delta, -14.0, 14.0)
	lateral_accel_mps2 = _speed * rate
	advance_comfort(delta)
	if grounded:
		var old_roll := road_state.rollover_side
		road_state.advance_load(p.road, delta, lateral_accel_mps2, rad_to_deg(_bank), centre_of_mass_m.y, cargo.count() > 0, p.empty_centre_m.y)
		if old_roll == 0 and road_state.rollover_side != 0:
			road_state.record_damage(p.road, VehicleRoadState.Zone.UNDERBODY, 25.0)
			_apply_damage(25.0)
		tyre_wear = minf(1.0, tyre_wear + actual.length() * delta / 1000.0 * p.wear_per_km * maxf(1.0, tyre_demand_ratio))
	_publish_speed(absf(actual.dot(forward)))
	_coach.instruments(speed_kmh(), powertrain.rpm)
