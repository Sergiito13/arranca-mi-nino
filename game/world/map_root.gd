class_name MapRoot
extends Node3D

@export var manifest: MapManifest

func player_start() -> Marker3D:
	return get_node_or_null("PlayerStart") as Marker3D

func validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if not transform.is_equal_approx(Transform3D.IDENTITY):
		errors.append("MapRoot must use identity transform")
	if manifest == null:
		errors.append("Map manifest is missing")
	else:
		errors.append_array(manifest.validation_errors())
	if player_start() == null:
		errors.append("PlayerStart must be a Marker3D")
	_check_geometry("Geometry/Terrain", WorldLayers.TERRAIN, true, errors)
	_check_geometry("Geometry/Roads", WorldLayers.ROAD, true, errors)
	_check_geometry("Geometry/Buildings", WorldLayers.BUILDINGS, false, errors)
	_check_geometry("Geometry/Props", WorldLayers.PROPS, false, errors)
	_check_markers("PickupMarkers", errors)
	_check_markers("DeliveryMarkers", errors)
	var routes: Node3D = get_node_or_null("TrafficRoutes") as Node3D
	if routes == null:
		errors.append("TrafficRoutes must be a Node3D")
	else:
		for node: Node in routes.get_children():
			var route: Path3D = node as Path3D
			if route == null or route.curve == null or route.curve.point_count < 2:
				errors.append("TrafficRoutes children must be valid Path3D routes")
	return errors

func _check_geometry(node_path: String, layer: int, required: bool, errors: PackedStringArray) -> void:
	var group: Node3D = get_node_or_null(node_path) as Node3D
	if group == null:
		errors.append("Missing Node3D: " + node_path)
		return
	var bodies: Array[Node] = group.find_children("*", "StaticBody3D", true, false)
	if required and bodies.is_empty():
		errors.append("Missing static collisions: " + node_path)
	for node: Node in bodies:
		var body: StaticBody3D = node as StaticBody3D
		if body.collision_layer != layer:
			errors.append("Wrong collision layer: " + str(body.name))
		var enabled_shape: bool = false
		for child: Node in body.get_children():
			var collision: CollisionShape3D = child as CollisionShape3D
			if collision != null and collision.shape != null and not collision.disabled:
				enabled_shape = true
		if not enabled_shape:
			errors.append("Missing enabled collision shape: " + str(body.name))

func _check_markers(node_path: String, errors: PackedStringArray) -> void:
	var group: Node3D = get_node_or_null(node_path) as Node3D
	if group == null:
		errors.append("Missing Node3D: " + node_path)
		return
	for node: Node in group.get_children():
		if not node is Marker3D:
			errors.append("Expected Marker3D: " + node_path + "/" + str(node.name))
