extends SceneTree
## Measures generated geometry, not only declared dimensions.
const EPS: float = 0.005
var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _near(value: float, expected: float, label: String) -> void:
	checks += 1
	if absf(value-expected)>EPS:
		failures += 1
		push_error("%s measured %.4f, expected %.4f" % [label,value,expected])

func _bounds(node: Node, path: NodePath) -> AABB:
	return (node.get_node(path) as MeshInstance3D).mesh.get_aabb()

func _hull_bounds(collider: CollisionShape3D) -> AABB:
	var points := (collider.shape as ConvexPolygonShape3D).points
	var hull := AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		hull = hull.expand(point)
	return collider.transform * hull

func _probe(body: Node3D, at: Vector3, expected: bool, label: String) -> void:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = body.to_global(at)
	query.collision_mask = WorldLayers.VEHICLES
	var hit := not body.get_world_3d().direct_space_state.intersect_point(query, 1).is_empty()
	checks += 1
	if hit != expected:
		failures += 1
		push_error("%s at %s: expected vehicle contact %s, got %s" % [label, at, expected, hit])

func _run() -> void:
	var truck: VehicleDrive=preload("res://game/vehicles/white_truck.tscn").instantiate()
	root.add_child(truck)
	var visual: Node3D=truck.body.get_node("Visual")
	# Hold the rig at rest while probing the real physics space without a road.
	truck.set_physics_process(false)
	visual.set_physics_process(false)
	await physics_frame
	var sprung: Node3D=visual.get_node("Suspension")
	var cab: AABB=_bounds(sprung,"CabAndPaint")
	var bed_mesh: MeshInstance3D = sprung.get_node("WoodBed")
	var bed: AABB=bed_mesh.transform * bed_mesh.mesh.get_aabb()
	var glass: AABB=_bounds(sprung,"WindshieldGlass")
	_near(cab.size.x,1.90,"cab width without mirrors")
	_near(cab.size.z,1.70,"cab length")
	_near(cab.end.y,2.20,"cab roof height")
	_near(cab.position.y,0.35,"cab ground clearance")
	_near(bed.size.x,1.90,"wood bed width")
	_near(bed.size.z,1.40,"wood bed length")
	_near(bed.position.y,0.94,"bed board bottom (reference variant)")
	_near(bed.end.y,1.55,"wood bed top (reference variant)")
	_near(bed.size.y,0.61,"board height (reference variant)")
	_near(bed.end.z-cab.position.z,3.20,"overall body length")
	_near(glass.size.x,1.50,"windscreen width")
	_near(glass.size.y,0.90,"windscreen height in front projection")
	var front: Node3D=visual.get_node("FrontLeft")
	var rear: Node3D=visual.get_node("RearLeft")
	_near(rear.position.z-front.position.z,1.90,"wheelbase")
	for label: String in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
		var hub: Node3D=visual.get_node(label)
		var tyre: AABB=_bounds(hub,"Wheel/Tyre")
		_near(tyre.size.x,0.45,label+" section width")
		_near(tyre.size.y,0.85,label+" diameter Y")
		_near(tyre.size.z,0.85,label+" diameter Z")
		_near(hub.position.y+tyre.position.y,0.0,label+" ground contact")
		var side := signf(hub.position.x)
		var edge := absf(hub.position.x) + tyre.size.x * 0.5
		_near(edge, 1.05, label + " track outer edge")
		_near(edge - cab.size.x * 0.5, 0.10, label + " tyre overhang")
		var patch := _hull_bounds(truck.body.get_node("Tyre" + label))
		_near(patch.size.x, tyre.size.x, label + " tyre collision width")
		_near(patch.get_center().distance_to(hub.position), 0.0, label + " contact alignment")
		# Only the raised tread blocks stand proud of the contact hull.
		_near(patch.size.y, tyre.size.y - 0.048, label + " shoulder height")
		_near(patch.size.z, tyre.size.z - 0.048, label + " shoulder length")
		var contact := Vector3(side * 1.02, hub.position.y, hub.position.z)
		_probe(truck.body, contact, true, label + " projecting sidewall")
		_probe(truck.body, contact + Vector3.RIGHT * side * 0.05, false, label + " outside rubber")
		_probe(truck.body, contact + Vector3.UP * 0.47, false, label + " clear above tyre")
		_probe(truck.body, Vector3(contact.x, contact.y, 0), false, label + " clear between axles")
	var hull := _hull_bounds(truck.body.get_node("Collision"))
	_near(hull.size.x,1.90,"collider width")
	_near(hull.size.z,3.20,"collider length")
	_near(hull.end.y,2.20,"collider roof")
	var underframe: AABB=_bounds(sprung,"RubberAndTrim")
	_near(underframe.position.y,0.35,"visible underframe clearance")
	# Visible contact patches are attached to the measured wheel plane, not
	# physical shapes, and disappear as soon as the support is lost.
	var shadow: Node3D = visual.get_node("RoadContactShadow")
	_near(float(shadow.get_child_count()), 5.0, "body + four contact patches")
	_near(float(shadow.visible), 0.0, "uninitialized contact shadows hidden")
	shadow.follow_ground(visual.get("_hubs"), 0.425, true)
	_near(float(shadow.visible), 1.0, "grounded contact shadows shown")
	for i: int in range(1, 5):
		var patch: Node3D = shadow.get_child(i)
		_near(patch.position.y, 0.022, "tyre contact patch follows wheel")
	shadow.follow_ground(visual.get("_hubs"), 0.425, false)
	_near(float(shadow.visible), 0.0, "airborne contact shadows hidden")
	_near(float(sprung.has_node("RearRegistration")), 1.0, "registration plate")
	_near(float(visual.get("_bunches").size()), 6.0, "six separate cargo slots")
	# Steering changes the exposed tyre shoulder, never the rear patch or body.
	visual.get("_gear").steer(1.0, 1.0)
	await physics_frame
	var left_patch: CollisionShape3D = truck.body.get_node("TyreFrontLeft")
	var rear_patch: CollisionShape3D = truck.body.get_node("TyreRearLeft")
	_near(left_patch.rotation.y, front.rotation.y, "front contact follows steering")
	_near(rear_patch.rotation.y, 0.0, "fixed rear contact")
	_probe(truck.body, front.transform * Vector3(-0.19, 0, 0.28), true, "steered shoulder")
	_probe(truck.body, Vector3(-1.03, 0.425, -1.16), false, "space vacated by steering")
	truck.queue_free()
	await process_frame
	print("Truck dimensions %d/%d, measured from actual meshes and hull" % [checks-failures,checks])
	quit(0 if failures==0 else 1)
