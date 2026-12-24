extends Node3D
## Original, generic cab-over model based on the provided proportions.
## Photographs guide geometry only; no source pixels, logos or plates are used.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const PAINT := Color("#edeae1")
const PAINT_SHADE := Color("#d2d0c3")
const RUBBER := Color("#25292b")
const DARK := Color("#343c41")
const SEAL := Color("#2d373b")
const GLASS := Color("#334e68")
const GLASS_LIGHT := Color("#7799ad")
const METAL := Color("#a9b0ad")
const CHROME := Color("#d0d5d0")
const AMBER := Color("#e6a13f")
const CLEAR := Color("#dce7dc")
const RED := Color("#a7262c")
const WOOD := Color("#79432a")
const WOOD_LIGHT := Color("#b86f3e")
const ROPE := Color("#cebc83")
const FRONT_Z: float = -2.215
const REAR_Z: float = 2.215
const CAB_BACK: float = -0.55
const FRONT_AXLE: float = -1.32
const REAR_AXLE: float = 1.18
const TYRE_RADIUS: float = 0.335
const HALF_TRACK: float = 0.755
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
		_cab_ring(2.05,0.735,-1.82,-0.65,0.12)]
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
	# Shaded backrests and a sky reflection behind the rear glass.
	for side: int in [-1,1]:
		var x: float = side * 0.34
		_glazing.quad(Vector3(x-0.125,1.46,-0.526),Vector3(x+0.125,1.46,-0.526),
				Vector3(x+0.09,1.63,-0.547),Vector3(x-0.09,1.63,-0.547),
				GLASS.darkened(0.30),Vector3.BACK)
	_glazing.quad(Vector3(-0.54,1.67,-0.549),Vector3(0.53,1.75,-0.561),
			Vector3(0.53,1.79,-0.567),Vector3(-0.53,1.79,-0.567),
			GLASS.lerp(GLASS_LIGHT,0.42),Vector3.BACK)
	# Shallow stamped ribs along the roof, with the original gutter line.
	for x: float in [-0.46,-0.23,0.0,0.23,0.46]:
		_paint.rod(Vector3(x,2.039,-1.68),Vector3(x,2.039,-0.76),0.021,PAINT_SHADE,8)
	for side: int in [-1,1]:
		# The lower corner wraps the front panel back to the door skin.
		var outward := Vector3(side,0,-1)
		_paint.quad(Vector3(side*0.74,0.50,-2.19),Vector3(side*0.845,0.50,-2.10),
				Vector3(side*0.85,0.88,-2.105),Vector3(side*0.765,0.88,-2.19),
				PAINT,outward)
		# Rain gutters.
		_metal.rod(Vector3(side*0.77,1.98,-1.77),Vector3(side*0.77,1.98,-0.70),0.018,PAINT_SHADE)

func _front_poly(builder: RefCounted,points: Array[Vector2],z: float,color: Color) -> void:
	var poly:=PackedVector3Array()
	for p: Vector2 in points:poly.append(Vector3(p.x,p.y,z))
	builder.face(poly,color,Vector3.FORWARD)

func _lamp_material(builder: RefCounted, label: String, tint: Color, strength: float) -> StandardMaterial3D:
	var lamp := _emit(builder, label, _sprung, 0.32)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := lamp.material_override as StandardMaterial3D
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = strength
	return material

func _build_lamps() -> void:
	# Two lamps per material. The lenses glow without adding lights or shadow maps.
	var headlamps := Builder.new()
	var brakes := Builder.new()
	var reversing := Builder.new()
	for side: int in [-1,1]:
		_front_poly(headlamps,[Vector2(side*0.507,0.784),Vector2(side*0.673,0.78),
				Vector2(side*0.673,0.91),Vector2(side*0.60,0.91)],-2.245,Color("#ffe6ae"))
		brakes.box(Vector3(side*0.611,0.633,2.244),Vector3(0.152,0.053,0.010),RED)
		reversing.box(Vector3(side*0.57,0.57,2.244),Vector3(0.067,0.056,0.012),CLEAR)
	# High stop light stays visible over a full load in the chase view.
	_trim.box(Vector3(0,1.897,-0.58),Vector3(0.36,0.077,0.042),SEAL)
	brakes.box(Vector3(0,1.897,-0.554),Vector3(0.307,0.047,0.016),RED)
	_lamp_material(headlamps,"Headlamps",Color("#ffb347"),0.54)
	_brake_light = _lamp_material(brakes,"BrakeLamps",Color("#ff2e13"),0.0)
	_reverse_light = _lamp_material(reversing,"ReverseLamps",Color("#fff5d8"),0.0)

func _update_lamps() -> void:
	var reversing: bool = _drive.signed_speed_mps() < -0.10
	var braking: bool = _drive.brake_input() > 0.04 and not reversing
	if braking != (_brake_light.emission_energy_multiplier > 0.0):
		_brake_light.emission_energy_multiplier = 1.65 if braking else 0.0
	if reversing != (_reverse_light.emission_energy_multiplier > 0.0):
		_reverse_light.emission_energy_multiplier = 1.25 if reversing else 0.0

func _build_front() -> void:
	_build_lamps()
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
	# Broad tinted reflections shaped to the raked glass.
	_glazing.quad(Vector3(-0.62,1.72,-2.034),Vector3(0.60,1.84,-1.971),
			Vector3(0.56,1.90,-1.940),Vector3(-0.60,1.90,-1.940),
			GLASS.lerp(GLASS_LIGHT,0.46),Vector3.FORWARD)
	_glazing.quad(Vector3(-0.63,1.47,-2.162),Vector3(-0.46,1.47,-2.162),
			Vector3(-0.11,1.90,-1.946),Vector3(-0.32,1.90,-1.946),
			GLASS_LIGHT.darkened(0.21),Vector3.FORWARD)
	_glazing.quad(Vector3(-0.40,1.47,-2.162),Vector3(-0.36,1.47,-2.162),
			Vector3(-0.01,1.90,-1.946),Vector3(-0.05,1.90,-1.946),
			Color("#8d8494"),Vector3.FORWARD)
	for side: int in [-1,1]:
		_trim.rod(Vector3(side*0.32,1.395,-2.198),Vector3(side*0.42,1.457,-2.174),0.016,RUBBER)
		_trim.rod(Vector3(side*0.42,1.457,-2.174),Vector3(side*0.06,1.463,-2.176),0.018,RUBBER)
		_trim.rod(Vector3(side*0.32,1.395,-2.198),Vector3(side*0.32,1.395,-2.218),0.029,DARK,8)
	# Signature broad black horizontal trim below the windscreen.
	_trim.quad(Vector3(-0.765,1.20,-2.224),Vector3(0.765,1.20,-2.224),Vector3(0.765,1.285,-2.207),Vector3(-0.765,1.285,-2.207),SEAL,Vector3.FORWARD)
	# Two wide recessed radiator slots and a plain lower white bumper.
	_front_poly(_trim,[Vector2(-0.47,0.96),Vector2(0.47,0.96),Vector2(0.38,0.78),Vector2(-0.38,0.78)],-2.214,RUBBER)
	for x: float in [-0.28,0.0,0.28]:
		_trim.box(Vector3(x,0.87,-2.217),Vector3(0.022,0.18,0.004),Color("#586062"))
	_front_poly(_metal,[Vector2(-0.445,0.895),Vector2(0.445,0.895),Vector2(0.432,0.922),Vector2(-0.432,0.922)],-2.221,CHROME)
	_front_poly(_metal,[Vector2(-0.41,0.818),Vector2(0.41,0.818),Vector2(0.395,0.844),Vector2(-0.395,0.844)],-2.222,METAL)
	_metal.box(Vector3(0,0.985,-2.219),Vector3(1.56,0.026,0.018),METAL)
	_trim.box(Vector3(0,0.676,-2.194),Vector3(1.54,0.041,0.030),SEAL)
	_paint.box(Vector3(0,0.53,-2.15),Vector3(1.68,0.25,0.13),PAINT_SHADE)
	for side: int in [-1,1]:
		_paint.box(Vector3(side*0.785,0.53,-2.011),Vector3(0.139,0.25,0.176),PAINT_SHADE)
		var head: Array[Vector2]=[Vector2(side*0.43,0.73),Vector2(side*0.78,0.72),Vector2(side*0.78,0.97),Vector2(side*0.58,0.97)]
		_front_poly(_trim,head,-2.233,RUBBER)
		_front_poly(_glazing,[Vector2(side*0.47,0.765),Vector2(side*0.755,0.755),Vector2(side*0.755,0.934),Vector2(side*0.59,0.934)],-2.239,Color("#dca465"))
		_front_poly(_glazing,[Vector2(side*0.693,0.758),Vector2(side*0.77,0.75),Vector2(side*0.77,0.93),Vector2(side*0.695,0.93)],-2.242,AMBER)
		_front_poly(_trim,[Vector2(side*0.52,0.48),Vector2(side*0.71,0.48),Vector2(side*0.73,0.56),Vector2(side*0.51,0.56)],-2.225,RUBBER)
		_metal.box(Vector3(side*0.62,0.52,-2.229),Vector3(0.136,0.018,0.009),METAL)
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
		# A pressed door crease and the front closing seam.
		_side_polygon(_paint,side,PackedVector2Array([Vector2(-1.986,1.066),Vector2(-0.672,1.066),
				Vector2(-0.672,1.098),Vector2(-1.99,1.098)]),PAINT_SHADE.darkened(0.12),0.018)
		_trim.rod(Vector3(side*0.856,0.80,-1.966),Vector3(side*0.856,1.36,-2.045),0.007,Color("#77756d"))
		_trim.rod(Vector3(side*0.856,0.80,-1.966),Vector3(side*0.856,0.71,-1.60),0.007,Color("#77756d"))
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
		_glazing.quad(Vector3(side*1.05,1.708,-1.959),Vector3(side*1.19,1.765,-1.959),
				Vector3(side*1.19,1.82,-1.959),Vector3(side*1.05,1.82,-1.959),
				Color("#c5d3cf"),Vector3.BACK)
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

func _wood_grain(origin: Vector3, along: Vector3, normal: Vector3, plank: int) -> void:
	# Broken, tapered strokes. Independent of the random sequence for the fruit.
	for mark: int in range(5):
		var phase: float = float(9*plank + mark)
		var center: Vector3 = origin + along * (0.18 * float(mark-2)) + Vector3.UP * sin(phase*3.7) * 0.039
		var span: Vector3 = along * (0.062 + cos(phase*2.7)*0.036)
		var shade: Color = WOOD.darkened(0.18) if mark%3 != 0 else WOOD_LIGHT.lightened(0.21)
		_load.tri(center-span,center+span,center+Vector3.UP*0.012,shade,normal)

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
			_wood_grain(Vector3(side*0.868,y,center_z),Vector3.BACK*2.7,Vector3.RIGHT*side,i)
			_load.rod(Vector3(side*0.876,y-0.05,-0.45),Vector3(side*0.876,y-0.05,2.14),0.007,WOOD.darkened(0.14),5)
		for marker_z: float in [-0.28,1.92]:
			_trim.box(Vector3(side*0.88,0.756,marker_z),Vector3(0.025,0.079,0.137),DARK)
			_glazing.box(Vector3(side*0.896,0.756,marker_z),Vector3(0.018,0.050,0.099),AMBER)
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
	for plank: int in range(3):
		var y: float = 0.91+float(plank)*0.153
		_wood_grain(Vector3(0,y,2.205),Vector3.RIGHT*1.52,Vector3.BACK,plank)
		_load.box(Vector3(0,y-0.064,2.205),Vector3(1.59,0.012,0.012),WOOD.darkened(0.20))
		for side: int in [-1,1]:
			var bolt := Vector3(side*0.73,y,2.239)
			_metal.rod(bolt,bolt+Vector3.BACK*0.012,0.016,DARK,6)
	_paint.box(Vector3(0,0.71,2.17),Vector3(1.72,0.13,0.09),PAINT_SHADE)
	_trim.box(Vector3(0,0.49,2.12),Vector3(1.66,0.18,0.15),DARK)
	for side: int in [-1,1]:
		_trim.box(Vector3(side*0.65,0.59,2.214),Vector3(0.29,0.17,0.025),RUBBER)
		_glazing.box(Vector3(side*0.65,0.60,2.232),Vector3(0.25,0.135,0.018),RED)
		_glazing.box(Vector3(side*0.735,0.60,2.244),Vector3(0.08,0.13,0.012),AMBER)
		# Tailgate hinge straps and rolled pins.
		var hinge := Vector3(side*0.50,0.81,2.215)
		_metal.box(hinge+Vector3.UP*0.063,Vector3(0.083,0.157,0.025),METAL.darkened(0.16))
		_metal.rod(hinge-Vector3.RIGHT*0.082,hinge+Vector3.RIGHT*0.082,0.028,METAL,8)
		_trim.box(hinge+Vector3(0,0.103,0.016),Vector3(0.028,0.028,0.012),DARK)
	_trim.box(Vector3(0,0.49,2.207),Vector3(0.43,0.13,0.035),RUBBER)
	_metal.box(Vector3(0,0.49,2.229),Vector3(0.37,0.085,0.01),Color("#d3ccba"))

func _build_bananas() -> void:
	# Six complete banana bunches, each built from dozens of tapered,
	# curved fingers around a natural upright stem.
	for i: int in range(CargoLoad.CAPACITY):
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

func _tyre_details(rubber: RefCounted, side: int) -> void:
	# Keep the chevrons close to the contact radius used for wheel rotation.
	var normal := Vector3.RIGHT * side
	var center := normal * 0.122
	for i: int in range(18):
		var angle: float = TAU * float(i) / 18.0
		var radial := Vector3(0,-sin(angle),cos(angle))
		var tangent := Vector3(0,-cos(angle),-sin(angle))
		var start := radial * (TYRE_RADIUS+0.003)
		for edge: int in [-1,1]:
			var shoulder := start + Vector3.RIGHT * (edge*0.077)
			rubber.quad(shoulder,shoulder+tangent*0.024,start+tangent*0.046,
					start+tangent*0.022,RUBBER.darkened(0.39),radial)
		var next := radial.rotated(Vector3.RIGHT,TAU/18.0)
		var sidewall: Color = Color("#54473c") if i == 2 else Color("#373436")
		rubber.quad(center+radial*0.254,center+next*0.254,
				center+next*0.276,center+radial*0.276,sidewall,normal)
		rubber.quad(center+radial*0.215,center+next*0.215,
				center+next*0.232,center+radial*0.232,RUBBER.darkened(0.54),normal)

func _build_wheels() -> void:
	# Reuse one mesh pair per side. Each wheel retains its own transform.
	var templates: Dictionary[int, Node3D] = {}
	for axle: float in [FRONT_AXLE,REAR_AXLE]:
		for side: int in [-1,1]:
			var pivot:=Node3D.new()
			pivot.name = ("Front" if axle == FRONT_AXLE else "Rear") + ("Left" if side < 0 else "Right")
			pivot.position = Vector3(side * HALF_TRACK, TYRE_RADIUS, axle)
			_hubs.append(pivot)
			add_child(pivot)
			var wheel: Node3D = (templates[side].duplicate() as Node3D) if templates.has(side) else Node3D.new()
			wheel.name = "Wheel"
			pivot.add_child(wheel)
			_wheels.append(wheel)
			if axle==FRONT_AXLE:_steering_pivots.append(pivot)
			if templates.has(side):
				continue
			templates[side] = wheel
			var rubber=Builder.new()
			rubber.tube(PackedVector3Array([Vector3(-0.12,0,0),Vector3(-0.10,0,0),Vector3(-0.077,0,0),Vector3(0.077,0,0),Vector3(0.10,0,0),Vector3(0.12,0,0)]),PackedFloat32Array([0.29,0.32,TYRE_RADIUS,TYRE_RADIUS,0.32,0.29]),RUBBER,18)
			_tyre_details(rubber,side)
			_emit(rubber,"Tyre",wheel,0.98)
			var rim=Builder.new()
			rim.tube(PackedVector3Array([Vector3(side*0.121,0,0),Vector3(side*0.142,0,0),Vector3(side*0.150,0,0)]),PackedFloat32Array([0.214,0.214,0.188]),METAL,18)
			rim.rod(Vector3(side*0.150,0,0),Vector3(side*0.155,0,0),0.166,DARK,18)
			rim.rod(Vector3(side*0.155,0,0),Vector3(side*0.162,0,0),0.147,METAL.darkened(0.16),18)
			rim.rod(Vector3(side*0.150,0.171,0),Vector3(side*0.177,0.171,0),0.012,RUBBER,6)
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
	for pivot: Node3D in _hubs:
		pivot.position.y = TYRE_RADIUS
		pivot.rotation.y = 0.0
	for wheel: Node3D in _wheels:
		wheel.rotation.x = 0.0
	reset_physics_interpolation()
