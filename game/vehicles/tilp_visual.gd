extends Node3D
## Coordinates and pivots from the F7 rig. Only this coach uses the live feed.
const LEAVES := ["F", "M1", "M2"]
const SPANS := [-0.832, -0.563, 0.563]
const TRAVEL_S := 1.30
const DISPLAY_LAYER := 1 << 16
const RANGE_M := {"BusSpeedometer": 38.0, "BusRevCounter": 38.0,
	"BusCockpit": 38.0, "BusSteering": 38.0, "BusCameraFeed": 38.0,
	"BusPartitions": 48.0, "BusPassengerAccess": 55.0, "BusChassis": 58.0,
	"BusSaloon": 72.0, "BusSeats": 86.0, "BusSideMarkings": 110.0}
var requested_open := false
var progress := 0.0
var _body: CharacterBody3D
var _leaves: Array[Node3D] = []
var _shapes: Array[CollisionShape3D] = []
var _speedometer: Node3D
var _tach: Node3D
var _steering: Node3D
var _rest: Basis
var _feed: SubViewport
var _lens: Camera3D
var _eyes: Camera3D
var _screen: MeshInstance3D
var _refresh := 0.0
var _query := PhysicsShapeQueryParameters3D.new()

func bind(body: CharacterBody3D, eyes: Camera3D) -> void:
	_body = body
	_eyes = eyes
	_query.collision_mask = WorldLayers.VEHICLE_MASK
	_query.exclude = [body.get_rid()]
	_query.margin = 0.006
	for key: String in ["FL", "FR", "RL", "RR"]:
		var wheel := find_child("BusAxle_" + key, true, false) as MeshInstance3D
		var spin := body.get_node("Visual/wheel_" + key + "/Spin") as Node3D
		assert(wheel.position.is_equal_approx(spin.get_parent().position))
		wheel.reparent(spin, false)
		wheel.position = Vector3.ZERO
	for i: int in range(3):
		_leaves.append(find_child("BusDoor_" + LEAVES[i], true, false))
		var shape := CollisionShape3D.new()
		shape.name = "Leaf_" + LEAVES[i]
		var box := BoxShape3D.new()
		box.size = Vector3(0.067, 2.612, absf(SPANS[i]) + 0.045)
		shape.shape = box
		shape.disabled = true
		body.add_child(shape)
		_shapes.append(shape)
	_steering = find_child("BusSteering", true, false)
	_rest = _steering.basis
	_speedometer = find_child("BusSpeedometer", true, false)
	_tach = find_child("BusRevCounter", true, false)
	_screen = find_child("BusCameraFeed", true, false)
	_screen.layers = DISPLAY_LAYER
	_batch_seats()
	for key: String in RANGE_M:
		var part := find_child(key, true, false) as GeometryInstance3D
		part.visibility_range_end = RANGE_M[key]
		part.visibility_range_end_margin = 3.0
	for key: String in ["BusWindshield", "BusRearWindow", "BusGlassLeft", "BusGlassRight", "BusPartitions"]:
		var pane := find_child(key, true, false) as MeshInstance3D
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_process(DisplayServer.get_name() != "headless")
	reset()

func _batch_seats() -> void:
	var seats := $Model.find_children("BusSeat_*", "MeshInstance3D", true, false)
	assert(seats.size() == 51)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = (seats[0] as MeshInstance3D).mesh
	batch.instance_count = seats.size()
	var node := MultiMeshInstance3D.new()
	node.name = "BusSeats"
	node.multimesh = batch
	add_child(node)
	for i: int in range(seats.size()):
		var seat := seats[i] as MeshInstance3D
		batch.set_instance_transform(i, global_transform.affine_inverse() * seat.global_transform)
		seat.visible = false
		seat.queue_free()

func reset() -> void:
	requested_open = false
	progress = 0.0
	transform = Transform3D.IDENTITY
	_steering.basis = _rest
	_pose_leaves(0.0)
	instruments(0.0, 0.0)

func instruments(kmh: float, rpm: float) -> void:
	# Both dials start at 220 degrees. The imported pointers point along
	# (-48, -17) mm. One major interval is 64 degrees for 20 km/h or 1000 rpm.
	var zero := deg_to_rad(40.0) - atan2(17.0, 48.0)
	_speedometer.rotation.z = zero - deg_to_rad(3.2 * clampf(kmh, 0.0, 80.0))
	_tach.rotation.z = zero - deg_to_rad(0.064 * clampf(rpm, 0.0, 4000.0))

func _angle(i: int, amount: float) -> float:
	return signf(SPANS[i]) * deg_to_rad(86.0) * smoothstep(0.0, 1.0, amount)

func _leaf_pose(i: int, amount: float) -> Transform3D:
	var pivot := Transform3D(Basis(Vector3.UP, _angle(i, amount)), _leaves[i].position)
	return transform * pivot.translated_local(Vector3(0, 1.306, SPANS[i] * 0.5))

func _pose_leaves(amount: float) -> void:
	for i: int in range(3):
		_leaves[i].rotation.y = _angle(i, amount)
		_shapes[i].transform = _leaf_pose(i, amount)
		_shapes[i].disabled = amount <= 0.0

func advance(dt: float, steering: float) -> bool:
	_steering.basis = _rest * Basis(Vector3.BACK, -steering * TAU * 1.65)
	if progress == 0.0 and not requested_open:
		return true
	var next := move_toward(progress, 1.0 if requested_open else 0.0, dt / TRAVEL_S)
	# Test the whole leaf, including its free edge, before extending the
	# chassis. If obstructed, hold the interlock and retry on the next tick.
	if next != progress:
		var space := _body.get_world_3d().direct_space_state
		var steps := maxi(1, ceili(absf(_angle(0, next) - _angle(0, progress)) / 0.035))
		for j: int in range(1, steps + 1):
			for i: int in range(3):
				_query.shape = _shapes[i].shape
				_query.transform = _body.global_transform * _leaf_pose(i, lerpf(progress, next, float(j) / steps))
				if not space.intersect_shape(_query, 1).is_empty():
					_pose_leaves(progress)
					return false
	progress = next
	_pose_leaves(progress)
	return progress == 0.0

func _create_feed() -> void:
	_feed = SubViewport.new()
	_feed.name = "DoorFeed"
	_feed.size = Vector2i(320, 180)
	_feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_feed)
	_lens = Camera3D.new()
	_lens.cull_mask = 0xfffff ^ DISPLAY_LAYER
	_lens.fov = 77.0
	_lens.near = 0.035
	_lens.far = 15.0
	_feed.add_child(_lens)
	var display := StandardMaterial3D.new()
	display.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	display.albedo_texture = _feed.get_texture()
	_screen.material_override = display

func _process(delta: float) -> void:
	if not _eyes.current:
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 1.0 / 12.0
	if _feed == null:
		_create_feed()
	_lens.global_transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.16, 2.63, -2.94)).looking_at(
			Vector3(1.05, 0.97, -2.02), Vector3.UP)
	_feed.render_target_update_mode = SubViewport.UPDATE_ONCE
