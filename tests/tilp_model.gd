extends SceneTree
## --headless --path . --fixed-fps 60 --script res://tests/tilp_model.gd -- --report=PATH
## Inspect the imported scene in the game and exercise the real drive on level ground.
const BUS := "res://game/vehicles/bus_tilp_1a1.tscn"
const HZ := 60
const DOORS := ["F", "M1", "M2"]
const HUBS := ["FL", "FR", "RL", "RR"]
var bus: VehicleDrive
var body: CharacterBody3D
var coach: Node3D
var parts := {}
var leaves: Array[CollisionShape3D] = []
var rest: Array[Basis] = []
var failures := PackedStringArray()
var checks := 0
var source_seats: Array[Transform3D] = []
var report := {"vehicle":BUS, "hz":HZ, "geometry":{}, "materials":{}, "lod_end_m":{},
		"hubs":{}, "doors":{}, "drive":{}}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)
		push_error(what)

func _finish() -> void:
	report.checks = checks
	report.failures = failures
	report.passed = failures.is_empty()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if file == null:
				push_error("Cannot write TILP model report")
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t", true, true))
			file.close()
	print("TILP MODEL ", JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func _xyz(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func _wait(ticks: int) -> void:
	for i: int in range(ticks):
		await physics_frame

func _run() -> void:
	_check(Engine.physics_ticks_per_second == HZ, "60 Hz physics")
	var road := StaticBody3D.new()
	road.collision_layer = WorldLayers.ROAD
	var pavement := BoxShape3D.new()
	pavement.size = Vector3(80, 1, 200)
	var surface := CollisionShape3D.new()
	surface.shape = pavement
	surface.position.y = -0.5
	road.add_child(surface)
	root.add_child(road)
	var packed := load(BUS) as PackedScene
	_check(packed != null, "TILP scene loads")
	if packed != null:
		bus = packed.instantiate() as VehicleDrive
		var source := bus.get_node("Chassis/Visual/Coach/Model")
		for seat: Node3D in source.find_children("BusSeat_*","MeshInstance3D",true,false):
			source_seats.append(seat.transform)
		root.add_child(bus)
		body = bus.body as CharacterBody3D
		bus.reset_to(Transform3D(Basis.IDENTITY, Vector3.UP * 0.05))
		await _wait(30)
		_check(body.is_on_floor() and int(bus.get("wheel_contacts")) == 15, "four supported wheels")
		coach = body.get_node_or_null("Visual/Coach") as Node3D
		_check(coach != null and coach.is_visible_in_tree() and coach.get_child_count() > 0, "visible Coach")
		if coach != null:
			_geometry()
			if leaves.size() == 3 and rest.size() == 3:
				await _doors()
			if parts.has("BusSteering") and report.hubs.size() == 4:
				await _drive()
	_finish()

func _geometry() -> void:
	var hull := body.get_node("Collision") as CollisionShape3D
	_check(not hull.disabled and hull.shape is BoxShape3D and
			(hull.shape as BoxShape3D).size.is_equal_approx(Vector3(2.55,3.09,12.18)), "full metric hull")
	_check(not (body.get_node("Visual/BodyVolume") as MeshInstance3D).is_visible_in_tree(), "block hidden")
	for key: String in ["BusShell","BusWindshield","BusGlassLeft","BusGlassRight","BusRearWindow","BusPartitions",
			"BusSpeedometer","BusRevCounter","BusSteering","BusCameraFeed","BusCockpit","BusChassis","BusSaloon","BusPassengerAccess",
			"BusDoor_F","BusDoor_M1","BusDoor_M2"]:
		var part := coach.find_child(key,true,false) as MeshInstance3D
		_check(part != null and part.mesh is ArrayMesh and part.is_visible_in_tree(), key + " imported and visible")
		if part == null or part.mesh == null:
			continue
		parts[key] = part
		var count := part.mesh.get_surface_count()
		var triangles := int(part.mesh.get_faces().size() / 3.0)
		_check(count > 0 and triangles > 0, key + " nonempty geometry")
		report.geometry[key] = {"surfaces":count,"triangles":triangles}
		var glass := key in ["BusWindshield","BusGlassLeft","BusGlassRight","BusRearWindow","BusPartitions"]
		var palette := []
		for i: int in range(count):
			var mat := part.get_active_material(i)
			_check(mat != null,key + " assigned material %d" % i)
			if mat is BaseMaterial3D:
				var alpha: float = mat.albedo_color.a
				palette.append({"name":mat.resource_name,"alpha":alpha})
				if glass:
					_check(alpha > 0 and alpha < 1 and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
							and mat.cull_mode == BaseMaterial3D.CULL_DISABLED,key + " two-sided transparent glazing")
			elif glass:
				_check(false,key + " inspectable glass material")
		report.materials[key] = palette
	if parts.has("BusShell"):
		var shell := parts.BusShell as MeshInstance3D
		# The shell includes the mirrors. The 2.55 m width applies to the main body.
		var box := (body.global_transform.affine_inverse() * shell.global_transform) * shell.get_aabb()
		report.shell_with_mirrors_m = {"min":_xyz(box.position),"max":_xyz(box.end),"size":_xyz(box.size)}
		_check(absf(box.position.y-.28)<.005 and absf(box.end.y-3.37)<.005 and
				absf(box.position.z+8.84)<.005 and absf(box.end.z-3.34)<.005, "GLB datum and envelope")
	for i: int in range(DOORS.size()):
		var key := "BusDoor_" + str(DOORS[i])
		var leaf := body.get_node_or_null("Leaf_" + str(DOORS[i])) as CollisionShape3D
		_check(leaf != null and leaf.shape != null and leaf.disabled, key + " collision disabled at rest")
		if leaf != null and parts.has(key):
			leaves.append(leaf)
			rest.append((parts[key] as Node3D).basis)
	_seats()
	for key: String in ["BusCockpit","BusChassis","BusSeats"]:
		var geom := body.find_child(key,true,false) as GeometryInstance3D
		_check(geom != null and geom.visibility_range_end > 0,key + " range culling")
		if geom != null:
			report.lod_end_m[key] = geom.visibility_range_end
	for i: int in range(HUBS.size()):
		var suffix: String = HUBS[i]
		var hub := body.get_node("Visual/wheel_" + suffix) as Node3D
		var axle := hub.get_node_or_null("Spin/BusAxle_" + suffix) as MeshInstance3D
		var tyre := body.get_node("Tyre_" + suffix) as CollisionShape3D
		_check(not (hub.get_node("Spin/Tyre") as MeshInstance3D).is_visible_in_tree(), suffix + " proxy hidden")
		_check(axle != null and axle.is_visible_in_tree() and axle.mesh is ArrayMesh, suffix + " detailed wheel")
		if axle == null or axle.mesh == null:
			continue
		var x := (1.04 if i < 2 else .93) * (-1.0 if i%2 == 0 else 1.0)
		var target := Vector3(x,.52175,-6.08 if i < 2 else 0.0)
		var pivot := body.to_local(axle.global_position)
		var size := axle.get_aabb().size
		_check(target.distance_to(pivot)<.001 and tyre.position.distance_to(pivot)<.001, suffix + " axle pivot")
		_check(absf(size.y-1.0435)<.002 and absf(size.z-1.0435)<.002 and
				(size.x < .40 if i < 2 else size.x > .60), suffix + " single/dual rolling envelope")
		report.hubs[suffix] = {"pivot_m":_xyz(pivot),"size_m":_xyz(size)}

func _seats() -> void:
	var seats := body.find_child("BusSeats",true,false) as MultiMeshInstance3D
	_check(seats != null and seats.is_visible_in_tree() and seats.multimesh != null, "seat MultiMesh")
	if seats == null or seats.multimesh == null:
		return
	var mm := seats.multimesh
	# The dummy renderer returns identity for every GPU instance. Inspect
	# all linked source transforms there, and read back and compare the
	# actual GPU buffer too when a display renderer is available.
	var gpu := DisplayServer.get_name() != "headless"
	var verified := 0
	var locations := {}
	_check(source_seats.size() == 51, "51 linked seat nodes in the packed scene")
	for i: int in range(mini(mm.instance_count,source_seats.size())):
		var t := mm.get_instance_transform(i) if gpu else source_seats[i]
		if gpu and t.is_equal_approx(source_seats[i]):
			verified += 1
		if t.is_finite() and t.basis.determinant() > 0:
			locations[Vector3i((t.origin*1000).round())] = true
	var visible := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	report.seats = {"instances":mm.instance_count,"visible":visible,"distinct":locations.size(),
		"gpu_readback":gpu,"matched_gpu_transforms":verified}
	if gpu:
		_check(verified == 51, "51 MultiMesh transforms match the original GLB")
	_check(mm.mesh != null and mm.instance_count == 51 and visible == 51 and locations.size() == 51,
			"51 different passenger positions")

func _angles() -> Array[float]:
	var angles: Array[float] = []
	for i: int in range(3):
		var door := parts["BusDoor_" + str(DOORS[i])] as Node3D
		angles.append(rad_to_deg(rest[i].x.signed_angle_to(door.basis.x,Vector3.UP)))
	return angles

func _probe_leaves() -> void:
	var space := body.get_world_3d().direct_space_state
	var hits := {}
	for i: int in range(3):
		var door := parts["BusDoor_" + str(DOORS[i])] as MeshInstance3D
		var p := door.to_global(door.get_aabb().get_center())
		var across := door.global_basis.x.normalized() * .18
		var ray := PhysicsRayQueryParameters3D.create(p-across,p+across,WorldLayers.VEHICLES)
		var hit := space.intersect_ray(ray)
		var owner: Object = null
		if not hit.is_empty() and hit.collider == body:
			owner = body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
		hits[DOORS[i]] = owner == leaves[i]
		_check(not leaves[i].disabled and owner == leaves[i], "physical hit on " + str(leaves[i].name))
	report.doors.ray_hits = hits

func _doors() -> void:
	var start := body.global_position
	var rest_height := coach.position.y
	var drift := 0.0
	_check(bus.set_doors(true) and bus.doors_open, "open when parked")
	for opening: bool in [true,false]:
		if not opening:
			_check(bus.set_doors(false) and bus.doors_open, "interlock retained at close request")
		var trace := []
		var premature := 0
		var intermediate := 0
		var done := 0
		for tick: int in range(1,79):
			# Try to accelerate throughout travel. An unlocked controller would move.
			bus.set_controls(1.0 if bus.doors_open else 0.0,0.0,0.0)
			await physics_frame
			var angles := _angles()
			var extent := absf(angles[0])
			if tick in [1,20,40,60,78]:
				trace.append({"tick":tick,"angle_deg":angles,"locked":bus.doors_open})
			if extent > 1.0 and extent < 85.0:
				intermediate += 1
			if done == 0 and (extent > 85.99 if opening else extent < .01):
				done = tick
			if not bus.doors_open and (opening or extent > .01):
				premature += 1
			drift = maxf(drift,(body.global_position-start).slide(Vector3.UP).length())
		var phase := "opening" if opening else "closing"
		report.doors[phase] = {"trace":trace,"endpoint_tick":done,"intermediate_ticks":intermediate,
				"premature_unlock_ticks":premature}
		_check(done > 0 and intermediate > 1 and premature == 0, phase + " progressive with interlock")
		var final_angles := _angles()
		for i: int in range(3):
			var expected := (-86.0 if i < 2 else 86.0) if opening else 0.0
			_check(absf(final_angles[i]-expected)<.1,phase + " angle " + str(DOORS[i]))
		# Allow one solver step for floating-point residue in 78 * (dt / 1.3).
		if not opening and bus.doors_open:
			bus.set_controls(0,0,0)
			await physics_frame
			report.doors.extra_close_tick = true
		_check(bus.doors_open == opening, phase + " completed")
		if opening:
			report.doors.kneel_m = rest_height - coach.position.y
			_check(absf(report.doors.kneel_m - bus.config.kneeling_m)<.002,"kneeling height")
			_probe_leaves()
		else:
			for leaf: CollisionShape3D in leaves:
				_check(leaf.disabled,str(leaf.name) + " stowed")
	report.doors.max_drift_m = drift
	_check(drift < .01 and bus.speed_kmh()<.3, "held stationary during door cycle")
	# No further inputs after the forced interlock brake. A stale brake
	# would become a reverse request 0.35 seconds after latching.
	await _wait(120)
	report.doors.unattended_kmh = bus.speed_kmh()
	_check(bus.powertrain.gear > 0 and bus.speed_kmh() < .1 and
			body.global_position.distance_to(start) < .01, "no unattended reverse after closing")
	await _obstruction()
	bus.set_doors(false)
	await _wait(32)
	_check(absf(_angles()[0]) > 1.0, "reset starts with moving leaves")
	bus.reset_to(Transform3D(Basis.IDENTITY,Vector3.UP*.05))
	await _wait(30)
	_check(not bus.doors_open, "reset clears interlock")
	var reset_angles := _angles()
	report.doors.reset_angles_deg = reset_angles
	for i: int in range(3):
		_check(absf(reset_angles[i])<.01 and leaves[i].disabled, "reset " + str(DOORS[i]))

func _obstruction() -> void:
	# Bollard outside the fixed envelope, directly in the front leaf's arc.
	var post := StaticBody3D.new()
	post.collision_layer = WorldLayers.PROPS
	post.position = body.to_global(Vector3(1.74,1.3,-8.04))
	var box := BoxShape3D.new()
	box.size = Vector3(.12,1.40,.12)
	var collider := CollisionShape3D.new()
	collider.shape = box
	post.add_child(collider)
	root.add_child(post)
	await _wait(2)
	bus.set_doors(true)
	await _wait(80)
	var blocked := absf(_angles()[0])
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = leaves[0].shape
	query.transform = leaves[0].global_transform
	query.collision_mask = WorldLayers.PROPS
	var overlaps := body.get_world_3d().direct_space_state.intersect_shape(query,1).size()
	_check(bus.doors_open and blocked > 5 and blocked < 80 and overlaps == 0,"obstruction holds leaf clear")
	post.queue_free()
	await _wait(82)
	var released := absf(_angles()[0])
	_check(released > 85.9 and bus.doors_open,"opening resumes after obstruction clears")
	report.doors.obstruction = {"held_deg":blocked,"resumed_deg":released,"overlaps":overlaps}

func _drive() -> void:
	var start := body.global_position
	var steering := parts.BusSteering as Node3D
	var base := steering.basis
	var spin := body.get_node("Visual/wheel_FL/Spin") as Node3D
	var max_spin := 0.0
	var max_steer := 0.0
	var walls := 0
	var air := 0
	bus.set_controls(1,0,.4)
	for tick: int in range(120):
		await physics_frame
		max_spin = maxf(max_spin,absf(spin.rotation.x))
		max_steer = maxf(max_steer,base.get_rotation_quaternion().angle_to(steering.basis.get_rotation_quaternion()))
		walls += int(body.is_on_wall())
		air += int(not body.is_on_floor())
	var distance := (body.global_position-start).slide(Vector3.UP).length()
	var speed := bus.speed_kmh()
	var zero := deg_to_rad(40.0) - atan2(17.0, 48.0)
	var dial_speed := wrapf(rad_to_deg(zero - (parts.BusSpeedometer as Node3D).rotation.z),0.0,360.0)/3.2
	var dial_rpm := wrapf(rad_to_deg(zero - (parts.BusRevCounter as Node3D).rotation.z),0.0,360.0)/0.064
	report.dials = {"kmh":dial_speed,"rpm":dial_rpm,"sim_rpm":bus.powertrain.rpm}
	_check(absf(dial_speed-speed)<.01 and absf(dial_rpm-bus.powertrain.rpm)<1, "speed and rpm dials")
	_check(speed > 3 and distance > 1 and air + walls == 0, "real launch on flat track")
	_check(is_equal_approx(body.safe_margin, .001) and is_equal_approx(body.floor_snap_length,.18)
			and body.up_direction.is_equal_approx(Vector3.UP), "driving contact settings preserved")
	_check(max_spin > .1 and max_steer > .05, "wheel spin and steering animation")
	_check(not bus.set_doors(true) and not bus.doors_open, "cannot open while moving")
	bus.set_controls(0,1,0)
	await _wait(5)
	for leaf: CollisionShape3D in leaves:
		_check(leaf.disabled,"no protruding " + str(leaf.name) + " while moving")
	report.drive = {"distance_m":distance,"kmh":speed,"ticks":120,"air_ticks":air,"wall_ticks":walls,
			"peak_spin_deg":rad_to_deg(max_spin),"peak_steering_deg":rad_to_deg(max_steer),
			"open_after_request":bus.doors_open}
