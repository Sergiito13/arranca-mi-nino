extends Node3D
## Original, generic cab-over model based on the provided proportions.
## Photographs guide geometry only; no source pixels, logos or plates are used.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const PAINT := Color("#edeae1")
const PAINT_SHADE := Color("#d2d0c3")
const RUBBER := Color("#25292b")
const DARK := Color("#343c41")
const SEAL := Color("#2d373b")
const GLASS := Color("#426b7b")
const GLASS_LIGHT := Color("#7dabb4")
const METAL := Color("#a9b0ad")
const CHROME := Color("#d0d5d0")
const AMBER := Color("#e6a13f")
const CLEAR := Color("#dce7dc")
const RED := Color("#a7262c")
const WOOD := Color("#866041")
const WOOD_LIGHT := Color("#bd9064")
const ROPE := Color("#cebc83")
const FRONT_Z: float = -2.215
const REAR_Z: float = 2.215
const CAB_BACK: float = -0.55
const FRONT_AXLE: float = -1.32
const REAR_AXLE: float = 1.18
const TYRE_RADIUS: float = 0.335
var _paint=Builder.new()
var _trim=Builder.new()
var _glazing=Builder.new()
var _metal=Builder.new()
var _load=Builder.new()
var _sprung := Node3D.new()
var _bunches: Array[MeshInstance3D] = []
var _straps: Array[MeshInstance3D] = []
var _fallen: Array[RigidBody3D] = []
var _lean := Vector2.ZERO
var _lean_velocity := Vector2.ZERO
const MAX_FALLEN: int = 3
const FALLEN_LIFETIME: float = 6.0
var _wheels: Array[Node3D]=[]
var _steering_pivots: Array[Node3D]=[]
var _rng:=RandomNumberGenerator.new()
var _body: CharacterBody3D
var _drive: VehicleDrive

func _ready() -> void:
	_rng.seed=10008
	_body=get_parent() as CharacterBody3D
	_drive=_body.get_parent() as VehicleDrive if _body!=null else null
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
	# Two longitudinal ladder-frame members, axle, suspension and low step.
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.52,0.43,0.0),Vector3(0.14,0.18,4.20),DARK)
		for z: float in [FRONT_AXLE,REAR_AXLE]:
			_metal.rod(Vector3(side*0.19,0.35,z),Vector3(side*0.77,0.35,z),0.065,METAL)
		_trim.box(Vector3(side*0.72,0.43,-0.73),Vector3(0.24,0.11,0.35),RUBBER)
		_metal.box(Vector3(side*0.60,0.48,0.12),Vector3(0.38,0.35,0.61),METAL.darkened(0.16))
		_trim.box(Vector3(side*0.73,0.44,REAR_AXLE+0.38),Vector3(0.23,0.43,0.065),RUBBER)
	_trim.box(Vector3(0,0.41,FRONT_AXLE),Vector3(1.37,0.18,0.13),DARK)
	_trim.box(Vector3(0,0.41,REAR_AXLE),Vector3(1.37,0.18,0.16),DARK)
	_trim.box(Vector3(0,0.49,0.2),Vector3(0.47,0.32,0.83),DARK)

func _cab_ring(y: float,half: float,front: float,rear: float,bevel: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-half+bevel,y,front),Vector3(half-bevel,y,front),
		Vector3(half,y,front+bevel),Vector3(half,y,rear-bevel),
		Vector3(half-bevel,y,rear),Vector3(-half+bevel,y,rear),
		Vector3(-half,y,rear-bevel),Vector3(-half,y,front+bevel)])

func _build_cab() -> void:
	# Band above the front wheel arch, inset roof and forward-raked glass.
	var rows: Array[PackedVector3Array]=[
		_cab_ring(0.88,0.85,-2.19,CAB_BACK,0.085),
		_cab_ring(1.22,0.85,-2.21,CAB_BACK,0.085),
		_cab_ring(1.39,0.84,-2.16,CAB_BACK,0.09),
		_cab_ring(1.94,0.80,-1.89,-0.59,0.095),
		_cab_ring(2.06,0.735,-1.82,-0.65,0.12)]
	for i: int in range(rows.size()-1):
		for j: int in range(8):
			var k: int=(j+1)%8
			var a: Vector3=rows[i][j];var b: Vector3=rows[i][k]
			var c: Vector3=rows[i+1][k];var d: Vector3=rows[i+1][j]
			var normal: Vector3=(a+b)*0.5-Vector3(0,a.y,-1.35)
			_paint.quad(a,b,c,d,PAINT.lightened(float(i)*0.008),normal)
	_paint.face(rows[-1],PAINT,Vector3.UP)
	_paint.face(rows[0],PAINT_SHADE,Vector3.DOWN)
	# Lower front face and white bumper; front and rear wheel space remains open.
	_paint.quad(Vector3(-0.74,0.50,-2.19),Vector3(0.74,0.50,-2.19),Vector3(0.765,0.88,-2.19),Vector3(-0.765,0.88,-2.19),PAINT,Vector3.FORWARD)
	_paint.quad(Vector3(0.76,0.50,CAB_BACK),Vector3(-0.76,0.50,CAB_BACK),Vector3(-0.765,0.88,CAB_BACK),Vector3(0.765,0.88,CAB_BACK),PAINT_SHADE,Vector3.BACK)
	# Rear window (rubber surround and cold glass).
	_trim.quad(Vector3(-0.62,1.42,CAB_BACK+0.012),Vector3(0.62,1.42,CAB_BACK+0.012),Vector3(0.58,1.83,-0.582),Vector3(-0.58,1.83,-0.582),SEAL,Vector3.BACK)
	_glazing.quad(Vector3(-0.56,1.46,CAB_BACK+0.019),Vector3(0.56,1.46,CAB_BACK+0.019),Vector3(0.53,1.79,-0.573),Vector3(-0.53,1.79,-0.573),GLASS.darkened(0.10),Vector3.BACK)
	for side: int in [-1,1]:
		# Rain gutters.
		_metal.rod(Vector3(side*0.77,1.98,-1.77),Vector3(side*0.77,1.98,-0.70),0.018,PAINT_SHADE)

func _front_poly(builder: RefCounted,points: Array[Vector2],z: float,color: Color) -> void:
	var poly:=PackedVector3Array()
	for p: Vector2 in points:poly.append(Vector3(p.x,p.y,z))
	builder.face(poly,color,Vector3.FORWARD)

func _build_front() -> void:
	# Wide sloped windscreen and dark seal, with tapered rounded corners.
	var frame:=PackedVector3Array([
		Vector3(-0.704,1.397,-2.173),Vector3(0.704,1.397,-2.173),
		Vector3(0.735,1.448,-2.148),Vector3(0.658,1.928,-1.907),
		Vector3(0.571,1.953,-1.886),Vector3(-0.571,1.953,-1.886),
		Vector3(-0.658,1.928,-1.907),Vector3(-0.735,1.448,-2.148)])
	_trim.face(frame,SEAL,Vector3.FORWARD)
	var pane:=PackedVector3Array([
		Vector3(-0.661,1.435,-2.167),Vector3(0.661,1.435,-2.167),
		Vector3(0.693,1.466,-2.153),Vector3(0.618,1.900,-1.926),
		Vector3(0.553,1.923,-1.907),Vector3(-0.553,1.923,-1.907),
		Vector3(-0.618,1.900,-1.926),Vector3(-0.693,1.466,-2.153)])
	_glazing.face(pane,GLASS,Vector3.FORWARD)
	# Stylised sky reflection; not a photo texture.
	_glazing.quad(Vector3(-0.63,1.72,-2.041),Vector3(0.58,1.90,-1.949),Vector3(0.55,1.93,-1.929),Vector3(-0.60,1.85,-1.972),GLASS_LIGHT.darkened(0.13),Vector3.FORWARD)
	for side: int in [-1,1]:
		_trim.rod(Vector3(side*0.32,1.395,-2.198),Vector3(side*0.42,1.457,-2.174),0.016,RUBBER)
		_trim.rod(Vector3(side*0.42,1.457,-2.174),Vector3(side*0.06,1.463,-2.157),0.018,RUBBER)
	# Signature broad black horizontal trim below the windscreen.
	_trim.quad(Vector3(-0.765,1.20,-2.224),Vector3(0.765,1.20,-2.224),Vector3(0.765,1.285,-2.207),Vector3(-0.765,1.285,-2.207),SEAL,Vector3.FORWARD)
	# Two wide recessed radiator slots and a plain lower white bumper.
	_front_poly(_trim,[Vector2(-0.47,0.96),Vector2(0.47,0.96),Vector2(0.38,0.78),Vector2(-0.38,0.78)],-2.214,RUBBER)
	_front_poly(_metal,[Vector2(-0.445,0.895),Vector2(0.445,0.895),Vector2(0.432,0.922),Vector2(-0.432,0.922)],-2.221,CHROME)
	_front_poly(_metal,[Vector2(-0.41,0.818),Vector2(0.41,0.818),Vector2(0.395,0.844),Vector2(-0.395,0.844)],-2.222,METAL)
	_paint.box(Vector3(0,0.53,-2.15),Vector3(1.68,0.25,0.13),PAINT_SHADE)
	for side: int in [-1,1]:
		var head: Array[Vector2]=[Vector2(side*0.43,0.73),Vector2(side*0.78,0.72),Vector2(side*0.78,0.97),Vector2(side*0.58,0.97)]
		_front_poly(_trim,head,-2.233,RUBBER)
		_front_poly(_glazing,[Vector2(side*0.47,0.765),Vector2(side*0.755,0.755),Vector2(side*0.755,0.934),Vector2(side*0.59,0.934)],-2.239,CLEAR)
		_front_poly(_glazing,[Vector2(side*0.693,0.758),Vector2(side*0.77,0.75),Vector2(side*0.77,0.93),Vector2(side*0.695,0.93)],-2.242,AMBER)
		for i: int in range(3):
			var x: float=side*(0.515+i*0.05)
			_trim.box(Vector3(x,0.84,-2.244),Vector3(0.007,0.125,0.004),Color("#8da4a1"))
		_front_poly(_trim,[Vector2(side*0.52,0.48),Vector2(side*0.71,0.48),Vector2(side*0.73,0.56),Vector2(side*0.51,0.56)],-2.225,RUBBER)
	# Blank plate holder, no real registration and no manufacturer emblem.
	_trim.box(Vector3(0,0.54,-2.228),Vector3(0.43,0.13,0.025),RUBBER)
	_metal.box(Vector3(0,0.54,-2.244),Vector3(0.37,0.092,0.012),Color("#d3ccba"))

func _side_x(y: float) -> float:
	return lerpf(0.845,0.796,clampf((y-1.39)/0.55,0,1))

func _side_polygon(builder: RefCounted,side: int,polygon: PackedVector2Array,color: Color,offset: float=0.0) -> void:
	var indices: PackedInt32Array=Geometry2D.triangulate_polygon(polygon)
	for i: int in range(0,indices.size(),3):
		var a: Vector2=polygon[indices[i]]
		var b: Vector2=polygon[indices[i+1]]
		var c: Vector2=polygon[indices[i+2]]
		builder.tri(Vector3(side*(_side_x(a.y)+offset),a.y,a.x),Vector3(side*(_side_x(b.y)+offset),b.y,b.x),Vector3(side*(_side_x(c.y)+offset),c.y,c.x),color,Vector3.RIGHT*side)

func _build_sides() -> void:
	for side: int in [-1,1]:
		# Lower door and fender outline cut around the actual front tyre.
		var outline:=PackedVector2Array([Vector2(-2.10,0.50),Vector2(FRONT_AXLE-0.42,0.50)])
		for i: int in range(13):
			var angle: float=PI-PI*float(i)/12.0
			outline.append(Vector2(FRONT_AXLE+cos(angle)*0.417,0.34+sin(angle)*0.432))
		outline.append_array([Vector2(FRONT_AXLE+0.42,0.53),Vector2(-0.61,0.56),Vector2(-0.61,0.90),Vector2(-2.10,0.90)])
		_side_polygon(_paint,side,outline,PAINT)
		# Dark lip and sculpted arch, with silver wheel visible inside.
		for i: int in range(12):
			var a: float=PI*float(i)/12.0
			var b: float=PI*float(i+1)/12.0
			var x: float=side*0.856
			var v1:=Vector3(x,0.34+sin(a)*0.418,FRONT_AXLE+cos(a)*0.413)
			var v2:=Vector3(x,0.34+sin(b)*0.418,FRONT_AXLE+cos(b)*0.413)
			var v3:=Vector3(x,0.34+sin(b)*0.448,FRONT_AXLE+cos(b)*0.445)
			var v4:=Vector3(x,0.34+sin(a)*0.448,FRONT_AXLE+cos(a)*0.445)
			_trim.quad(v1,v2,v3,v4,DARK,Vector3.RIGHT*side)
		# Large tapered side door glazing.
		_side_polygon(_trim,side,PackedVector2Array([Vector2(-2.04,1.33),Vector2(-1.81,1.91),Vector2(-0.78,1.91),Vector2(-0.66,1.81),Vector2(-0.66,1.48)]),SEAL,0.018)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.98,1.385),Vector2(-1.78,1.87),Vector2(-0.82,1.87),Vector2(-0.705,1.79),Vector2(-0.705,1.51)]),GLASS,0.026)
		_side_polygon(_glazing,side,PackedVector2Array([Vector2(-1.86,1.53),Vector2(-1.71,1.86),Vector2(-1.56,1.86),Vector2(-1.68,1.58)]),GLASS_LIGHT.darkened(0.10),0.034)
		# Seams, recessed handle and mirror stalks.
		_trim.rod(Vector3(side*0.856,0.94,-0.63),Vector3(side*0.856,1.42,-0.63),0.007,Color("#8d9189"))
		_trim.rod(Vector3(side*0.831,1.42,-0.63),Vector3(side*0.81,1.86,-0.63),0.007,Color("#8d9189"))
		_trim.box(Vector3(side*0.861,1.19,-0.78),Vector3(0.027,0.095,0.215),RUBBER)
		_metal.box(Vector3(side*0.879,1.20,-0.78),Vector3(0.012,0.035,0.13),METAL.darkened(0.30))
		var a:=Vector3(side*0.80,1.42,-2.10)
		var b:=Vector3(side*1.04,1.40,-2.13)
		var c:=Vector3(side*1.12,1.63,-2.09)
		_trim.tube(PackedVector3Array([a,b,c]),PackedFloat32Array([0.027,0.027,0.027]),RUBBER,7)
		_trim.box(Vector3(side*1.12,1.69,-2.05),Vector3(0.19,0.34,0.14),RUBBER)
		_glazing.box(Vector3(side*1.12,1.69,-1.972),Vector3(0.155,0.28,0.015),Color("#8aa7aa"))
		_glazing.box(Vector3(side*0.863,1.00,-2.042),Vector3(0.022,0.06,0.095),AMBER)
		# Small irregular paint wear on lower door; independent of source photos.
		for i: int in range(5):
			var z: float=_rng.randf_range(-2.03,-0.68)
			var y: float=_rng.randf_range(0.88,1.10)
			var w: float=_rng.randf_range(0.015,0.07)
			var h: float=_rng.randf_range(0.012,0.041)
			var dust: Color=Color("#c5bba4").lerp(Color("#a99b84"),_rng.randf_range(0,0.18))
			_side_polygon(_paint,side,PackedVector2Array([Vector2(z-w,y),Vector2(z,y-h),Vector2(z+w,y+h*0.5),Vector2(z-w*0.3,y+h)]),dust,0.012)
		# A subtle scuffed lower edge, no manufacturer emblems.
		_side_polygon(_paint,side,PackedVector2Array([Vector2(-2.04,0.91),Vector2(-1.93,0.92),Vector2(-1.89,0.97),Vector2(-2.06,0.985)]),Color("#beb1a1"),0.014)

func _build_bed() -> void:
	# The original vehicle's cargo platform is longer than its cab. A
	# wooden, banana-carrying conversion retains the white steel frame.
	var center_z: float=0.82
	_metal.box(Vector3(0,0.70,center_z),Vector3(1.70,0.19,2.77),PAINT_SHADE)
	for i: int in range(8):
		var x: float=-0.74+float(i)*0.212
		_load.box(Vector3(x,0.81,center_z),Vector3(0.205,0.08,2.72),WOOD.lightened(float(i%3)*0.04))
	for side: int in [-1,1]:
		var x: float=side*0.815
		for i: int in range(3):
			var y: float=0.91+float(i)*0.153
			_load.box(Vector3(x,y,center_z),Vector3(0.10,0.143,2.72),WOOD_LIGHT.lerp(WOOD,float(i)*0.20))
			_load.rod(Vector3(side*0.876,y-0.05,-0.45),Vector3(side*0.876,y-0.05,2.14),0.007,WOOD.darkened(0.14),5)
		_metal.box(Vector3(x,0.791,center_z),Vector3(0.12,0.10,2.77),PAINT_SHADE)
		_load.box(Vector3(x,1.30,center_z),Vector3(0.125,0.075,2.77),WOOD_LIGHT)
		for z: float in [-0.48,0.38,1.32,2.15]:
			_metal.box(Vector3(side*0.875,1.04,z),Vector3(0.06,0.55,0.065),METAL.darkened(0.12))
			_metal.box(Vector3(side*0.910,0.87,z),Vector3(0.035,0.07,0.075),CHROME)
			_trim.box(Vector3(side*0.914,1.19,z),Vector3(0.015,0.03,0.035),DARK)
		# Rounded rear fender over each tyre, fabricated from a polygon strip.
		for i: int in range(12):
			var a: float=PI*float(i)/12.0
			var b: float=PI*float(i+1)/12.0
			var v1:=Vector3(side*0.93,0.335+sin(a)*0.39,REAR_AXLE+cos(a)*0.39)
			var v2:=Vector3(side*0.93,0.335+sin(b)*0.39,REAR_AXLE+cos(b)*0.39)
			var v3:=Vector3(side*0.63,v2.y,v2.z)
			var v4:=Vector3(side*0.63,v1.y,v1.z)
			_metal.quad(v1,v2,v3,v4,PAINT_SHADE,Vector3.UP+Vector3.RIGHT*side*0.2)
	# Front headboard, slatted tailgate and securing hardware.
	for z: float in [-0.49,2.153]:
		for i: int in range(3):
			_load.box(Vector3(0,0.91+float(i)*0.153,z),Vector3(1.63,0.143,0.095),WOOD_LIGHT.lerp(WOOD,float(i)*0.20))
		_load.box(Vector3(0,1.30,z),Vector3(1.68,0.075,0.12),WOOD_LIGHT)
		for x: float in [-0.73,0.73]:
			_metal.box(Vector3(x,1.04,z+0.065),Vector3(0.07,0.55,0.04),METAL)
	_metal.box(Vector3(0,0.71,2.17),Vector3(1.72,0.13,0.09),PAINT_SHADE)
	_trim.box(Vector3(0,0.49,2.12),Vector3(1.66,0.18,0.15),DARK)
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.65,0.59,2.214),Vector3(0.29,0.17,0.025),RUBBER)
		_glazing.box(Vector3(side*0.65,0.60,2.232),Vector3(0.25,0.135,0.018),RED)
		_glazing.box(Vector3(side*0.735,0.60,2.244),Vector3(0.08,0.13,0.012),AMBER)
		_glazing.box(Vector3(side*0.575,0.57,2.244),Vector3(0.055,0.065,0.012),CLEAR)
		_metal.box(Vector3(side*0.5,0.93,2.219),Vector3(0.10,0.045,0.025),METAL)
	_trim.box(Vector3(0,0.49,2.207),Vector3(0.43,0.13,0.035),RUBBER)
	_metal.box(Vector3(0,0.49,2.229),Vector3(0.37,0.085,0.01),Color("#d3ccba"))

func _build_bananas() -> void:
	# Six complete banana bunches, each built from dozens of tapered,
	# curved fingers around a natural upright stem.
	for i: int in range(_drive.cargo.CAPACITY):
		var center:=Vector3(-0.41 if i%2==0 else 0.41,0.86,0.02+floorf(float(i)/2.0)*0.81)
		var gold: bool=i in [2,5]
		var builder := Builder.new()
		_bunch(builder, Vector3.ZERO, gold, float(i) * 0.81)
		var fruit := _emit(builder, "Bunch%d" % i, _sprung, 0.83)
		fruit.position = center
		_bunches.append(fruit)
	# Two transverse ropes and a longitudinal lashing wrap the actual
	# visible cargo; the endpoints sit on the bed's securing hardware.
	for z: float in [0.34,1.43]:
		var strap := Builder.new()
		var path:=PackedVector3Array([Vector3(-0.9,1.10,z),Vector3(-0.80,1.35,z),Vector3(-0.53,1.64,z),Vector3(-0.22,1.89,z),Vector3(0.22,1.89,z),Vector3(0.55,1.65,z),Vector3(0.82,1.35,z),Vector3(0.9,1.10,z)])
		var rs:=PackedFloat32Array();rs.resize(path.size());rs.fill(0.027)
		strap.tube(path,rs,ROPE,7)
		strap.rod(Vector3(-0.89,1.10,z),Vector3(-0.79,1.20,z+0.08),0.022,ROPE,6)
		strap.rod(Vector3(0.89,1.10,z),Vector3(0.8,1.20,z+0.08),0.022,ROPE,6)
		_straps.append(_emit(strap, "Strap%d" % _straps.size(), _sprung, 0.92))
	var lashing := Builder.new()
	var lengthwise:=PackedVector3Array([Vector3(-0.16,1.30,-0.48),Vector3(-0.16,1.75,-0.20),Vector3(-0.16,1.90,0.40),Vector3(-0.16,1.89,1.35),Vector3(-0.16,1.68,1.98),Vector3(-0.16,1.22,2.15)])
	var rope_radii:=PackedFloat32Array();rope_radii.resize(lengthwise.size());rope_radii.fill(0.022)
	lashing.tube(lengthwise,rope_radii,ROPE.darkened(0.06),7)
	_straps.append(_emit(lashing, "Lashing", _sprung, 0.92))

func _bunch(fruit: RefCounted, center: Vector3,gold: bool,offset: float) -> void:
	var stem_top: Vector3=center+Vector3(0.045,1.01,0.02)
	fruit.tube(PackedVector3Array([center,center+Vector3(0,0.87,0),stem_top]),PackedFloat32Array([0.048,0.043,0.030]),Color("#727b3c"),7)
	for layer: int in range(6):
		var y: float=0.13+float(layer)*0.144
		var length: float=0.352-0.022*absf(layer-2.5)
		var count: int=9-layer%2
		for j: int in range(count):
			var angle: float=offset+TAU*float(j)/float(count)+float(layer)*0.28
			var dir:=Vector3(cos(angle),0,sin(angle))
			var origin: Vector3=center+Vector3.UP*y
			var points:=PackedVector3Array([origin+dir*0.05,origin+dir*0.125-Vector3.UP*0.039,origin+dir*(length*0.72),origin+dir*length+Vector3.UP*0.105])
			var color: Color=Color("#aacc34").lerp(Color("#388430"),_rng.randf_range(0.0,0.65))
			if gold:color=Color("#f6c837").lerp(Color("#db9621"),_rng.randf_range(0.0,0.5))
			fruit.tube(points,PackedFloat32Array([0.021,0.060,0.054,0.020]),color,6)
			fruit.rod(points[-1],points[-1]+Vector3.UP*0.013,0.017,Color("#5c5131"),5)

func _build_wheels() -> void:
	for axle: float in [FRONT_AXLE,REAR_AXLE]:
		for side: int in [-1,1]:
			var pivot:=Node3D.new()
			pivot.position=Vector3(side*0.755,TYRE_RADIUS,axle)
			add_child(pivot)
			var wheel:=Node3D.new()
			pivot.add_child(wheel)
			_wheels.append(wheel)
			if axle==FRONT_AXLE:_steering_pivots.append(pivot)
			var rubber=Builder.new()
			rubber.tube(PackedVector3Array([Vector3(-0.12,0,0),Vector3(-0.10,0,0),Vector3(-0.077,0,0),Vector3(0.077,0,0),Vector3(0.10,0,0),Vector3(0.12,0,0)]),PackedFloat32Array([0.29,0.32,TYRE_RADIUS,TYRE_RADIUS,0.32,0.29]),RUBBER,18)
			for i: int in range(18):
				var angle: float=TAU*float(i)/18.0
				var a:=Vector3(0.0,cos(angle)*0.337,sin(angle)*0.337)
				rubber.rod(a-Vector3(0.075,0,0),a+Vector3(0.075,0,0),0.012,RUBBER.darkened(0.06),5)
			_emit(rubber,"Tyre",wheel,0.98)
			var rim=Builder.new()
			rim.tube(PackedVector3Array([Vector3(side*0.121,0,0),Vector3(side*0.142,0,0),Vector3(side*0.150,0,0)]),PackedFloat32Array([0.214,0.214,0.186]),CHROME,18)
			rim.rod(Vector3(side*0.150,0,0),Vector3(side*0.162,0,0),0.145,METAL.darkened(0.24),16)
			for i: int in range(6):
				var angle: float=TAU*float(i)/6.0
				var p:=Vector3(side*0.166,cos(angle)*0.12,sin(angle)*0.12)
				rim.rod(p,p+Vector3(side*0.008,0,0),0.035,DARK,8)
				var lug: Vector3=p*Vector3(1,0.56,0.56)
				rim.rod(lug,lug+Vector3(side*0.015,0,0),0.019,CHROME,6)
			rim.rod(Vector3(side*0.165,0,0),Vector3(side*0.181,0,0),0.055,METAL,12)
			_emit(rim,"SteelRim",wheel,0.48,0.18)

func _physics_process(delta: float) -> void:
	if _body==null or _drive==null:return
	# Wheel roll follows actual signed movement rather than commanded speed.
	var forward: Vector3=-_body.global_basis.z
	var signed_speed: float=_body.get_real_velocity().dot(forward)
	_update_suspension(delta)
	for wheel: Node3D in _wheels:wheel.rotate_x(-signed_speed/TYRE_RADIUS*delta)
	for pivot: Node3D in _steering_pivots:
		pivot.rotation.y=lerp_angle(pivot.rotation.y,-_drive.steering_input()*0.43,1.0-exp(-12.0*delta))
	# Smooth visual suspension along the measured road normal. The upright
	# chamfered physical collider remains the collision authority.
	var target_basis: Basis=Basis.IDENTITY
	var y_offset: float=0.0
	if _body.is_on_floor():
		var normal: Vector3=_body.global_basis.inverse()*_body.get_floor_normal()
		var tangent: Vector3=Vector3.FORWARD.slide(normal).normalized()
		target_basis=Basis.looking_at(tangent,normal)
		var p: Vector3=_body.global_position
		var query:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.8,p-Vector3.UP*1.6,WorldLayers.ROAD|WorldLayers.TERRAIN)
		query.exclude=[_body.get_rid()]
		var hit: Dictionary=_body.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			y_offset=clampf(float(hit["position"].y)-p.y+0.025,-0.50,0.13)
	var weight: float=1.0-exp(-13.0*delta)
	basis=basis.orthonormalized().slerp(target_basis,weight)
	position.y=lerpf(position.y,y_offset,weight)

func _update_suspension(delta: float) -> void:
	var cfg: VehicleConfig = _drive.config
	var fill: float = float(_drive.cargo.count()) / _drive.cargo.CAPACITY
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
	var pivot := Vector3.UP * 0.43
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
		_straps[i].position.y = 1.27 * (1.0 - stretch)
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
	sphere.radius = 0.38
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
	for pivot: Node3D in _steering_pivots:
		pivot.rotation.y = 0.0
	for wheel: Node3D in _wheels:
		wheel.rotation.x = 0.0
	reset_physics_interpolation()
