extends Node3D
## Shared fleet presentation. Art scripts build only meshes and labels; this
## component owns wheel pivots, steering, roll and support-plane alignment.
const ContactShadow = preload("res://game/vehicles/truck_contact_shadow.gd")
@export var art_script: Script
@export var wheel_art_script: Script
@export var style: String = "bus"
@export var body_length_m: float = 4.5
@export var body_width_m: float = 2.4
@export var body_height_m: float = 3.4
@export var front_z: float = -1.05
@export var rear_z: float = 0.95
@export var track_center: float = 1.17
@export var wheel_radius: float = 0.60
@export var wheel_half_width: float = 0.30
var _drive: VehicleDrive
var _body: CharacterBody3D
var _sprung := Node3D.new()
var _hubs: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _heights := PackedFloat32Array([0,0,0,0])
var _wheel_velocity := PackedFloat32Array([0,0,0,0])
var _probe := PhysicsRayQueryParameters3D.new()
var _shadow := ContactShadow.new()
var _lean := Vector2.ZERO
var _lean_velocity := Vector2.ZERO

func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	_drive = _body.get_parent() as VehicleDrive
	_sprung.name = "Suspension"
	add_child(_sprung)
	if art_script != null:
		art_script.new().build(_sprung)
	_probe.collision_mask = WorldLayers.ROAD | WorldLayers.TERRAIN
	for i: int in range(4):
		var hub := Node3D.new()
		hub.name = ["FrontLeft","FrontRight","RearLeft","RearRight"][i]
		hub.position = Vector3((-1.0 if i % 2 == 0 else 1.0)*track_center, wheel_radius, front_z if i < 2 else rear_z)
		add_child(hub)
		_hubs.append(hub)
		var wheel := Node3D.new()
		wheel.name = "Wheel"
		hub.add_child(wheel)
		_wheels.append(wheel)
		if wheel_art_script != null:
			wheel_art_script.new().build(wheel, wheel_radius, wheel_half_width, style)
	_shadow.name = "RoadContactShadow"
	add_child(_shadow)
	_shadow.build(Vector2(track_center*2+wheel_half_width*2+0.12, body_length_m+0.10), Vector2(wheel_half_width*2+0.15, wheel_radius*2+0.1))
	_drive.cargo.restored.connect(_reset_visual)
	_reset_visual()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_drive):
		return
	var cfg: VehicleConfig = _drive.config
	var p: VehiclePhysicalProfile = cfg.physical
	var signed_speed: float = _drive.signed_speed_mps()
	for i: int in range(4):
		_wheels[i].rotate_x(-signed_speed / wheel_radius * delta)
		if i < 2:
			_hubs[i].rotation.y = lerp_angle(_hubs[i].rotation.y, -_drive.steering_input()*deg_to_rad(p.max_wheel_angle_degrees), 1.0-exp(-cfg.steering_response*delta))
	var target: Vector2 = VehicleDynamics.suspension_target(p, _drive.centre_of_mass_m, _drive.longitudinal_accel_mps2, _drive.lateral_accel_mps2)
	target *= lerpf(0.72, 1.0, _drive.cargo_percent()/100.0)
	var ratio: float = (p.front_spring_n_m+p.rear_spring_n_m)/143000.0
	var omega: float = cfg.suspension_rate * sqrt(ratio*cfg.empty_mass_kg/maxf(_drive.mass_kg(),1.0))
	var decay: float = exp(-omega*delta)
	var offset: Vector2 = _lean-target
	var step: Vector2 = (_lean_velocity+omega*offset)*delta
	_lean=target+(offset+step)*decay
	_lean_velocity=(_lean_velocity-omega*step)*decay
	var roll: float = deg_to_rad(cfg.roll_degrees)*_lean.y
	if _drive.road_state.rollover_side != 0.0:
		roll=lerp_angle(_sprung.rotation.z,deg_to_rad(75.0)*_drive.road_state.rollover_side,1.0-exp(-4.0*delta))
	_sprung.rotation=Vector3(deg_to_rad(cfg.pitch_degrees)*_lean.x,0,roll)
	var pivot := Vector3.UP*wheel_radius
	var compression: float = VehicleDynamics.compression_m(p,_drive.cargo_mass_kg(),VehicleDynamics.front_load_fraction(p,_drive.centre_of_mass_m,0.0))
	var kneel: float = cfg.kneeling_m if _drive.doors_open else 0.0
	_sprung.position=pivot-_sprung.basis*pivot-Vector3.UP*(compression+kneel)
	_align(delta)

func _align(delta: float) -> void:
	var p: VehiclePhysicalProfile = _drive.config.physical
	var target: Basis = Basis.IDENTITY
	var offset: float = 0.0
	var complete: bool = _body.is_on_floor()
	if complete:
		var space := _body.get_world_3d().direct_space_state
		for i: int in range(4):
			var hub: Vector3 = _hubs[i].position
			var sample: Vector3 = _body.to_global(Vector3(hub.x,0,hub.z))
			_probe.from=sample+Vector3.UP*1.1
			_probe.to=sample-Vector3.UP*1.8
			var hit: Dictionary=space.intersect_ray(_probe)
			if hit.is_empty():
				complete=false
				break
			_heights[i]=hit.position.y-sample.y+0.008
	if complete:
		var front: float=(_heights[0]+_heights[1])*0.5
		var rear: float=(_heights[2]+_heights[3])*0.5
		var dx: float=(_heights[1]+_heights[3]-_heights[0]-_heights[2])/(4.0*track_center)
		var dz: float=(rear-front)/(rear_z-front_z)
		var up:=Vector3(-clampf(dx,-0.5,0.5),1,-clampf(dz,-0.65,0.65)).normalized()
		target=Basis.looking_at(Vector3.FORWARD.slide(up).normalized(),up)
		offset=clampf(front-front_z*dz,-0.58,0.18)
	elif _body.is_on_floor():
		var normal: Vector3=_body.global_basis.inverse()*_body.get_floor_normal()
		target=Basis.looking_at(Vector3.FORWARD.slide(normal).normalized(),normal)
	basis=basis.orthonormalized().slerp(target,1.0-exp(-18.0*delta))
	position.y=lerpf(position.y,offset,1.0-exp(-26.0*delta))
	for i: int in range(4):
		var hub: Node3D=_hubs[i]
		var limit: float=VehicleTerrain.wheel_travel(p,i,_drive.road_state.zone_damage[VehicleRoadState.Zone.UNDERBODY])
		var travel: float=0.0
		if complete:
			var foot: Vector3=transform*Vector3(hub.position.x,0,hub.position.z)
			travel=clampf((_heights[i]-foot.y)/maxf(0.2,basis.y.y),-limit,limit*0.632)
		var result:Vector2=VehicleTerrain.wheel_spring(p.road,hub.position.y-wheel_radius,_wheel_velocity[i],travel,limit,delta)
		hub.position.y=wheel_radius+result.x
		_wheel_velocity[i]=result.y
	_shadow.follow_ground(_hubs,wheel_radius,complete)

func _reset_visual() -> void:
	_lean=Vector2.ZERO
	_lean_velocity=Vector2.ZERO
	_wheel_velocity.fill(0)
	transform=Transform3D.IDENTITY
	_sprung.transform=Transform3D.IDENTITY
	for hub: Node3D in _hubs:
		hub.position.y=wheel_radius
		hub.rotation.y=0
	for wheel: Node3D in _wheels:
		wheel.rotation=Vector3.ZERO
	_shadow.hide()
	reset_physics_interpolation()
