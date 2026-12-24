extends Node3D
## Original chibi cab-over model: large cab, short wooden bed, toy tyres.
## Photographs guide geometry only; no source pixels, logos or plates are used.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const PAINT := Color("#d4dce0")
const PAINT_SHADE := Color("#b9bec2")
const RUBBER := Color("#25292b")
const DARK := Color("#343c41")
const SEAL := Color("#2d373b")
const GLASS := Color("#334e68")
const GLASS_LIGHT := Color("#7799ad")
const METAL := Color("#888e8a")
const CHROME := Color("#b0b4b1")
const AMBER := Color("#e6a13f")
const CLEAR := Color("#dce7dc")
const RED := Color("#a7262c")
const WOOD := Color("#553526")
const WOOD_LIGHT := Color("#6d4a30")
const ROPE := Color("#b09b69")
const FRONT_Z: float = -1.60
const REAR_Z: float = 1.60
const CAB_BACK: float = 0.10
const CAB_HEIGHT: float = 2.20
const BED_LENGTH: float = 1.40
const FRONT_AXLE: float = -0.95
const REAR_AXLE: float = 0.95
const TYRE_RADIUS: float = 0.425
const TYRE_WIDTH: float = 0.35
const HALF_TRACK: float = 0.775
const MAX_FALLEN: int = 3
const FALLEN_LIFETIME: float = 6.0
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")
var _paint=Builder.new()
var _trim=Builder.new()
var _glazing=Builder.new()
var _brake_light: StandardMaterial3D
var _reverse_light: StandardMaterial3D
var _metal=Builder.new()
var _load=Builder.new()
var _sprung := Node3D.new()
var _bunches: Array[MeshInstance3D] = []
var _straps: Array[MeshInstance3D] = []
var _fallen: Array[RigidBody3D] = []
var _lean := Vector2.ZERO
var _lean_velocity := Vector2.ZERO
var _hubs: Array[Node3D] = []
var _heights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _probe := PhysicsRayQueryParameters3D.new()
var _wheels: Array[Node3D]=[]
var _steering_pivots: Array[Node3D]=[]
var _rng:=RandomNumberGenerator.new()
var _body: CharacterBody3D
var _drive: VehicleDrive

func _ready() -> void:
	_rng.seed=10008
	_body=get_parent() as CharacterBody3D
	_drive=_body.get_parent() as VehicleDrive if _body!=null else null
	_probe.collision_mask = WorldLayers.ROAD | WorldLayers.TERRAIN
	_sprung.name = "Suspension"
	add_child(_sprung)
	if _drive != null:
		_drive.cargo.lost.connect(_drop_bunch)
		_drive.cargo.restored.connect(_reset_suspension)
	_build_chassis()
	_build_cab()
	_build_front()
	_build_sides()
	_build_bed()
	_build_bananas()
	var paint_mesh: MeshInstance3D=_emit(_paint,"CabAndPaint",_sprung,0.79)
	var weathered:=ShaderMaterial.new()
	weathered.shader=preload("res://game/vehicles/cab_paint.gdshader")
	paint_mesh.material_override=weathered
	_emit(_trim,"RubberAndTrim",_sprung,0.94)
	_emit(_glazing,"GlazingAndLenses",_sprung,0.28)
	_emit(_metal,"SteelAndRims",_sprung,0.52,0.15)
	_emit(_load,"WoodBed",_sprung,0.88)
	_build_wheels()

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

func _build_chassis() -> void:
	# The visible underframe starts at 0.35 m above the road. The collision
	# hull still reaches the contact plane, as required by CharacterBody3D.
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.49,0.46,0),Vector3(0.13,0.15,2.95),DARK)
		for z: float in [FRONT_AXLE,REAR_AXLE]:
			_metal.rod(Vector3(side*0.12,TYRE_RADIUS,z),Vector3(side*HALF_TRACK,TYRE_RADIUS,z),0.075,METAL)
		_trim.box(Vector3(side*0.81,0.40,0.02),Vector3(0.27,0.10,0.40),RUBBER)
		_metal.box(Vector3(side*0.62,0.53,0.0),Vector3(0.35,0.33,0.42),DARK.lightened(0.08))
		_trim.box(Vector3(side*0.76,0.50,REAR_AXLE+0.46),Vector3(0.29,0.30,0.05),RUBBER)
		# Bed supports and triangular braces, visible in the model sheet.
		_metal.rod(Vector3(side*0.66,0.56,0.30),Vector3(side*0.66,1.12,0.60),0.042,DARK)
		_metal.rod(Vector3(side*0.66,0.56,1.33),Vector3(side*0.66,1.12,1.11),0.042,DARK)
	_trim.box(Vector3(0,0.52,0),Vector3(0.51,0.30,0.83),DARK)
	for z: float in [FRONT_AXLE,REAR_AXLE]:
		_trim.box(Vector3(0,0.45,z),Vector3(1.46,0.20,0.20),DARK)
	_trim.box(Vector3(0,0.50,1.42),Vector3(1.20,0.16,0.14),DARK)

func _cab_ring(y: float,half: float,front: float,rear: float,bevel: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-half+bevel,y,front),Vector3(half-bevel,y,front),
		Vector3(half,y,front+bevel),Vector3(half,y,rear-bevel),
		Vector3(half-bevel,y,rear),Vector3(-half+bevel,y,rear),
		Vector3(-half,y,rear-bevel),Vector3(-half,y,front+bevel)])

func _build_cab() -> void:
	# Shape matches the front/side silhouette: gently curved white corners,
	# a nearly upright windshield and a wide, shallow sheet-metal apron.
	var rows: Array[PackedVector3Array]=[
		_cab_ring(0.98,0.95,-1.550,CAB_BACK,0.085),
		_cab_ring(1.06,0.95,-1.550,CAB_BACK,0.085),
		_cab_ring(2.03,0.925,-1.345,CAB_BACK-0.025,0.10),
		_cab_ring(2.13,0.90,-1.315,CAB_BACK-0.052,0.10),
		_cab_ring(CAB_HEIGHT,0.84,-1.25,CAB_BACK-0.10,0.115)]
	for i: int in range(rows.size()-1):
		for j: int in range(8):
			var k: int=(j+1)%8
			var a: Vector3=rows[i][j]
			var b: Vector3=rows[i][k]
			var normal: Vector3=(a+b)*0.5-Vector3(0,a.y,-0.75)
			_paint.quad(a,b,rows[i+1][k],rows[i+1][j],PAINT.lightened(float(i)*0.009),normal)
	_paint.face(rows[-1],PAINT,Vector3.UP)
	_paint.face(rows[0],PAINT_SHADE,Vector3.DOWN)
	# Fascia projects into the compact bumper, keeping the wheel notch open.
	_paint.box(Vector3(0,0.76,-1.505),Vector3(1.72,0.44,0.09),PAINT)
	_paint.box(Vector3(0,0.74,0.055),Vector3(1.73,0.48,0.09),PAINT_SHADE)
	for side: int in [-1,1]:
		var outward:=Vector3(float(side),0,-1).normalized()
		_paint.quad(Vector3(side*0.86,0.54,-1.55),Vector3(side*0.95,0.53,-1.465),Vector3(side*0.95,0.98,-1.465),Vector3(side*0.86,0.98,-1.55),PAINT,outward)
		_paint.quad(Vector3(side*0.86,0.54,-1.55),Vector3(side*0.95,0.53,-1.465),Vector3(side*0.89,0.35,-1.48),Vector3(side*0.85,0.35,-1.55),PAINT_SHADE,outward)
	# Gasket and subdued glass; largely hidden by the tall cargo as specified.
	_trim.box(Vector3(0,1.56,0.097),Vector3(1.41,0.55,0.016),SEAL)
	_glazing.box(Vector3(0,1.56,0.108),Vector3(1.33,0.47,0.006),GLASS)
	_glazing.quad(Vector3(-0.65,1.71,0.114),Vector3(0.65,1.64,0.114),
		Vector3(0.65,1.79,0.114),Vector3(-0.65,1.79,0.114),GLASS.lerp(GLASS_LIGHT,0.23),Vector3.BACK)
	for x: float in [-0.46,0.0,0.46]:
		_paint.rod(Vector3(x,2.192,-1.13),Vector3(x,2.192,-0.13),0.008,PAINT_SHADE,6)

func _glass_z(y: float) -> float:
	return -1.550+(y-1.06)*0.205/0.97

func _windshield(builder: RefCounted, points: PackedVector2Array, offset: float, color: Color) -> void:
	var vertices:=PackedVector3Array()
	for p: Vector2 in points:
		vertices.append(Vector3(p.x,p.y,_glass_z(p.y)-offset))
	builder.face(vertices,color,Vector3.FORWARD)

func _lamp_material(builder: RefCounted,label: String,tint: Color,strength: float) -> StandardMaterial3D:
	var lamp:=_emit(builder,label,_sprung,0.32)
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=lamp.material_override as StandardMaterial3D
	material.emission_enabled=true
	material.emission=tint
	material.emission_energy_multiplier=strength
	return material

func _build_lamps() -> void:
	var headlights:=Builder.new()
	var brakes:=Builder.new()
	var reversing:=Builder.new()
	for side: int in [-1,1]:
		headlights.box(Vector3(side*0.655,0.625,-1.577),Vector3(0.24,0.103,0.009),Color("#f1e7c7"))
		brakes.box(Vector3(side*0.65,1.065,1.584),Vector3(0.19,0.12,0.010),RED)
		reversing.box(Vector3(side*0.49,1.065,1.584),Vector3(0.082,0.12,0.010),CLEAR)
	_trim.box(Vector3(0,1.91,0.095),Vector3(0.29,0.06,0.028),SEAL)
	brakes.box(Vector3(0,1.91,0.113),Vector3(0.25,0.034,0.009),RED)
	_lamp_material(headlights,"Headlamps",Color("#ffcc83"),0.08)
	_brake_light=_lamp_material(brakes,"BrakeLamps",Color("#ff2e13"),0.0)
	_reverse_light=_lamp_material(reversing,"ReverseLamps",Color("#fff5d8"),0.0)

func _update_lamps() -> void:
	var reversing: bool = _drive.signed_speed_mps() < -0.10
	var braking: bool = _drive.brake_input() > 0.04 and not reversing
	_brake_light.emission_energy_multiplier = 1.65 if braking else 0.0
	_reverse_light.emission_energy_multiplier = 1.25 if reversing else 0.0

func _build_front() -> void:
	_build_lamps()
	# The actual glass is 1.50 x 0.90 m in front projection. It is a separate
	# mesh so its geometry can be measured by the dimension smoke test.
	_windshield(_trim,PackedVector2Array([Vector2(-0.73,1.065),Vector2(0.73,1.065),
		Vector2(0.79,1.13),Vector2(0.78,1.95),Vector2(0.70,2.025),
		Vector2(-0.70,2.025),Vector2(-0.78,1.95),Vector2(-0.79,1.13)]),0.014,SEAL)
	var glass:=Builder.new()
	_windshield(glass,PackedVector2Array([Vector2(-0.69,1.095),Vector2(0.69,1.095),
		Vector2(0.75,1.15),Vector2(0.74,1.935),Vector2(0.67,1.995),
		Vector2(-0.67,1.995),Vector2(-0.74,1.935),Vector2(-0.75,1.15)]),0.021,GLASS)
	_emit(glass,"WindshieldGlass",_sprung,0.30)
	# Broad, subtle transparent-looking reflection and dashboard silhouettes.
	_windshield(_glazing,PackedVector2Array([Vector2(-0.68,1.85),Vector2(0.68,1.94),
		Vector2(0.66,1.99),Vector2(-0.66,1.99)]),0.026,GLASS.lerp(GLASS_LIGHT,0.20))
	_windshield(_glazing,PackedVector2Array([Vector2(-0.68,1.16),Vector2(-0.46,1.16),
		Vector2(-0.03,1.985),Vector2(-0.20,1.985)]),0.027,GLASS.lerp(GLASS_LIGHT,0.15))
	for side: int in [-1,1]:
		var x: float=side*0.34
		_windshield(_glazing,PackedVector2Array([Vector2(x-0.19,1.13),Vector2(x+0.19,1.13),
			Vector2(x+0.15,1.42),Vector2(x+0.10,1.49),
			Vector2(x-0.10,1.49),Vector2(x-0.15,1.42)]),0.030,GLASS.darkened(0.22))
	_windshield(_glazing,PackedVector2Array([Vector2(-0.68,1.105),Vector2(0.68,1.105),
		Vector2(0.62,1.21),Vector2(-0.62,1.21)]),0.033,GLASS.darkened(0.35))
	for i: int in range(12):
		var a: float=TAU*float(i)/12.0
		var b: float=TAU*float(i+1)/12.0
		var c:=Vector2(0.34,1.30)
		_windshield(_glazing,PackedVector2Array([c+Vector2(cos(a),sin(a))*0.096,c+Vector2(cos(b),sin(b))*0.096,
			c+Vector2(cos(b),sin(b))*0.118,c+Vector2(cos(a),sin(a))*0.118]),0.035,GLASS.darkened(0.40))
	# Slim wipers at the base, divided radiator and squat rectangular lamps.
	for side: int in [-1,1]:
		var y0: float=1.135
		var y1: float=1.19
		_trim.rod(Vector3(side*0.26,y0,_glass_z(y0)-0.055),Vector3(side*0.46,y1,_glass_z(y1)-0.05),0.013,RUBBER)
		_trim.rod(Vector3(side*0.46,y1,_glass_z(y1)-0.05),Vector3(side*0.03,y1+0.035,_glass_z(y1+0.035)-0.05),0.014,RUBBER)
		_trim.box(Vector3(side*0.655,0.625,-1.559),Vector3(0.43,0.167,0.026),SEAL)
		_glazing.box(Vector3(side*0.655,0.625,-1.575),Vector3(0.32,0.128,0.012),CLEAR.darkened(0.08))
		_glazing.box(Vector3(side*0.825,0.625,-1.575),Vector3(0.071,0.128,0.012),AMBER)
		for i: int in range(3):
			_metal.box(Vector3(side*0.655,0.58+float(i)*0.043,-1.583),Vector3(0.225,0.006,0.003),METAL.lightened(0.1))
	_trim.box(Vector3(0,0.675,-1.56),Vector3(0.72,0.145,0.021),SEAL)
	for i: int in range(2):
		_metal.box(Vector3(0,0.643+float(i)*0.069,-1.574),Vector3(0.66,0.012,0.008),METAL.darkened(0.35))
	# White bumper with subtly beveled end caps and blank registration.
	_paint.box(Vector3(0,0.4325,-1.531),Vector3(1.90,0.165,0.138),PAINT_SHADE)
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.75,0.426,-1.585),Vector3(0.14,0.044,0.010),DARK.darkened(0.1))
	_trim.box(Vector3(0,0.430,-1.598),Vector3(0.40,0.09,0.004),PAINT_SHADE.darkened(0.12))
	_metal.box(Vector3(0,0.430,-1.600),Vector3(0.35,0.075,0.006),Color("#d3ccba"))

func _side_x(y: float) -> float:
	return lerpf(0.95,0.925,clampf((y-1.06)/0.97,0.0,1.0))

func _side_polygon(builder: RefCounted,side: int,polygon: PackedVector2Array,color: Color,offset: float=0.0) -> void:
	var ids: PackedInt32Array=Geometry2D.triangulate_polygon(polygon)
	for i: int in range(0,ids.size(),3):
		var a: Vector2=polygon[ids[i]]
		var b: Vector2=polygon[ids[i+1]]
		var c: Vector2=polygon[ids[i+2]]
		builder.tri(Vector3(side*(_side_x(a.y)+offset),a.y,a.x),Vector3(side*(_side_x(b.y)+offset),b.y,b.x),Vector3(side*(_side_x(c.y)+offset),c.y,c.x),color,Vector3.RIGHT*side)

func _build_sides() -> void:
	for side: int in [-1,1]:
		var radius: float=TYRE_RADIUS+0.052
		var outline:=PackedVector2Array([Vector2(-1.465,0.35),Vector2(FRONT_AXLE-radius,0.35)])
		for i: int in range(15):
			var a: float=PI-PI*float(i)/14.0
			outline.append(Vector2(FRONT_AXLE+cos(a)*radius,TYRE_RADIUS+sin(a)*radius))
		outline.append_array([Vector2(FRONT_AXLE+radius,0.35),Vector2(0.045,0.35),Vector2(0.015,1.02),Vector2(-1.465,1.02)])
		_side_polygon(_paint,side,outline,PAINT)
		# Wheel well lip. It remains at the sheet's 0.95 m half-width.
		for i: int in range(16):
			var a: float=PI*float(i)/16.0
			var b: float=PI*float(i+1)/16.0
			var x: float=side*0.95
			var inner: float=TYRE_RADIUS+0.025
			var outer: float=TYRE_RADIUS+0.072
			_paint.quad(Vector3(x,TYRE_RADIUS+sin(a)*inner,FRONT_AXLE+cos(a)*inner),
				Vector3(x,TYRE_RADIUS+sin(b)*inner,FRONT_AXLE+cos(b)*inner),
				Vector3(x,TYRE_RADIUS+sin(b)*outer,FRONT_AXLE+cos(b)*outer),
				Vector3(x,TYRE_RADIUS+sin(a)*outer,FRONT_AXLE+cos(a)*outer),PAINT_SHADE,Vector3.RIGHT*side)
		# Large side window: stepped lower front quarter and vertical rear edge.
		_side_polygon(_trim,side,PackedVector2Array([Vector2(-1.43,1.14),Vector2(-1.22,1.96),Vector2(-0.12,1.96),
			Vector2(-0.055,1.89),Vector2(-0.055,1.38),Vector2(-0.60,1.38),Vector2(-0.91,1.14)]),SEAL,0.010)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.38,1.19),Vector2(-1.18,1.915),Vector2(-0.15,1.915),
			Vector2(-0.105,1.87),Vector2(-0.105,1.43),Vector2(-0.62,1.43),Vector2(-0.94,1.19)]),GLASS,0.017)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.32,1.28),Vector2(-1.17,1.90),Vector2(-1.02,1.90),Vector2(-1.16,1.28)]),GLASS.lerp(GLASS_LIGHT,0.17),0.021)
		_side_polygon(_trim,side,PackedVector2Array([Vector2(-0.30,1.43),Vector2(-0.285,1.43),Vector2(-0.285,1.91),Vector2(-0.30,1.91)]),SEAL,0.023)
		# Panel seams run around the door and beneath the glass.
		_trim.rod(Vector3(side*0.950,0.48,-0.38),Vector3(side*0.950,0.65,-0.30),0.006,PAINT_SHADE.darkened(0.22))
		_trim.rod(Vector3(side*0.949,0.65,-0.30),Vector3(side*0.946,0.65,0.04),0.006,PAINT_SHADE.darkened(0.22))
		_trim.rod(Vector3(side*0.950,0.65,0.04),Vector3(side*0.925,1.92,0.04),0.006,PAINT_SHADE.darkened(0.22))
		_trim.box(Vector3(side*0.951,1.15,-0.18),Vector3(0.028,0.052,0.17),RUBBER)
		_metal.box(Vector3(side*0.962,1.15,-0.18),Vector3(0.008,0.015,0.11),DARK)
		# Large mirrors are functional-looking detail outside nominal body width.
		_trim.rod(Vector3(side*0.94,1.25,-1.33),Vector3(side*1.10,1.32,-1.33),0.024,DARK)
		_trim.rod(Vector3(side*0.94,1.70,-1.25),Vector3(side*1.10,1.63,-1.33),0.024,DARK)
		_trim.box(Vector3(side*1.10,1.49,-1.33),Vector3(0.15,0.34,0.15),RUBBER)
		_glazing.box(Vector3(side*1.10,1.49,-1.25),Vector3(0.11,0.28,0.009),GLASS_LIGHT.darkened(0.20))

func _wood_grain(origin: Vector3, along: Vector3, normal: Vector3, plank: int) -> void:
	for mark: int in range(7):
		var phase: float=float(9*plank+mark)
		var center: Vector3=origin+along*(0.105*float(mark-3))+Vector3.UP*sin(phase*3.7)*0.052
		var span: Vector3=along*(0.115+cos(phase*2.7)*0.038)
		var shade: Color=WOOD.darkened(0.10) if mark%3!=0 else WOOD_LIGHT.lightened(0.18)
		_load.tri(center-span,center+span,center+Vector3.UP*0.011,shade,normal)

func _build_bed() -> void:
	# Exterior wood dimensions: 1.90 m wide, 1.40 m long, 0.70 m boards.
	var center_z: float=0.90
	_metal.box(Vector3(0,1.15,center_z),Vector3(1.82,0.10,BED_LENGTH),DARK)
	for i: int in range(7):
		_load.box(Vector3(-0.78+float(i)*0.26,1.23,center_z),Vector3(0.25,0.06,1.32),WOOD)
	for side: int in [-1,1]:
		for i: int in range(3):
			var y: float=1.305+0.22*float(i)
			_load.box(Vector3(side*0.895,y,center_z),Vector3(0.09,0.21,1.30),WOOD_LIGHT.lerp(WOOD,float(i)*0.10))
			_wood_grain(Vector3(side*0.941,y,center_z),Vector3.BACK*1.36,Vector3.RIGHT*side,i)
		_load.box(Vector3(side*0.895,1.88,center_z),Vector3(0.11,0.04,1.40),WOOD_LIGHT)
		for z: float in [0.255,1.545]:
			_load.box(Vector3(side*0.895,1.53,z),Vector3(0.11,0.66,0.11),WOOD.darkened(0.07))
			for y: float in [1.32,1.78]:
				_metal.box(Vector3(side*0.944,y,z),Vector3(0.012,0.067,0.10),DARK)
				_metal.rod(Vector3(side*0.953,y,z),Vector3(side*0.960,y,z),0.014,METAL,6)
		for i: int in range(14):
			var a: float=PI*float(i)/14.0
			var b: float=PI*float(i+1)/14.0
			var r: float=TYRE_RADIUS+0.06
			var p:=Vector3(side*0.95,TYRE_RADIUS+sin(a)*r,REAR_AXLE+cos(a)*r)
			var q:=Vector3(side*0.95,TYRE_RADIUS+sin(b)*r,REAR_AXLE+cos(b)*r)
			_trim.quad(p,q,Vector3(side*0.65,q.y,q.z),Vector3(side*0.65,p.y,p.z),DARK,Vector3.UP+Vector3.RIGHT*side*0.2)
	for z: float in [0.245,1.555]:
		for i: int in range(3):
			var y: float=1.305+0.22*float(i)
			_load.box(Vector3(0,y,z),Vector3(1.68,0.21,0.09),WOOD_LIGHT.lerp(WOOD,float(i)*0.10))
			if z>1.0:
				_wood_grain(Vector3(0,y,z+0.046),Vector3.RIGHT*1.65,Vector3.BACK,i)
		_load.box(Vector3(0,1.88,z),Vector3(1.68,0.04,0.09),WOOD_LIGHT)
	for side: int in [-1,1]:
		_metal.box(Vector3(side*0.70,1.29,1.584),Vector3(0.075,0.17,0.026),DARK)
		_trim.box(Vector3(side*0.61,1.065,1.558),Vector3(0.35,0.17,0.044),RUBBER)
		_glazing.box(Vector3(side*0.81,1.065,1.585),Vector3(0.067,0.12,0.012),AMBER)
	_trim.box(Vector3(0,0.975,1.54),Vector3(1.78,0.105,0.12),DARK)
	_metal.box(Vector3(0,0.975,1.603),Vector3(0.34,0.075,0.006),Color("#d3ccba"))

func _build_bananas() -> void:
	# Six discrete physical bunches, with a full heap of thick, curved fruit.
	# Front pairs are taller as in the sheet, rear pair keeps the chase view.
	for i: int in range(CargoLoad.CAPACITY):
		var row: int=int(i/2.0)
		var center:=Vector3(-0.39 if i%2==0 else 0.39,1.26+0.035*float(2-row),0.48+float(row)*0.42)
		var builder:=Builder.new()
		_bunch(builder,Vector3.ZERO,i in [2,5],float(i)*0.81,1.13-0.065*float(row))
		var fruit:=_emit(builder,"Bunch%d" % i,_sprung,0.83)
		fruit.position=center
		_bunches.append(fruit)
	for z: float in [0.67,1.22]:
		var strap:=Builder.new()
		var p:=PackedVector3Array([Vector3(-0.944,1.63,z),Vector3(-0.86,1.90,z),Vector3(-0.60,2.14,z),
			Vector3(-0.24,2.29,z),Vector3(0.24,2.29,z),Vector3(0.60,2.14,z),Vector3(0.86,1.90,z),Vector3(0.944,1.63,z)])
		var rs:=PackedFloat32Array()
		rs.resize(p.size())
		rs.fill(0.016)
		strap.tube(p,rs,ROPE,7)
		_straps.append(_emit(strap,"Strap%d" % _straps.size(),_sprung,0.92))
	var lashing:=Builder.new()
	var lengthwise:=PackedVector3Array([Vector3(-0.14,1.82,0.22),Vector3(-0.14,2.15,0.40),
		Vector3(-0.14,2.35,0.68),Vector3(-0.14,2.25,1.10),Vector3(-0.14,2.08,1.39),Vector3(-0.14,1.80,1.57)])
	var rs:=PackedFloat32Array()
	rs.resize(lengthwise.size())
	rs.fill(0.016)
	lashing.tube(lengthwise,rs,ROPE.darkened(0.06),7)
	_straps.append(_emit(lashing,"Lashing",_sprung,0.92))

func _bunch(fruit: RefCounted,center: Vector3,gold: bool,offset: float,height: float) -> void:
	var lean:=Vector3(cos(offset)*0.06,0,sin(offset)*0.035)
	fruit.tube(PackedVector3Array([center,center+Vector3.UP*(height-0.10)+lean,center+Vector3.UP*height+lean]),PackedFloat32Array([0.048,0.043,0.034]),Color("#727b3c"),7)
	for layer: int in range(6):
		var t: float=float(layer)/5.0
		var y: float=0.09+t*(height-0.30)
		var length: float=0.36-0.07*absf(t-0.45)
		var count: int=7-layer%2
		for j: int in range(count):
			var angle: float=offset+TAU*float(j)/float(count)+float(layer)*0.32
			var dir:=Vector3(cos(angle),0,sin(angle)*0.66)
			var origin: Vector3=center+Vector3.UP*y+lean*t
			var points:=PackedVector3Array([origin+dir*0.025,origin+dir*0.08-Vector3.UP*0.064,origin+dir*(length*0.48)-Vector3.UP*0.055,
				origin+dir*(length*0.85)+Vector3.UP*0.010,origin+dir*length+Vector3.UP*0.14])
			var color: Color=Color("#96b53c").lerp(Color("#438233"),_rng.randf_range(0.0,0.70))
			if gold:
				color=Color("#dabb3d").lerp(Color("#eac94a"),_rng.randf_range(0.0,0.6))
			fruit.tube(points,PackedFloat32Array([0.02,0.067,0.063,0.043,0.017]),color,8)
			fruit.rod(points[-1],points[-1]+Vector3.UP*0.014,0.014,Color("#5c5131"),5)

func _build_wheels() -> void:
	# Precisely 0.85 m outside diameter and 0.35 m section width.
	var templates: Dictionary[int,Node3D]={}
	for axle: float in [FRONT_AXLE,REAR_AXLE]:
		for side: int in [-1,1]:
			var pivot:=Node3D.new()
			pivot.name=("Front" if axle==FRONT_AXLE else "Rear")+("Left" if side<0 else "Right")
			pivot.position=Vector3(side*HALF_TRACK,TYRE_RADIUS,axle)
			_hubs.append(pivot)
			add_child(pivot)
			var wheel: Node3D=(templates[side].duplicate() as Node3D) if templates.has(side) else Node3D.new()
			wheel.name="Wheel"
			pivot.add_child(wheel)
			_wheels.append(wheel)
			if axle==FRONT_AXLE:
				_steering_pivots.append(pivot)
			if templates.has(side):
				continue
			templates[side]=wheel
			var rubber:=Builder.new()
			var half: float=TYRE_WIDTH*0.5
			rubber.tube(PackedVector3Array([Vector3(-half,0,0),Vector3(-0.16,0,0),Vector3(-0.115,0,0),Vector3(0.115,0,0),Vector3(0.16,0,0),Vector3(half,0,0)]),
				PackedFloat32Array([0.33,0.385,TYRE_RADIUS,TYRE_RADIUS,0.385,0.33]),RUBBER,24,false)
			# Hollow tyre faces: sidewall annuli meet the steel rim rather
			# than covering it with a coplanar end cap.
			for face_side: int in [-1,1]:
				for i: int in range(24):
					var a: float=TAU*float(i)/24.0
					var b: float=TAU*float(i+1)/24.0
					var x: float=float(face_side)*half
					var ra:=Vector3(0,cos(a),sin(a))
					var rb:=Vector3(0,cos(b),sin(b))
					var center:=Vector3(x,0,0)
					rubber.quad(center+ra*0.33,center+rb*0.33,center+rb*0.256,center+ra*0.256,RUBBER,Vector3.RIGHT*face_side)
			for i: int in range(24):
				var angle: float=TAU*float(i)/24.0
				var radial:=Vector3(0,cos(angle),sin(angle))
				var tangent:=Vector3(0,-sin(angle),cos(angle))
				var center: Vector3=radial*(TYRE_RADIUS-0.004)
				for edge: int in [-1,1]:
					var a: Vector3=center+Vector3.RIGHT*float(edge)*0.14
					var b: Vector3=center+Vector3.RIGHT*float(edge)*0.02+tangent*0.043
					rubber.quad(a,b,b-tangent*0.036,a-tangent*0.035,DARK.darkened(0.24),radial)
			_emit(rubber,"Tyre",wheel,0.98)
			var rim:=Builder.new()
			# Deep centre and recessed steel wheel; maximum width stays within tyre.
			for j: int in range(24):
				var a: float=TAU*float(j)/24.0
				var b: float=TAU*float(j+1)/24.0
				var ra:=Vector3(0,cos(a),sin(a))
				var rb:=Vector3(0,cos(b),sin(b))
				var outer:=Vector3(side*0.174,0,0)
				var inner:=Vector3(side*0.158,0,0)
				rim.quad(outer+ra*0.258,outer+rb*0.258,inner+rb*0.215,inner+ra*0.215,METAL,Vector3.RIGHT*side)
			rim.rod(Vector3(side*0.140,0,0),Vector3(side*0.158,0,0),0.215,METAL.darkened(0.13),24)
			for i: int in range(6):
				var a: float=TAU*float(i)/6.0
				var p:=Vector3(side*0.160,cos(a)*0.145,sin(a)*0.145)
				rim.rod(p,p+Vector3(side*0.003,0,0),0.027,DARK,8)
				var lug:=Vector3(side*0.161,cos(a)*0.081,sin(a)*0.081)
				rim.rod(lug,lug+Vector3(side*0.004,0,0),0.018,CHROME,6)
			rim.rod(Vector3(side*0.164,0,0),Vector3(side*0.175,0,0),0.066,CHROME,16)
			_emit(rim,"SteelRim",wheel,0.46,0.22)


func _physics_process(delta: float) -> void:
	if _body==null or _drive==null:return
	_update_lamps()
	# Wheel roll follows actual signed movement rather than commanded speed.
	var forward: Vector3=-_body.global_basis.z
	var signed_speed: float=_body.get_real_velocity().dot(forward)
	_update_suspension(delta)
	for wheel: Node3D in _wheels:wheel.rotate_x(-signed_speed/TYRE_RADIUS*delta)
	for pivot: Node3D in _steering_pivots:
		pivot.rotation.y=lerp_angle(pivot.rotation.y,-_drive.steering_input()*0.43,1.0-exp(-12.0*delta))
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
		if complete:
			var foot: Vector3 = transform * Vector3(hub.position.x, 0, hub.position.z)
			travel = clampf((_heights[i] - foot.y) / basis.y.y, -0.095, 0.06)
		hub.position.y = lerpf(hub.position.y, TYRE_RADIUS + travel, 1.0 - exp(-32.0 * delta))

func _update_suspension(delta: float) -> void:
	var cfg: VehicleConfig = _drive.config
	var fill: float = float(_drive.cargo.count()) / CargoLoad.CAPACITY
	var target := Vector2(_drive.longitudinal_accel_mps2, _drive.lateral_accel_mps2) / 9.81
	target *= lerpf(0.72, 1.0, fill)
	# Exact critically damped spring for a constant target over this tick.
	var omega: float = cfg.suspension_rate
	var decay: float = exp(-omega * delta)
	var offset: Vector2 = _lean - target
	var step: Vector2 = (_lean_velocity + omega * offset) * delta
	_lean = target + (offset + step) * decay
	_lean_velocity = (_lean_velocity - omega * step) * decay
	_sprung.rotation = Vector3(deg_to_rad(cfg.pitch_degrees) * _lean.x, 0, deg_to_rad(cfg.roll_degrees) * _lean.y)
	# Unsprung wheels stay planted. Rotate the cab and bed about axle height.
	var pivot := Vector3.UP * TYRE_RADIUS
	_sprung.position = pivot - _sprung.basis * pivot - Vector3.UP * (0.014 * fill)
	for i: int in range(_bunches.size()):
		var bunch: MeshInstance3D = _bunches[i]
		if not bunch.visible:
			continue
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

func _drop_bunch(slot: int, side: float) -> void:
	var fruit: MeshInstance3D = _bunches[slot]
	fruit.hide()
	# Slack ropes settle on the wood once the adjacent rows are empty.
	for i: int in range(_straps.size()):
		var supported: bool = false
		for j: int in range(_bunches.size()):
			if _bunches[j].visible and (i == 2 or (i == 0 and j < 4) or (i == 1 and j >= 2)):
				supported = true
		var stretch: float = 1.0 if supported else 0.12
		_straps[i].scale.y = stretch
		_straps[i].position.y = 1.80 * (1.0 - stretch)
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
	transform = Transform3D.IDENTITY
	_sprung.transform = Transform3D.IDENTITY
	for fruit: MeshInstance3D in _bunches:
		fruit.rotation = Vector3.ZERO
		fruit.show()
	for strap: MeshInstance3D in _straps:
		strap.transform = Transform3D.IDENTITY
	for pivot: Node3D in _hubs:
		pivot.position.y = TYRE_RADIUS
		pivot.rotation.y = 0.0
	for wheel: Node3D in _wheels:
		wheel.rotation.x = 0.0
	reset_physics_interpolation()
