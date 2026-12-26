class_name VehicleTerrain
extends RefCounted
## Low obstacles use a swept full chassis, never an unconditional teleport.
const Surface = VehicleRoadProfile.Surface

static func contact_surface(collider: CollisionObject3D) -> int:
	if collider == null:
		return Surface.AUTO
	var node: Node = collider
	for parent_index: int in range(3):
		if node == null:
			break
		if node.has_meta(&"vehicle_surface"):
			var value: int = int(node.get_meta(&"vehicle_surface"))
			if value >= Surface.ASPHALT and value <= Surface.ICE:
				return value
		var label: String = String(node.name).to_lower()
		if "gravel" in label or "gravilla" in label:
			return Surface.GRAVEL
		if "picon" in label or "picón" in label:
			return Surface.PICON
		if label.begins_with("ice") or "ice_" in label or "hielo" in label:
			return Surface.ICE
		node = node.get_parent()
	if collider.collision_layer & WorldLayers.ROAD:
		return Surface.ASPHALT
	return Surface.DIRT if collider.collision_layer & WorldLayers.TERRAIN else Surface.AUTO

static func is_step(collider: Object) -> bool:
	var node := collider as Node
	for i: int in range(3):
		if node == null:
			break
		if bool(node.get_meta(&"vehicle_step", false)):
			return true
		var label: String = String(node.name).to_lower()
		if "curb" in label or "sidewalk" in label or "bordillo" in label:
			return true
		node = node.get_parent()
	return false

## Detect a tagged curb lip even when a rounded tyre would climb it naturally.
## The scan is shorter than the overhang and uses the actual motion direction.
static func curb_ahead(body: CharacterBody3D, motion: Vector3, physical: VehiclePhysicalProfile, query: PhysicsRayQueryParameters3D) -> Dictionary:
	if motion.length_squared() < 0.000001:
		return {}
	var travel: Vector3 = motion.normalized()
	var space := body.get_world_3d().direct_space_state
	query.collision_mask = WorldLayers.ROAD | WorldLayers.TERRAIN | WorldLayers.PROPS
	query.from = body.global_position + Vector3.UP * 0.06
	query.to = query.from + travel * (physical.wheelbase_m * 0.5 + physical.rolling_radius_m + physical.clearance_m * 2.15 + motion.length())
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty() or not is_step(hit.collider):
		return {}
	var sample: Vector3 = hit.position + travel * 0.07
	query.from = sample + Vector3.UP * 0.8
	query.to = sample - Vector3.UP * 0.15
	var top: Dictionary = space.intersect_ray(query)
	if top.is_empty() or top.collider != hit.collider:
		return {}
	# Measure from the pavement immediately before the lip, not the offset hull origin.
	var foot: Vector3 = hit.position - travel * 0.08
	query.from = foot + Vector3.UP * 0.3
	query.to = foot - Vector3.UP * 0.7
	var ground: Dictionary = space.intersect_ray(query)
	var base_y: float = ground.position.y if not ground.is_empty() and ground.collider != hit.collider else body.global_position.y
	var rise: float = top.position.y - base_y
	if rise < 0.025:
		return {}
	return {"id": hit.collider_id, "height": rise}

## Returns positive rise on traversable step; negative rise on too-fast impact.
static func step_rise(body: CharacterBody3D, motion: Vector3, profile: VehicleRoadProfile, speed_kmh: float) -> float:
	if motion.length_squared() < 0.000001:
		return 0.0
	var hit := KinematicCollision3D.new()
	if not body.test_move(body.global_transform, motion, hit, body.safe_margin):
		return 0.0
	var low_obstacle: bool = false
	for i: int in range(hit.get_collision_count()):
		if hit.get_normal(i).y < cos(body.floor_max_angle) and is_step(hit.get_collider(i)):
			low_obstacle = true
	if not low_obstacle:
		return 0.0
	var lift: float = profile.curb_height_m + body.safe_margin * 2.0
	if body.test_move(body.global_transform, Vector3.UP * lift, null, body.safe_margin):
		return 0.0
	var raised: Transform3D = body.global_transform.translated(Vector3.UP * lift)
	if body.test_move(raised, motion, null, body.safe_margin):
		return 0.0
	var advanced: Transform3D = raised.translated(motion)
	var down := KinematicCollision3D.new()
	if not body.test_move(advanced, Vector3.DOWN * (lift + 0.04), down, body.safe_margin):
		return 0.0
	if down.get_normal().y < cos(body.floor_max_angle):
		return 0.0
	var rise: float = lift + down.get_travel().y
	if rise < 0.015 or rise > profile.curb_height_m + 0.003:
		return 0.0
	return rise if speed_kmh <= profile.curb_safe_kmh else -rise

static func crest_blocks(physical: VehiclePhysicalProfile, profile: VehicleRoadProfile, front_y: float, middle_y: float, rear_y: float) -> bool:
	if middle_y <= maxf(front_y, rear_y):
		return false
	var half: float = physical.wheelbase_m * 0.5
	var angle: float = rad_to_deg(atan((middle_y - front_y) / half) + atan((middle_y - rear_y) / half))
	var intrusion: float = middle_y - (front_y + rear_y) * 0.5
	return intrusion > physical.clearance_m or angle > profile.breakover_degrees

static func crest_under_body(body: CharacterBody3D, physical: VehiclePhysicalProfile, profile: VehicleRoadProfile, reversing: bool = false) -> bool:
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = WorldLayers.ROAD | WorldLayers.TERRAIN
	var heights := PackedFloat32Array()
	for z: float in [physical.axle_midpoint_z_m - physical.wheelbase_m * 0.5, physical.axle_midpoint_z_m, physical.axle_midpoint_z_m + physical.wheelbase_m * 0.5]:
		var origin: Vector3 = body.to_global(Vector3(0, 0, z))
		query.from = origin + Vector3.UP * 0.9
		query.to = origin - Vector3.UP * 1.5
		var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		heights.append(hit.position.y)
	return crest_blocks(physical, profile, heights[0], heights[1], heights[2]) or transition_blocks(physical, profile, heights[0], heights[1], heights[2], reversing)

static func transition_blocks(physical: VehiclePhysicalProfile, profile: VehicleRoadProfile, front_y: float, middle_y: float, rear_y: float, reversing: bool) -> bool:
	if not profile.geometry_angles_are_transition_limits:
		return false
	var half: float = physical.wheelbase_m * 0.5
	var front: float = rad_to_deg(atan((front_y - middle_y) / half))
	var rear: float = rad_to_deg(atan((middle_y - rear_y) / half))
	return absf(front - rear) > (profile.departure_degrees if reversing else profile.approach_degrees)

## Semi-implicit substeps keep rebound stable even with a stiff profile.
static func wheel_travel(physical: VehiclePhysicalProfile, wheel: int, underbody_damage: float = 0.0) -> float:
	var axle: float = physical.front_travel_m if wheel < 2 else physical.rear_travel_m
	return axle * clampf(physical.road.wheel_travel_scale[wheel], 0.1, 2.0) * lerpf(1.0, 0.7, clampf(underbody_damage / 100.0, 0.0, 1.0))

static func wheel_spring(p: VehicleRoadProfile, position: float, velocity: float, target: float, limit: float, dt: float) -> Vector2:
	var omega: float = p.wheel_rebound_rate
	var steps: int = maxi(1, ceili(omega * dt / 0.25))
	var step: float = dt / steps
	for i: int in range(steps):
		velocity += (omega * omega * (target - position) - 2.0 * p.wheel_damping * omega * velocity) * step
		position += velocity * step
		var bounded: float = clampf(position, -limit, limit * 0.632)
		if bounded != position:
			position = bounded
			velocity = 0.0
	return Vector2(position, velocity)
