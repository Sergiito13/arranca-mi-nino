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

func _range(value: float, lower: float, upper: float, label: String) -> void:
	checks += 1
	if value < lower or value > upper:
		failures += 1
		push_error("%s measured %.4f, sheet range %.4f..%.4f" % [label,value,lower,upper])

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
	_range(cab.size.x,1.48,1.63,"new sheet cab width without mirrors")
	_range(cab.size.z,1.30,1.46,"new sheet cab length")
	_near(cab.end.y,2.20,"cab roof height")
	_near(cab.position.y,0.35,"cab ground clearance")
	_range(bed.size.x,1.55,1.74,"new sheet wood bed width")
	_range(bed.size.z,1.60,1.75,"new sheet wood bed length")
	_near(bed.position.y,0.87,"bed board bottom")
	_range(bed.end.y,1.48,1.63,"new sheet wood bed top")
	_range(bed.size.y,0.61,0.75,"new sheet board height")
	_range(bed.end.z-cab.position.z,2.95,3.20,"new sheet body length within retained physical hull")
	_range(glass.size.x,1.20,1.40,"new sheet windscreen width")
	_range(glass.size.y,0.64,0.76,"new sheet windscreen height in front projection")
	var front: Node3D=visual.get_node("FrontLeft")
	var rear: Node3D=visual.get_node("RearLeft")
	_near(rear.position.z-front.position.z,1.43,"wheelbase")
	for label: String in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
		var hub: Node3D=visual.get_node(label)
		var tyre: AABB=_bounds(hub,"Wheel/Tyre")
		_near(tyre.size.x,0.41,label+" section width")
		_near(tyre.size.y,0.79,label+" diameter Y")
		_near(tyre.size.z,0.79,label+" diameter Z")
		_near(hub.position.y+tyre.position.y,0.0,label+" ground contact")
		var side := signf(hub.position.x)
		var edge := absf(hub.position.x) + tyre.size.x * 0.5
		_near(edge, 0.925, label + " track outer edge")
		_range(edge - cab.size.x * 0.5, 0.10, 0.20, label + " new sheet tyre overhang")
		var patch := _hull_bounds(truck.body.get_node("Tyre" + label))
		_near(patch.size.x, tyre.size.x, label + " tyre collision width")
		_near(Vector2(patch.get_center().x, patch.get_center().z).distance_to(Vector2(hub.position.x, hub.position.z)), 0.0, label + " horizontal contact alignment")
		# The chassis support hull owns floor contact; tyre shoulders only hit obstacles.
		_near(patch.position.y, hub.position.y - 0.1855, label + " floor clearance")
		_near(patch.end.y, hub.position.y + 0.371, label + " shoulder top")
		_near(patch.size.z, tyre.size.z - 0.048, label + " shoulder length")
		var contact := Vector3(side * 0.91, hub.position.y, hub.position.z)
		_probe(truck.body, contact, true, label + " projecting sidewall")
		_probe(truck.body, contact + Vector3.RIGHT * side * 0.06, false, label + " outside rubber")
		_probe(truck.body, Vector3(side * 0.97, hub.position.y + 0.40, hub.position.z), false, label + " clear above tyre")
		_probe(truck.body, Vector3(side * 0.97, contact.y, 0), false, label + " clear between axles")
	# Keep the previously validated support envelope: chibi visual proportions
	# do not change the arcade ground contact or obstacle tolerances.
	var hull := _hull_bounds(truck.body.get_node("Collision"))
	_near(hull.size.x,1.9,"retained support envelope width")
	_near(hull.size.z,3.2,"retained support envelope length")
	_near(hull.end.y,2.2,"retained support envelope height")
	var underframe: AABB=_bounds(sprung,"RubberAndTrim")
	_near(underframe.position.y,0.3237,"visible underframe clearance")
	# Visible contact patches are attached to the measured wheel plane, not
	# physical shapes, and disappear as soon as the support is lost.
	var shadow: Node3D = visual.get_node("RoadContactShadow")
	_near(float(shadow.get_child_count()), 5.0, "body + four contact patches")
	_near(float(shadow.visible), 0.0, "uninitialized contact shadows hidden")
	shadow.follow_ground(visual.get("_hubs"), 0.395, true)
	_near(float(shadow.visible), 1.0, "grounded contact shadows shown")
	for i: int in range(1, 5):
		var patch: Node3D = shadow.get_child(i)
		_near(patch.position.y, 0.022, "tyre contact patch follows wheel")
	shadow.follow_ground(visual.get("_hubs"), 0.395, false)
	_near(float(shadow.visible), 0.0, "airborne contact shadows hidden")
	_near(float(sprung.has_node("RearRegistration")), 1.0, "registration plate")
	# The real asset keeps independent optical parts and lamp state materials.
	for label: String in ["Headlamps", "HeadlampGlass", "RearLampGlass", "LampReflectors", "AmberIndicators", "MirrorGlass", "BrakeLamps", "ReverseLamps"]:
		var part := sprung.get_node_or_null(label) as MeshInstance3D
		_near(float(part != null and part.mesh.get_surface_count() == 1),1.0,label + " actual optical mesh")
	var lens := sprung.get_node("HeadlampGlass") as MeshInstance3D
	var lens_material := lens.material_override as StandardMaterial3D
	_near(float(lens_material.transparency),float(BaseMaterial3D.TRANSPARENCY_ALPHA),"transparent headlamp lens")
	_near(lens_material.albedo_color.a,0.32,"headlamp lens alpha")
	var tail_lens := (sprung.get_node("RearLampGlass") as MeshInstance3D).material_override as StandardMaterial3D
	_near(float(tail_lens.transparency),float(BaseMaterial3D.TRANSPARENCY_ALPHA),"transparent rear lamp lens")
	_near(tail_lens.albedo_color.a,0.24,"rear lens alpha")
	var brake_material := (sprung.get_node("BrakeLamps") as MeshInstance3D).material_override
	var reverse_material := (sprung.get_node("ReverseLamps") as MeshInstance3D).material_override
	_near(float(brake_material != reverse_material),1.0,"independent brake and reverse materials")
	_near(float(visual.get("_bunches").size()), 6.0, "six separate cargo slots")
	var cargo_bounds := AABB()
	var cargo_triangles: int = 0
	var cargo_slots: Array = visual.get("_bunches")
	for i: int in range(cargo_slots.size()):
		var bunch := cargo_slots[i] as MeshInstance3D
		var bounds := bunch.transform * bunch.mesh.get_aabb()
		cargo_bounds = bounds if i == 0 else cargo_bounds.merge(bounds)
		cargo_triangles += bunch.mesh.surface_get_array_len(0) / 3
	_near(float(cargo_bounds.size.x <= 1.95),1.0,"cargo stays within lateral loading envelope")
	_range(cargo_bounds.end.y,1.95,2.25,"new sheet cargo crest below or near cab roof")
	_range(cargo_bounds.size.z,1.25,1.75,"new sheet cargo fills bed length")
	_near(float(cargo_triangles <= 28000),1.0,"cargo triangle budget")
	print("Cargo actual: envelope ",cargo_bounds,"; triangles ",cargo_triangles,"; slots ",cargo_slots.size())
	# Steering changes the exposed tyre shoulder, never the rear patch or body.
	visual.get("_gear").steer(1.0, 1.0)
	await physics_frame
	var left_patch: CollisionShape3D = truck.body.get_node("TyreFrontLeft")
	var rear_patch: CollisionShape3D = truck.body.get_node("TyreRearLeft")
	_near(left_patch.rotation.y, front.rotation.y, "front contact follows steering")
	_near(rear_patch.rotation.y, 0.0, "fixed rear contact")
	_probe(truck.body, front.transform * Vector3(-0.165, 0, 0.23), true, "steered shoulder")
	_probe(truck.body, Vector3(-0.97, 0.395, -1.08), false, "space vacated by steering")
	truck.queue_free()
	await process_frame
	print("Truck dimensions %d/%d, measured from actual meshes and hull" % [checks-failures,checks])
	quit(0 if failures==0 else 1)
