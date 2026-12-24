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

func _run() -> void:
	var truck: VehicleDrive=preload("res://game/vehicles/white_truck.tscn").instantiate()
	root.add_child(truck)
	var visual: Node3D=truck.body.get_node("Visual")
	var sprung: Node3D=visual.get_node("Suspension")
	var cab: AABB=_bounds(sprung,"CabAndPaint")
	var bed: AABB=_bounds(sprung,"WoodBed")
	var glass: AABB=_bounds(sprung,"WindshieldGlass")
	_near(cab.size.x,1.90,"cab width without mirrors")
	_near(cab.size.z,1.70,"cab length")
	_near(cab.end.y,2.20,"cab roof height")
	_near(cab.position.y,0.35,"cab ground clearance")
	_near(bed.size.x,1.90,"wood bed width")
	_near(bed.size.z,1.40,"wood bed length")
	_near(bed.position.y,1.20,"bed board bottom")
	_near(bed.end.y,1.90,"wood bed top")
	_near(bed.size.y,0.70,"board height")
	_near(bed.end.z-cab.position.z,3.20,"overall body length")
	_near(glass.size.x,1.50,"windscreen width")
	_near(glass.size.y,0.90,"windscreen height in front projection")
	var front: Node3D=visual.get_node("FrontLeft")
	var rear: Node3D=visual.get_node("RearLeft")
	_near(rear.position.z-front.position.z,1.90,"wheelbase")
	for label: String in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
		var hub: Node3D=visual.get_node(label)
		var tyre: AABB=_bounds(hub,"Wheel/Tyre")
		_near(tyre.size.x,0.35,label+" section width")
		_near(tyre.size.y,0.85,label+" diameter Y")
		_near(tyre.size.z,0.85,label+" diameter Z")
		_near(hub.position.y+tyre.position.y,0.0,label+" ground contact")
		_near(absf(hub.position.x)+tyre.size.x*0.5,0.95,label+" track outer edge")
	var shape: ConvexPolygonShape3D=(truck.body.get_node("Collision") as CollisionShape3D).shape
	var hull:=AABB(shape.points[0],Vector3.ZERO)
	for point: Vector3 in shape.points:
		hull=hull.expand(point)
	_near(hull.size.x,1.90,"collider width")
	_near(hull.size.z,3.20,"collider length")
	_near(hull.end.y,2.20,"collider roof")
	var underframe: AABB=_bounds(sprung,"RubberAndTrim")
	_near(underframe.position.y,0.35,"visible underframe clearance")
	truck.queue_free()
	await process_frame
	print("Truck dimensions %d/%d, measured from actual meshes and hull" % [checks-failures,checks])
	quit(0 if failures==0 else 1)
