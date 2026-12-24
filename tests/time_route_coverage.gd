extends SceneTree
## Inspect the real physics scene, not imported meshes, along every route sample
## and midpoint, at the center and both driving lanes.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: PackedScene = load("res://game/world/subida_al_time/subida_al_time.tscn")
	var map: MapRoot = scene.instantiate() as MapRoot
	root.add_child(map)
	await physics_frame
	await physics_frame
	var route: Path3D = map.get_node("TrafficRoutes/lp1_principal")
	var curve: Curve3D = route.curve
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var cover_fail: int = 0
	var terrain_fail: int = 0
	var obstacle_fail: int = 0
	var checked: int = 0
	var clearance_fail: int = 0
	var clearance_checked: int = 0
	var truck_shape := BoxShape3D.new()
	var state: SceneState=preload("res://game/vehicles/white_truck.tscn").get_state()
	var shape: ConvexPolygonShape3D
	var tyres: Array[Dictionary] = []
	for node: int in range(state.get_node_count()):
		var node_name: StringName = state.get_node_name(node)
		if node_name==&"Collision":
			for property: int in range(state.get_node_property_count(node)):
				if state.get_node_property_name(node,property)==&"shape":
					shape=state.get_node_property_value(node,property) as ConvexPolygonShape3D
		elif String(node_name).begins_with("Tyre"):
			var tyre_shape: ConvexPolygonShape3D
			var tyre_position := Vector3.ZERO
			for property: int in range(state.get_node_property_count(node)):
				match state.get_node_property_name(node,property):
					&"shape": tyre_shape = state.get_node_property_value(node,property) as ConvexPolygonShape3D
					&"position": tyre_position = state.get_node_property_value(node,property)
			if tyre_shape != null:
				tyres.append({"shape": tyre_shape, "position": tyre_position})
	if shape==null or shape.points.is_empty() or tyres.size()!=4:
		push_error("Missing vehicle collider")
		quit(1)
		return
	var bounds:=AABB(shape.points[0],Vector3.ZERO)
	for point: Vector3 in shape.points:
		bounds=bounds.expand(point)
	truck_shape.size=bounds.size
	var max_error: float = 0.0
	for i: int in range(curve.point_count-1):
		var a: Vector3 = curve.get_point_position(i)
		var b: Vector3 = curve.get_point_position(i+1)
		var before: Vector3 = curve.get_point_position(maxi(i-1,0))
		var after: Vector3 = curve.get_point_position(mini(i+2,curve.point_count-1))
		var da: Vector3 = Vector3(b.x-before.x,0,b.z-before.z).normalized()
		var db: Vector3 = Vector3(after.x-a.x,0,after.z-a.z).normalized()
		var side_a := Vector3(-da.z,0,da.x)
		var side_b := Vector3(-db.z,0,db.x)
		for fraction: float in [0.0,0.5,1.0] if i==curve.point_count-2 else [0.0,0.5]:
			for lane: float in [-1.9,0.0,1.9]:
				var p: Vector3 = (a+side_a*lane).lerp(b+side_b*lane,fraction)
				var road: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*2,WorldLayers.ROAD))
				checked+=1
				if road.is_empty() or absf(float(road["position"].y)-p.y)>0.42:
					cover_fail+=1
					if cover_fail<=12: print("ROAD sample=%d lane=%.1f p=%s hit=%s" % [i,lane,p,road.get("position","none")])
					continue
				var road_y: float = road["position"].y
				max_error=maxf(max_error,absf(road_y-p.y))
				var terrain: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*20,p-Vector3.UP*5,WorldLayers.TERRAIN))
				if not terrain.is_empty() and float(terrain["position"].y)>road_y+0.04:
					terrain_fail+=1
					if terrain_fail<=12: print("TERRAIN sample=%d lane=%.1f at=%s terrain=%s" % [i,lane,p,terrain["position"]])
				var blocked: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,road_y+bounds.end.y+0.24,p.z),Vector3(p.x,road_y+0.04,p.z),WorldLayers.BUILDINGS|WorldLayers.PROPS))
				if not blocked.is_empty():
					obstacle_fail+=1
					if obstacle_fail<=12: print("OBSTACLE sample=%d lane=%.1f p=%s node=%s" % [i,lane,p,blocked["collider"].name])
		# Clearance samples using the chassis envelope and four tyre shoulder hulls,
		# in both lanes. This checks walls/buildings/trunks as volumes, not rays.
		if i%2==0:
			for lane: float in [-1.9,1.9]:
				var p: Vector3=a+side_a*lane
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape=truck_shape
				query.transform=Transform3D(Basis.looking_at(da,Vector3.UP),p+Basis.looking_at(da,Vector3.UP)*bounds.get_center()+Vector3.UP*0.12)
				query.collision_mask=WorldLayers.PROPS|WorldLayers.BUILDINGS
				clearance_checked+=1
				var hits: Array[Dictionary]=space.intersect_shape(query,4)
				if not hits.is_empty():
					clearance_fail+=1
					if clearance_fail<=12: print("CLEARANCE sample=%d lane=%.1f p=%s node=%s" % [i,lane,p,hits[0]["collider"].name])
				var direction := Basis.looking_at(da,Vector3.UP)
				for tyre: Dictionary in tyres:
					query.shape = tyre.shape
					query.transform = Transform3D(direction,p+direction*tyre.position+Vector3.UP*0.12)
					clearance_checked += 1
					hits = space.intersect_shape(query,4)
					if not hits.is_empty():
						clearance_fail += 1
						if clearance_fail<=12: print("TYRE CLEARANCE sample=%d lane=%.1f p=%s node=%s" % [i,lane,p,hits[0]["collider"].name])
	print("Truck clearance: %d chassis/tyre queries, %d overlaps" % [clearance_checked,clearance_fail])
	print("ROUTE coverage: %d checks; road failures %d; terrain intrusions %d; obstacle intrusions %d; max road-height error %.3f m" % [checked,cover_fail,terrain_fail,obstacle_fail,max_error])
	var dressing_fail: int = _check_plant_batches(map, space)
	map.queue_free()
	await process_frame
	quit(0 if cover_fail+terrain_fail+obstacle_fail+clearance_fail+dressing_fail==0 else 1)

func _check_plant_batches(map: MapRoot, space: PhysicsDirectSpaceState3D) -> int:
	# A headless bake must retain real placement data, including the transforms
	# that a dummy rendering backend cannot read back from a MultiMesh.
	var failures: int = 0
	var total: int = 0
	for group: String in ["Shrubs", "Strelitzia"]:
		var plants: Node = map.get_node("Geometry/Props/" + group)
		if plants == null or plants.get_child_count() == 0:
			failures += 1
			continue
		for patch: MultiMeshInstance3D in plants.get_children():
			var poses: Array[Transform3D] = patch.get("placements")
			if poses.is_empty() or patch.multimesh == null or patch.multimesh.instance_count != poses.size():
				failures += 1
				continue
			for pose: Transform3D in poses:
				total += 1
				var p: Vector3 = pose.origin
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p - Vector3.UP, WorldLayers.TERRAIN)
				var hit: Dictionary = space.intersect_ray(ray)
				if hit.is_empty() or absf(hit.position.y - p.y) > 0.02 or not patch.custom_aabb.has_point(p):
					failures += 1
					if failures <= 3:
						print("Plant placement mismatch ", p, " in ", patch.name)
	print("Roadside plants: %d instances checked, %d placement errors" % [total, failures])
	return failures
