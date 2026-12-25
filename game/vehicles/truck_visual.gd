extends Node3D
## Suspension, steering, lamps and detachable loads. Geometry is built once
## by the three components below in metres relative to the contact plane.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Gear = preload("res://game/vehicles/truck_running_gear.gd")
const Cab = preload("res://game/vehicles/truck_cab_geometry.gd")
const Cargo = preload("res://game/vehicles/truck_cargo_geometry.gd")
const ContactShadow = preload("res://game/vehicles/truck_contact_shadow.gd")
const FRONT_AXLE: float = Gear.FRONT
const REAR_AXLE: float = Gear.REAR
const TYRE_RADIUS: float = Gear.RADIUS
const HALF_TRACK: float = Gear.TRACK_CENTER
var _gear := Gear.new()
var _road_shadow := ContactShadow.new()
const MAX_FALLEN: int = 3
const FALLEN_LIFETIME: float = 6.0
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")
var _trim=Builder.new()
var _brake_light: StandardMaterial3D
var _reverse_light: StandardMaterial3D
var _metal=Builder.new()
var _sprung := Node3D.new()
var _bunches: Array[MeshInstance3D] = []
var _bunch_origins: Array[Vector3] = []
var _straps: Array[MeshInstance3D] = []
var _fallen: Array[RigidBody3D] = []
var _lean := Vector2.ZERO
var _lean_velocity := Vector2.ZERO
var _hubs: Array[Node3D] = []
var _heights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _wheel_velocity := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _probe := PhysicsRayQueryParameters3D.new()
var _wheels: Array[Node3D]=[]
var _body: CharacterBody3D
var _drive: VehicleDrive

func _ready() -> void:
	_body=get_parent() as CharacterBody3D
	_drive=_body.get_parent() as VehicleDrive if _body!=null else null
	_probe.collision_mask = WorldLayers.ROAD | WorldLayers.TERRAIN
	_sprung.name = "Suspension"
	add_child(_sprung)
	if _drive != null:
		_drive.cargo.lost.connect(_drop_bunch)
		_drive.cargo.restored.connect(_reset_suspension)
		_drive.cargo.load_changed.connect(_sync_cargo)
	_gear.build(self)
	_road_shadow.name = "RoadContactShadow"
	add_child(_road_shadow)
	_road_shadow.build()
	Cab.new().build(self)
	Cargo.new().build(self)
	for bunch: MeshInstance3D in _bunches:
		_bunch_origins.append(bunch.position)
	_emit(_trim, "RubberAndTrim", _sprung, 0.86)
	_emit(_metal, "SteelAndRims", _sprung, 0.52, 0.15)

func _material(roughness: float,metallic: float=0.0) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=roughness
	m.metallic=metallic
	return m

func _emit(builder: RefCounted,label: String,parent: Node3D,roughness: float,metallic: float=0) -> MeshInstance3D:
	var mesh: ArrayMesh=builder.mesh()
	var instance:=MeshInstance3D.new()
	instance.name=label
	instance.mesh=mesh
	instance.material_override=_material(roughness,metallic)
	parent.add_child(instance)
	return instance

func _lamp_material(builder: RefCounted,label: String,tint: Color,strength: float) -> StandardMaterial3D:
	var lamp:=_emit(builder,label,_sprung,0.32)
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=lamp.material_override as StandardMaterial3D
	material.emission_enabled=true
	material.emission=tint
	material.emission_energy_multiplier=strength
	return material

func _update_lamps() -> void:
	var reversing: bool = _drive.signed_speed_mps() < -0.10
	var braking: bool = _drive.brake_input() > 0.04 and not reversing
	_brake_light.emission_energy_multiplier = 1.65 if braking else 0.0
	_reverse_light.emission_energy_multiplier = 1.25 if reversing else 0.0

func _physics_process(delta: float) -> void:
	if _body==null or _drive==null:return
	_update_lamps()
	# Wheel roll follows actual signed movement rather than commanded speed.
	var forward: Vector3=-_body.global_basis.z
	var signed_speed: float=_body.get_real_velocity().dot(forward)
	_update_suspension(delta)
	for wheel: Node3D in _wheels:wheel.rotate_x(-signed_speed/TYRE_RADIUS*delta)
	_gear.steer(_drive.steering_input(), delta, deg_to_rad(_drive.config.physical.max_wheel_angle_degrees))
	_align_to_road(delta)

func _align_to_road(delta: float) -> void:
	# Solve a support plane across both axles instead of following whichever
	# triangle happens to touch the collider. The chassis itself stays upright.
	var target: Basis = Basis.IDENTITY
	var offset: float = 0.0
	var complete: bool = _body.is_on_floor()
	if complete:
		var space := _body.get_world_3d().direct_space_state
		for i: int in range(_hubs.size()):
			var hub: Vector3 = _hubs[i].position
			var sample: Vector3 = _body.to_global(Vector3(hub.x, 0, hub.z))
			_probe.from = sample + Vector3.UP * 0.86
			_probe.to = sample - Vector3.UP * 1.6
			var hit: Dictionary = space.intersect_ray(_probe)
			if hit.is_empty():
				complete = false
				break
			_heights[i] = hit.position.y - sample.y + 0.008
	if complete:
		var front: float = (_heights[0] + _heights[1]) * 0.5
		var rear: float = (_heights[2] + _heights[3]) * 0.5
		var dx: float = (_heights[1] + _heights[3] - _heights[0] - _heights[2]) / (4.0 * HALF_TRACK)
		var dz: float = (rear - front) / (REAR_AXLE - FRONT_AXLE)
		var up := Vector3(-clampf(dx, -0.4, 0.4), 1.0, -clampf(dz, -0.6, 0.6)).normalized()
		target = Basis.looking_at(Vector3.FORWARD.slide(up).normalized(), up)
		offset = clampf(front - FRONT_AXLE * dz, -0.52, 0.12)
	elif _body.is_on_floor():
		var normal: Vector3 = _body.global_basis.inverse() * _body.get_floor_normal()
		target = Basis.looking_at(Vector3.FORWARD.slide(normal).normalized(), normal)
	# Follow the surface immediately enough to keep tyre travel small.
	basis = basis.orthonormalized().slerp(target, 1.0 - exp(-18.0 * delta))
	position.y = lerpf(position.y, offset, 1.0 - exp(-26.0 * delta))
	for i: int in range(_hubs.size()):
		var hub: Node3D = _hubs[i]
		var travel: float = 0.0
		var max_travel: float = VehicleTerrain.wheel_travel(_drive.config.physical, i, _drive.road_state.zone_damage[VehicleRoadState.Zone.UNDERBODY])
		if complete:
			var foot: Vector3 = transform * Vector3(hub.position.x, 0, hub.position.z)
			travel = clampf((_heights[i] - foot.y) / basis.y.y, -max_travel, max_travel * 0.632)
		var spring: Vector2 = VehicleTerrain.wheel_spring(_drive.config.physical.road, hub.position.y - TYRE_RADIUS, _wheel_velocity[i], travel, max_travel, delta)
		hub.position.y = TYRE_RADIUS + spring.x
		_wheel_velocity[i] = spring.y
	_road_shadow.follow_ground(_hubs, TYRE_RADIUS, complete)

func _update_suspension(delta: float) -> void:
	var cfg: VehicleConfig = _drive.config
	var fill: float = float(_drive.cargo.count()) / CargoLoad.CAPACITY
	var target: Vector2 = VehicleDynamics.suspension_target(cfg.physical, _drive.centre_of_mass_m, _drive.longitudinal_accel_mps2, _drive.lateral_accel_mps2)
	target *= lerpf(0.72, 1.0, fill)
	# Exact critically damped spring for a constant target over this tick.
	var spring_ratio: float = (cfg.physical.front_spring_n_m + cfg.physical.rear_spring_n_m) / 143000.0
	var omega: float = cfg.suspension_rate * sqrt(spring_ratio * cfg.empty_mass_kg / _drive.mass_kg())
	var decay: float = exp(-omega * delta)
	var offset: Vector2 = _lean - target
	var step: Vector2 = (_lean_velocity + omega * offset) * delta
	_lean = target + (offset + step) * decay
	_lean_velocity = (_lean_velocity - omega * step) * decay
	var roll: float = deg_to_rad(cfg.roll_degrees) * _lean.y
	if _drive.road_state.rollover_side != 0.0:
		roll = lerp_angle(_sprung.rotation.z, deg_to_rad(75.0) * _drive.road_state.rollover_side, 1.0 - exp(-4.0 * delta))
	_sprung.rotation = Vector3(deg_to_rad(cfg.pitch_degrees) * _lean.x, 0, roll)
	# Unsprung wheels stay planted. Rotate the cab and bed about axle height.
	var pivot := Vector3.UP * TYRE_RADIUS
	_sprung.position = pivot - _sprung.basis * pivot - Vector3.UP * VehicleDynamics.compression_m(cfg.physical, _drive.cargo_mass_kg(), VehicleDynamics.front_load_fraction(cfg.physical, _drive.centre_of_mass_m, 0.0))
	for i: int in range(_bunches.size()):
		var bunch: MeshInstance3D = _bunches[i]
		if not bunch.visible:
			continue
		bunch.position.x = _bunch_origins[i].x + _drive.road_state.load_drift_m * 0.6
		var sway: float = 0.11 + 0.017 * float(i % 3)
		var rest: float = -0.07 if i % 2 == 0 else 0.07
		bunch.rotation.x = lerpf(bunch.rotation.x, _lean.x * sway, 1.0 - exp(-(7.0 + i) * delta))
		bunch.rotation.z = lerpf(bunch.rotation.z, rest + _lean.y * sway, 1.0 - exp(-(6.0 + i) * delta))
	for i: int in range(_fallen.size() - 1, -1, -1):
		var fallen: RigidBody3D = _fallen[i]
		var ttl: float = float(fallen.get_meta(&"ttl")) - delta
		if ttl <= 0.0:
			_remove_fallen(i)
		else:
			fallen.set_meta(&"ttl", ttl)

func _sync_cargo() -> void:
	for slot: int in range(_bunches.size()):
		_bunches[slot].visible = _drive.cargo.is_occupied(slot)
	_update_straps()

func _update_straps() -> void:
	# Slack ropes settle on the wood once the adjacent rows are empty.
	for i: int in range(_straps.size()):
		var supported: bool = false
		for j: int in range(_bunches.size()):
			if _bunches[j].visible and (i == 2 or (i == 0 and j < 4) or (i == 1 and j >= 2)):
				supported = true
		var stretch: float = 1.0 if supported else 0.12
		_straps[i].scale.y = stretch
		_straps[i].position.y = 1.46 * (1.0 - stretch)

func _drop_bunch(slot: int, side: float) -> void:
	var fruit: MeshInstance3D = _bunches[slot]
	fruit.hide()
	_update_straps()
	if _fallen.size() >= MAX_FALLEN:
		_remove_fallen(0)
	var loose := RigidBody3D.new()
	loose.name = "Fallen%d" % slot
	loose.top_level = true
	loose.mass = _drive.config.bunch_mass_kg
	loose.collision_layer = 0
	loose.collision_mask = WorldLayers.STATIC_MASK
	loose.continuous_cd = true
	loose.set_meta(&"ttl", FALLEN_LIFETIME)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.32
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	loose.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = fruit.mesh
	mesh.material_override = fruit.material_override
	mesh.position = Vector3.DOWN * 0.46
	loose.add_child(mesh)
	_drive.add_child(loose)
	loose.global_transform = fruit.global_transform.translated_local(Vector3.UP * 0.46)
	loose.reset_physics_interpolation()
	loose.linear_velocity = _body.velocity * 0.72 + _body.global_basis.x * side * 3.7 + Vector3.UP * 3.35
	loose.angular_velocity = Vector3(1.7, side, -side * 4.0)
	_fallen.append(loose)

func _remove_fallen(index: int) -> void:
	_fallen[index].queue_free()
	_fallen.remove_at(index)

func _reset_suspension() -> void:
	while not _fallen.is_empty():
		_remove_fallen(_fallen.size() - 1)
	_lean = Vector2.ZERO
	_lean_velocity = Vector2.ZERO
	_wheel_velocity.fill(0.0)
	transform = Transform3D.IDENTITY
	_road_shadow.hide()
	_sprung.transform = Transform3D.IDENTITY
	for slot: int in range(_bunches.size()):
		var fruit: MeshInstance3D = _bunches[slot]
		fruit.rotation = Vector3.ZERO
		fruit.position = _bunch_origins[slot]
		fruit.show()
	for strap: MeshInstance3D in _straps:
		strap.transform = Transform3D.IDENTITY
	_gear.reset_steering()
	for pivot: Node3D in _hubs:
		pivot.position.y = TYRE_RADIUS
		pivot.rotation.y = 0.0
	for wheel: Node3D in _wheels:
		wheel.rotation.x = 0.0
	reset_physics_interpolation()
