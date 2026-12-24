extends Node3D
## Original chibi cab-over model: large cab, short wooden bed, toy tyres.
## Photographs guide geometry only; no source pixels, logos or plates are used.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const PAINT := Color("#dce0e2")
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
const WOOD_LIGHT := Color("#704524")
const ROPE := Color("#b09b69")
const FRONT_Z: float = -1.76
const REAR_Z: float = 1.76
const CAB_BACK: float = 0.055
const FRONT_AXLE: float = -0.81
const REAR_AXLE: float = 0.79
const TYRE_RADIUS: float = 0.59
const HALF_TRACK: float = 0.765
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
	# Tiny ladder frame, short wheelbase, axle housings and running boards.
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.49,0.54,0),Vector3(0.15,0.18,3.10),DARK)
		for z: float in [FRONT_AXLE,REAR_AXLE]:
			_metal.rod(Vector3(side*0.12,TYRE_RADIUS,z),Vector3(side*HALF_TRACK,TYRE_RADIUS,z),0.075,METAL)
		_trim.box(Vector3(side*0.81,0.43,-0.05),Vector3(0.27,0.13,0.38),RUBBER)
		_metal.box(Vector3(side*0.64,0.61,0.10),Vector3(0.35,0.34,0.40),DARK.lightened(0.08))
		_trim.box(Vector3(side*0.76,0.65,REAR_AXLE+0.64),Vector3(0.29,0.35,0.055),RUBBER)
	_trim.box(Vector3(0,0.61,0),Vector3(0.51,0.31,1.0),DARK)
	_trim.box(Vector3(0,0.50,FRONT_AXLE),Vector3(1.46,0.20,0.20),DARK)
	_trim.box(Vector3(0,0.50,REAR_AXLE),Vector3(1.46,0.20,0.20),DARK)

func _cab_ring(y: float,half: float,front: float,rear: float,bevel: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-half+bevel,y,front),Vector3(half-bevel,y,front),
		Vector3(half,y,front+bevel),Vector3(half,y,rear-bevel),
		Vector3(half-bevel,y,rear),Vector3(-half+bevel,y,rear),
		Vector3(-half,y,rear-bevel),Vector3(-half,y,front+bevel)])

func _build_cab() -> void:
	# Super-deformed, tall cab with broad bevels and a forward-sloping windscreen.
	var rows: Array[PackedVector3Array]=[
		_cab_ring(1.25,0.93,-1.69,CAB_BACK,0.12),
		_cab_ring(1.43,0.93,-1.71,CAB_BACK,0.12),
		_cab_ring(2.40,0.90,-1.49,CAB_BACK-0.045,0.14),
		_cab_ring(2.55,0.79,-1.38,CAB_BACK-0.14,0.15)]
	for i: int in range(rows.size()-1):
		for j: int in range(8):
			var k: int=(j+1)%8
			var a: Vector3=rows[i][j]
			var b: Vector3=rows[i][k]
			var normal: Vector3=(a+b)*0.5-Vector3(0,a.y,-0.75)
			_paint.quad(a,b,rows[i+1][k],rows[i+1][j],PAINT.lightened(float(i)*0.015),normal)
	_paint.face(rows[-1],PAINT,Vector3.UP)
	_paint.face(rows[0],PAINT_SHADE,Vector3.DOWN)
	# Front apron; never covers the tyres at the sides.
	_paint.box(Vector3(0,0.91,-1.62),Vector3(1.59,0.70,0.13),PAINT)
	_paint.box(Vector3(0,0.91,0.015),Vector3(1.65,0.70,0.09),PAINT_SHADE)
	# Faceted wrap joins the front apron and carved side sections into
	# a single closed outer body, including both lower bumper corners.
	for side: int in [-1,1]:
		var outward:=Vector3(float(side),0,-1).normalized()
		_paint.quad(Vector3(side*0.795,0.57,-1.685),Vector3(side*0.93,0.64,-1.57),Vector3(side*0.93,1.25,-1.57),Vector3(side*0.795,1.25,-1.685),PAINT,outward)
		_paint.quad(Vector3(side*0.825,0.56,-1.56),Vector3(side*0.825,0.46,-1.66),Vector3(side*0.91,0.47,-1.66),Vector3(side*0.93,0.58,-1.53),PAINT_SHADE,outward)
	# Big rear pane, black gasket and two seat backs.
	_trim.box(Vector3(0,1.96,0.044),Vector3(1.43,0.64,0.025),SEAL)
	_glazing.box(Vector3(0,1.96,0.061),Vector3(1.34,0.55,0.009),GLASS)
	for side: int in [-1,1]:
		_glazing.box(Vector3(side*0.34,1.81,0.071),Vector3(0.26,0.27,0.01),GLASS.darkened(0.40))
	_glazing.quad(Vector3(-0.65,2.12,0.078),Vector3(0.65,2.05,0.078),
		Vector3(0.65,2.20,0.078),Vector3(-0.65,2.20,0.078),GLASS.lerp(GLASS_LIGHT,0.38),Vector3.BACK)
	for x: float in [-0.47,0.0,0.47]:
		_paint.rod(Vector3(x,2.55,-1.22),Vector3(x,2.55,-0.20),0.013,PAINT_SHADE,6)

func _front_poly(builder: RefCounted,points: Array[Vector2],z: float,color: Color) -> void:
	var poly:=PackedVector3Array()
	for p: Vector2 in points:
		poly.append(Vector3(p.x,p.y,z))
	builder.face(poly,color,Vector3.FORWARD)

func _windshield(builder: RefCounted, points: PackedVector2Array, offset: float, color: Color) -> void:
	var vertices:=PackedVector3Array()
	for p: Vector2 in points:
		vertices.append(Vector3(p.x,p.y,-1.71+(p.y-1.43)*0.22/0.97-offset))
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
		headlights.box(Vector3(side*0.64,0.81,-1.738),Vector3(0.24,0.15,0.010),Color("#ffe6ae"))
		brakes.box(Vector3(side*0.66,1.10,1.752),Vector3(0.18,0.09,0.014),RED)
		reversing.box(Vector3(side*0.49,1.10,1.753),Vector3(0.09,0.09,0.014),CLEAR)
	_trim.box(Vector3(0,2.30,0.030),Vector3(0.31,0.07,0.04),SEAL)
	brakes.box(Vector3(0,2.30,0.057),Vector3(0.27,0.049,0.018),RED)
	_lamp_material(headlights,"Headlamps",Color("#ffb347"),0.54)
	_brake_light=_lamp_material(brakes,"BrakeLamps",Color("#ff2e13"),0.0)
	_reverse_light=_lamp_material(reversing,"ReverseLamps",Color("#fff5d8"),0.0)

func _update_lamps() -> void:
	var reversing: bool = _drive.signed_speed_mps() < -0.10
	var braking: bool = _drive.brake_input() > 0.04 and not reversing
	_brake_light.emission_energy_multiplier = 1.65 if braking else 0.0
	_reverse_light.emission_energy_multiplier = 1.25 if reversing else 0.0

func _build_front() -> void:
	_build_lamps()
	# Glass dominates the face: chunky black gasket, faceted blue reflection,
	# two clearly visible wipers, no logo or manufacturer plate.
	_windshield(_trim,PackedVector2Array([Vector2(-0.74,1.47),Vector2(0.74,1.47),
		Vector2(0.80,1.56),Vector2(0.78,2.28),Vector2(0.69,2.38),
		Vector2(-0.69,2.38),Vector2(-0.78,2.28),Vector2(-0.80,1.56)]),0.018,SEAL)
	_windshield(_glazing,PackedVector2Array([Vector2(-0.70,1.52),Vector2(0.70,1.52),
		Vector2(0.75,1.58),Vector2(0.73,2.26),Vector2(0.65,2.33),
		Vector2(-0.65,2.33),Vector2(-0.73,2.26),Vector2(-0.75,1.58)]),0.026,GLASS)
	_windshield(_glazing,PackedVector2Array([Vector2(-0.70,2.12),Vector2(0.70,2.25),
		Vector2(0.65,2.32),Vector2(-0.65,2.32)]),0.033,GLASS.lerp(GLASS_LIGHT,0.34))
	_windshield(_glazing,PackedVector2Array([Vector2(-0.68,1.59),Vector2(-0.42,1.59),
		Vector2(0.01,2.31),Vector2(-0.18,2.31)]),0.035,GLASS.lerp(GLASS_LIGHT,0.38))
	# Low-poly silhouettes are painted within the opaque tinted glazing.
	# These suggest two seats, dashboard and steering wheel without glass sorting.
	for side: int in [-1,1]:
		var x: float=side*0.34
		_windshield(_glazing,PackedVector2Array([Vector2(x-0.18,1.56),Vector2(x+0.18,1.56),Vector2(x+0.13,1.86),Vector2(x+0.095,1.94),Vector2(x-0.095,1.94),Vector2(x-0.13,1.86)]),0.039,GLASS.darkened(0.23))
	_windshield(_glazing,PackedVector2Array([Vector2(-0.68,1.53),Vector2(0.68,1.53),Vector2(0.61,1.66),Vector2(-0.61,1.66)]),0.044,GLASS.darkened(0.32))
	for i: int in range(12):
		var a: float=TAU*float(i)/12.0
		var b: float=TAU*float(i+1)/12.0
		var inner: float=0.105
		var outer: float=0.130
		_windshield(_glazing,PackedVector2Array([Vector2(0.34,1.70)+Vector2(cos(a),sin(a))*inner,Vector2(0.34,1.70)+Vector2(cos(b),sin(b))*inner,Vector2(0.34,1.70)+Vector2(cos(b),sin(b))*outer,Vector2(0.34,1.70)+Vector2(cos(a),sin(a))*outer]),0.048,GLASS.darkened(0.49))
	for side: int in [-1,1]:
		_trim.rod(Vector3(side*0.34,1.50,-1.722),Vector3(side*0.49,1.59,-1.698),0.022,RUBBER)
		_trim.rod(Vector3(side*0.49,1.59,-1.698),Vector3(side*0.04,1.65,-1.685),0.022,RUBBER)
		_trim.box(Vector3(side*0.65,0.81,-1.712),Vector3(0.40,0.23,0.033),SEAL)
		_glazing.box(Vector3(side*0.64,0.81,-1.729),Vector3(0.32,0.18,0.018),CLEAR)
		_glazing.box(Vector3(side*0.78,0.81,-1.741),Vector3(0.085,0.18,0.015),AMBER)
		_trim.box(Vector3(side*0.62,0.57,-1.735),Vector3(0.19,0.085,0.016),RUBBER)
		_glazing.box(Vector3(side*0.62,0.57,-1.745),Vector3(0.13,0.05,0.012),AMBER)
	_trim.box(Vector3(0,1.08,-1.70),Vector3(1.11,0.105,0.03),SEAL)
	for i: int in range(3):
		_metal.box(Vector3(0,1.045+float(i)*0.035,-1.722),Vector3(1.01,0.012,0.008),METAL.darkened(0.26))
	_paint.box(Vector3(0,0.57,-1.65),Vector3(1.82,0.20,0.17),PAINT_SHADE)
	_trim.box(Vector3(0,0.43,-1.68),Vector3(1.19,0.13,0.12),DARK)
	_trim.box(Vector3(0,0.57,-1.746),Vector3(0.42,0.10,0.015),RUBBER)
	_metal.box(Vector3(0,0.57,-1.758),Vector3(0.36,0.074,0.012),Color("#d3ccba"))

func _side_x(y: float) -> float:
	return lerpf(0.93,0.90,clampf((y-1.43)/0.97,0.0,1.0))

func _side_polygon(builder: RefCounted,side: int,polygon: PackedVector2Array,color: Color,offset: float=0.0) -> void:
	var ids: PackedInt32Array=Geometry2D.triangulate_polygon(polygon)
	for i: int in range(0,ids.size(),3):
		var a: Vector2=polygon[ids[i]]
		var b: Vector2=polygon[ids[i+1]]
		var c: Vector2=polygon[ids[i+2]]
		builder.tri(Vector3(side*(_side_x(a.y)+offset),a.y,a.x),Vector3(side*(_side_x(b.y)+offset),b.y,b.x),Vector3(side*(_side_x(c.y)+offset),c.y,c.x),color,Vector3.RIGHT*side)

func _build_sides() -> void:
	for side: int in [-1,1]:
		var radius: float=TYRE_RADIUS+0.09
		# Door outline has an actual semicircular notch for the fat front wheel.
		var outline:=PackedVector2Array([Vector2(-1.57,0.64),Vector2(FRONT_AXLE-radius,0.64)])
		for i: int in range(13):
			var a: float=PI-PI*float(i)/12.0
			outline.append(Vector2(FRONT_AXLE+cos(a)*radius,TYRE_RADIUS+sin(a)*radius))
		outline.append_array([Vector2(FRONT_AXLE+radius,0.64),Vector2(0.015,0.65),Vector2(0.015,1.29),Vector2(-1.57,1.29)])
		_side_polygon(_paint,side,outline,PAINT)
		for i: int in range(12):
			var a: float=PI*float(i)/12.0
			var b: float=PI*float(i+1)/12.0
			var x: float=side*0.948
			var inner: float=TYRE_RADIUS+0.04
			var outer: float=TYRE_RADIUS+0.12
			_paint.quad(Vector3(x,TYRE_RADIUS+sin(a)*inner,FRONT_AXLE+cos(a)*inner),
				Vector3(x,TYRE_RADIUS+sin(b)*inner,FRONT_AXLE+cos(b)*inner),
				Vector3(x,TYRE_RADIUS+sin(b)*outer,FRONT_AXLE+cos(b)*outer),
				Vector3(x,TYRE_RADIUS+sin(a)*outer,FRONT_AXLE+cos(a)*outer),PAINT_SHADE,Vector3.RIGHT*side)
		_side_polygon(_trim,side,PackedVector2Array([Vector2(-1.57,1.52),Vector2(-1.34,2.34),Vector2(-0.13,2.34),Vector2(-0.035,2.22),Vector2(-0.035,1.71),Vector2(-0.35,1.52)]),SEAL,0.018)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.51,1.58),Vector2(-1.29,2.28),Vector2(-0.17,2.28),Vector2(-0.095,2.19),Vector2(-0.095,1.75),Vector2(-0.37,1.58)]),GLASS,0.027)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.43,1.71),Vector2(-1.25,2.26),Vector2(-1.07,2.26),Vector2(-1.25,1.65)]),GLASS.lerp(GLASS_LIGHT,0.33),0.034)
		_trim.rod(Vector3(side*0.945,1.48,-1.53),Vector3(side*0.945,1.36,-1.41),0.009,DARK)
		_trim.rod(Vector3(side*0.951,1.36,-0.03),Vector3(side*0.932,2.19,-0.03),0.009,DARK)
		_trim.box(Vector3(side*0.949,1.40,-0.19),Vector3(0.052,0.064,0.19),RUBBER)
		_metal.box(Vector3(side*0.979,1.40,-0.19),Vector3(0.02,0.018,0.12),METAL)
		_trim.rod(Vector3(side*0.93,1.63,-1.39),Vector3(side*1.12,1.76,-1.40),0.044,DARK)
		_trim.box(Vector3(side*1.12,1.91,-1.41),Vector3(0.16,0.31,0.16),RUBBER)
		_glazing.box(Vector3(side*1.12,1.91,-1.305),Vector3(0.125,0.25,0.014),GLASS_LIGHT)
		_glazing.box(Vector3(side*0.947,1.32,-1.50),Vector3(0.027,0.045,0.09),AMBER)
		# Chips and ochre mud, in addition to procedural weathering shader.
		for i: int in range(7):
			var z: float=_rng.randf_range(-1.55,-0.07)
			var y: float=_rng.randf_range(1.26,1.46)
			_side_polygon(_paint,side,PackedVector2Array([Vector2(z-0.04,y),Vector2(z,y-0.025),Vector2(z+0.05,y+0.015)]),Color("#bdad91"),0.013)

func _wood_grain(origin: Vector3, along: Vector3, normal: Vector3, plank: int) -> void:
	for mark: int in range(7):
		var phase: float=float(9*plank+mark)
		var center: Vector3=origin+along*(0.11*float(mark-3))+Vector3.UP*sin(phase*3.7)*0.042
		var span: Vector3=along*(0.11+cos(phase*2.7)*0.038)
		var shade: Color=WOOD.darkened(0.18) if mark%3!=0 else WOOD_LIGHT.lightened(0.2)
		_load.tri(center-span,center+span,center+Vector3.UP*0.012,shade,normal)

func _build_bed() -> void:
	# Short, high-sided wooden crate. Brown planks, iron corner plates, no white
	# cargo side panels: the cab and the cargo material are visibly distinct.
	var center_z: float=0.9
	_metal.box(Vector3(0,1.16,center_z),Vector3(1.86,0.15,1.60),DARK)
	for i: int in range(7):
		_load.box(Vector3(-0.78+float(i)*0.26,1.24,center_z),Vector3(0.25,0.085,1.55),WOOD)
	for side: int in [-1,1]:
		for i: int in range(3):
			var y: float=1.35+0.153*float(i)
			_load.box(Vector3(side*0.89,y,center_z),Vector3(0.105,0.145,1.58),WOOD_LIGHT.lerp(WOOD,float(i)*0.13))
			_wood_grain(Vector3(side*0.947,y,center_z),Vector3.BACK*1.55,Vector3.RIGHT*side,i)
		_load.box(Vector3(side*0.89,1.74,center_z),Vector3(0.13,0.065,1.64),WOOD_LIGHT)
		for z: float in [0.12,1.67]:
			_load.box(Vector3(side*0.93,1.48,z),Vector3(0.12,0.58,0.12),WOOD.darkened(0.11))
			for y: float in [1.29,1.67]:
				_metal.box(Vector3(side*1.0,y,z),Vector3(0.025,0.08,0.13),DARK)
				_metal.rod(Vector3(side*1.019,y,z),Vector3(side*1.027,y,z),0.019,METAL,6)
		# Faceted rear mudguard follows the tyre rather than floating.
		for i: int in range(12):
			var a: float=PI*float(i)/12.0
			var b: float=PI*float(i+1)/12.0
			var r: float=TYRE_RADIUS+0.065
			var p:=Vector3(side*0.995,TYRE_RADIUS+sin(a)*r,REAR_AXLE+cos(a)*r)
			var q:=Vector3(side*0.995,TYRE_RADIUS+sin(b)*r,REAR_AXLE+cos(b)*r)
			_trim.quad(p,q,Vector3(side*0.65,q.y,q.z),Vector3(side*0.65,p.y,p.z),DARK,Vector3.UP+Vector3.RIGHT*side*0.2)
	for z: float in [0.12,1.67]:
		for i: int in range(3):
			var y: float=1.35+0.153*float(i)
			_load.box(Vector3(0,y,z),Vector3(1.76,0.145,0.09),WOOD_LIGHT.lerp(WOOD,float(i)*0.13))
			if z>1.0:
				_wood_grain(Vector3(0,y,z+0.048),Vector3.RIGHT*1.65,Vector3.BACK,i)
		_load.box(Vector3(0,1.74,z),Vector3(1.88,0.065,0.115),WOOD_LIGHT)
	for side: int in [-1,1]:
		_metal.box(Vector3(side*0.70,1.26,1.724),Vector3(0.09,0.19,0.031),DARK)
		_trim.box(Vector3(side*0.61,1.10,1.734),Vector3(0.38,0.15,0.04),RUBBER)
		_glazing.box(Vector3(side*0.66,1.10,1.751),Vector3(0.24,0.11,0.013),RED)
		_glazing.box(Vector3(side*0.81,1.10,1.751),Vector3(0.07,0.11,0.013),AMBER)
	_trim.box(Vector3(0,1.06,1.66),Vector3(1.80,0.13,0.16),DARK)
	_metal.box(Vector3(0,1.07,1.751),Vector3(0.34,0.085,0.017),Color("#d3ccba"))

func _build_bananas() -> void:
	# Keep the six independent gameplay slots. Fruit meshes are smaller but
	# generous and readable above the wooden rails, with individual stems.
	for i: int in range(CargoLoad.CAPACITY):
		var center:=Vector3(-0.40 if i%2==0 else 0.40,1.27,0.46+floorf(float(i)/2.0)*0.43)
		var builder:=Builder.new()
		_bunch(builder,Vector3.ZERO,i in [0,2,5],float(i)*0.81)
		var fruit:=_emit(builder,"Bunch%d" % i,_sprung,0.83)
		fruit.position=center
		_bunches.append(fruit)
	for z: float in [0.59,1.17]:
		var strap:=Builder.new()
		var p:=PackedVector3Array([Vector3(-0.96,1.53,z),Vector3(-0.86,1.76,z),Vector3(-0.60,1.97,z),Vector3(-0.24,2.06,z),Vector3(0.24,2.06,z),Vector3(0.60,1.97,z),Vector3(0.86,1.76,z),Vector3(0.96,1.53,z)])
		var rs:=PackedFloat32Array()
		rs.resize(p.size())
		rs.fill(0.020)
		strap.tube(p,rs,ROPE,7)
		_straps.append(_emit(strap,"Strap%d" % _straps.size(),_sprung,0.92))
	var lashing:=Builder.new()
	var lengthwise:=PackedVector3Array([Vector3(-0.14,1.60,0.11),Vector3(-0.14,1.88,0.30),Vector3(-0.14,2.10,0.65),Vector3(-0.14,2.10,1.18),Vector3(-0.14,1.89,1.52),Vector3(-0.14,1.60,1.70)])
	var rs:=PackedFloat32Array()
	rs.resize(lengthwise.size())
	rs.fill(0.018)
	lashing.tube(lengthwise,rs,ROPE.darkened(0.06),7)
	_straps.append(_emit(lashing,"Lashing",_sprung,0.92))

func _bunch(fruit: RefCounted,center: Vector3,gold: bool,offset: float) -> void:
	fruit.tube(PackedVector3Array([center,center+Vector3(0,0.83,0),center+Vector3(0.025,0.95,0.015)]),PackedFloat32Array([0.048,0.039,0.025]),Color("#727b3c"),7)
	for layer: int in range(6):
		var y: float=0.10+float(layer)*0.118
		var length: float=0.36-0.026*absf(layer-2.5)
		var count: int=8-layer%2
		for j: int in range(count):
			var angle: float=offset+TAU*float(j)/float(count)+float(layer)*0.31
			var dir:=Vector3(cos(angle),0,sin(angle)*0.80)
			var origin: Vector3=center+Vector3.UP*y
			var points:=PackedVector3Array([origin+dir*0.04,origin+dir*0.10-Vector3.UP*0.030,origin+dir*(length*0.55)-Vector3.UP*0.017,origin+dir*(length*0.85)+Vector3.UP*0.046,origin+dir*length+Vector3.UP*0.12])
			var color: Color=Color("#b9d540").lerp(Color("#4b8c2f"),_rng.randf_range(0.0,0.72))
			if gold:
				color=Color("#f8ce46").lerp(Color("#dca13a"),_rng.randf_range(0.0,0.5))
			fruit.tube(points,PackedFloat32Array([0.022,0.054,0.055,0.039,0.014]),color,8)
			fruit.rod(points[-1],points[-1]+Vector3.UP*0.013,0.012,Color("#5c5131"),5)

func _build_wheels() -> void:
	# Four chunky toy tyres. Radius used in roll equals visual contact radius.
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
			rubber.tube(PackedVector3Array([Vector3(-0.175,0,0),Vector3(-0.16,0,0),Vector3(-0.11,0,0),Vector3(0.11,0,0),Vector3(0.16,0,0),Vector3(0.175,0,0)]),
				PackedFloat32Array([0.47,0.53,TYRE_RADIUS,TYRE_RADIUS,0.53,0.47]),RUBBER,20)
			for i: int in range(20):
				var angle: float=TAU*float(i)/20.0
				var radial:=Vector3(0,cos(angle),sin(angle))
				var tangent:=Vector3(0,-sin(angle),cos(angle))
				var center: Vector3=radial*(TYRE_RADIUS-0.008)
				for edge: int in [-1,1]:
					var a: Vector3=center+Vector3.RIGHT*float(edge)*0.14
					var b: Vector3=center+Vector3.RIGHT*float(edge)*0.02+tangent*0.09
					rubber.quad(a,b,b-tangent*0.055,a-tangent*0.064,DARK.darkened(0.36),radial)
			_emit(rubber,"Tyre",wheel,0.98)
			var rim:=Builder.new()
			rim.tube(PackedVector3Array([Vector3(side*0.176,0,0),Vector3(side*0.199,0,0),Vector3(side*0.208,0,0)]),PackedFloat32Array([0.347,0.347,0.29]),METAL,18)
			rim.rod(Vector3(side*0.208,0,0),Vector3(side*0.215,0,0),0.276,DARK,18)
			rim.rod(Vector3(side*0.215,0,0),Vector3(side*0.228,0,0),0.234,METAL.darkened(0.13),18)
			for i: int in range(6):
				var a: float=TAU*float(i)/6.0
				var p:=Vector3(side*0.230,cos(a)*0.18,sin(a)*0.18)
				rim.rod(p,p+Vector3(side*0.012,0,0),0.041,DARK,8)
				var lug:=Vector3(side*0.230,cos(a)*0.10,sin(a)*0.10)
				rim.rod(lug,lug+Vector3(side*0.019,0,0),0.023,CHROME,6)
			rim.rod(Vector3(side*0.230,0,0),Vector3(side*0.254,0,0),0.09,CHROME,12)
			_emit(rim,"SteelRim",wheel,0.48,0.18)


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
		_straps[i].position.y = 1.60 * (1.0 - stretch)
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
