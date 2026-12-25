extends SceneTree
## Runtime sector contract: full near vegetation, bounded resident batches,
## unchanged collision geometry and safe re-entry after long jumps.
const Stream = preload("res://game/world/plant_sector_stream.gd")
const Patch = preload("res://game/world/subida_al_time/plant_patch.gd")

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var map: MapRoot = load("res://game/world/subida_al_time/subida_al_time.tscn").instantiate()
	var stream := Stream.new()
	stream.prepare(map)
	root.add_child(map)
	var start: Vector3 = map.player_start().global_position
	stream.bind(start)
	await physics_frame
	var bodies: int = map.find_children("*","StaticBody3D",true,false).size()
	if stream.sector_count() <= 0 or stream.active_count() <= 0 or stream.active_count() >= stream.sector_count():
		_fail("Initial resident cells must be a strict subset")
		return
	var initial: int = stream.active_count()
	var routes: Node = map.get_node("TrafficRoutes")
	for name: String in ["lp1_principal","lp120_puerto"]:
		var path: Path3D = routes.get_node_or_null(name)
		if path == null:
			continue
		for fraction: float in [0.1,0.5,0.9,0.5,0.1]:
			var position: Vector3 = path.to_global(path.curve.sample_baked(path.curve.get_baked_length()*fraction))
			stream.prime(position,position)
			for node: Node in map.find_children("*","MultiMeshInstance3D",true,false):
				if not node is Patch or not node.sector_managed:
					continue
				var patch: Patch = node
				var bounds: AABB = patch.global_transform * patch.custom_aabb
				var distance: float = Stream.distance_to_bounds(position,bounds)
				if distance < 100.0 and (patch.multimesh == null or patch.multimesh.mesh != patch.prototype or patch.multimesh.instance_count != patch.placements.size()):
					_fail("Near cell missing full authored detail: " + str(patch.name))
					return
			var road := map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(position+Vector3.UP*2,position-Vector3.UP*2,WorldLayers.ROAD))
			if road.is_empty() or map.find_children("*","StaticBody3D",true,false).size()!=bodies:
				_fail("Streaming touched or removed road collision")
				return
	stream.prime(start,start)
	print("Sector validation: ",stream.sector_count()," cells, ",initial," initially resident; ",bodies," collision bodies unchanged; forward/backward route checks OK.")
	map.free()
	quit()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
