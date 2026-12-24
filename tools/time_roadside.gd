extends RefCounted
## Half-open intervals refer to the unchanged 2 m LP-1 samples, in route order.
## The two sides are always those of a driver moving toward larger indices.
## See docs/time-observaciones.md for source frames and confidence limits.
const MeshBuilder = preload("res://tools/diorama_mesh_builder.gd")
const LEFT := [
	[580,637], [679,779], [787,825], [858,925], [1024,1036],
	[1080,1154], [1160,1186], [1201,1238], [1323,1340], [1352,1396],
	[1640,1733], [1739,2046], [2057,2246], [2264,2331]
]
const RIGHT := [
	[645,676], [925,1036], [1042,1077], [1406,1456], [1473,1561],
	[1586,1618]
]
# Start, end, side, approximate maximum relief at the cut. Rock may occur on
# both sides in a cutting. A low foreground ridge is visible at photo 017.
const CUTS := [
	[643,676,-1,8.0], [670,838,1,6.8], [777,787,-1,2.4],
	[828,858,-1,8.5], [838,923,1,7.8], [925,1019,-1,8.6],
	[1042,1079,-1,3.8], [1086,1132,1,4.2],
	[1659,1757,1,3.1], [1757,1917,1,5.3], [1917,2016,1,8.2],
	[2016,2049,1,3.5], [2100,2140,1,1.9], [2140,2223,1,2.4], [2223,2261,1,4.4]
]

var world
var _guards := {}
var _steel = MeshBuilder.new()
var _kerb = MeshBuilder.new()
var _amber = MeshBuilder.new()
var _cuts = MeshBuilder.new()
var _signs = MeshBuilder.new()

func _init(generator) -> void:
	world = generator
	for side: int in [-1,1]:
		var spans: Array = LEFT if side < 0 else RIGHT
		for span: Array in spans:
			for i: int in range(span[0],span[1]):
				_guards[Vector2i(i,side)] = true

func has_rail(i: int, side: int) -> bool:
	return _guards.has(Vector2i(i,side))

func build() -> void:
	# Keep topography-based protection below the first reference.
	for i: int in range(579):
		for side: int in [-1,1]:
			var far: Vector3 = world._edge(i,side*12.0)
			var drop: float = far.y-world._raw_height(far.x,far.z)
			if drop > 1.8 or (drop > 0.0 and world._rights[i].dot(world._rights[i+6]) < 0.92):
				_guards[Vector2i(i,side)] = true
	for key: Vector2i in _guards:
		_beam(key.x,key.y)
	for row: Array in CUTS:
		_cut(row[0],row[1],row[2],row[3])
	_waymarks()
	world._add_mesh(world._prop_group,"Guardrails",_steel.mesh(),WorldLayers.PROPS)
	world._add_mesh(world._prop_group,"ParapetBases",_kerb.mesh(),WorldLayers.PROPS)
	world._add_mesh(world._prop_group,"Reflectors",_amber.mesh())
	world._add_mesh(world._prop_group,"RoadCuts",_cuts.mesh(),WorldLayers.PROPS)
	world._add_mesh(world._prop_group,"CurveSigns",_signs.mesh())
	print("LP-1: %d protected sections, %d rock cuts" % [_guards.size(),CUTS.size()])

func end_stop(a: Vector3,b: Vector3,normal: Vector3) -> void:
	var up := Vector3.UP*0.68
	var back := normal*0.36
	_kerb.quad(a,b,b+up,a+up,Color("#978679"),-normal)
	_kerb.quad(a+up,b+up,b+up+back,a+up+back,Color("#e4d7bf"),Vector3.UP)
	_kerb.quad(a+back,b+back,b+up+back,a+up+back,Color("#978679"),normal)

func _profile(builder: RefCounted,i: int,side: int,points: Array,colors: Array) -> void:
	# Every span reuses both endpoint frames exactly, including in the hairpins.
	var out: Vector3 = world._rights[i]*side
	for j: int in range(points.size()-1):
		var a: Vector2 = points[j]
		var b: Vector2 = points[j+1]
		var normal: Vector3 = (a.y-b.y)*out + (b.x-a.x)*Vector3.UP
		builder.quad(world._edge(i,a.x*side,a.y),world._edge(i+1,a.x*side,a.y),
			world._edge(i+1,b.x*side,b.y),world._edge(i,b.x*side,b.y),colors[j],normal)

func _beam(i: int,side: int) -> void:
	var out: Vector3 = world._rights[i]*side
	var p: Vector3 = world._edge(i,side*4.62)
	var along: Vector3 = Vector3.UP.cross(world._rights[i])
	var silver := Color("#bac4cf")
	var dark := Color("#69748a")
	_profile(_kerb,i,side,[Vector2(4.33,-0.6),Vector2(4.33,0.12),Vector2(4.37,0.17),
		Vector2(4.91,0.17),Vector2(4.91,-0.93)],
		[Color("#907f72"),Color("#e1cdb3"),Color("#c6b7a4"),Color("#8b807a")])
	# Folded galvanised W section, rolled top lip and darker rear web.
	_profile(_steel,i,side,[Vector2(4.54,0.49),Vector2(4.43,0.56),Vector2(4.43,0.64),
		Vector2(4.52,0.70),Vector2(4.43,0.77),Vector2(4.43,0.86),Vector2(4.55,0.91),
		Vector2(4.59,0.88),Vector2(4.59,0.49),Vector2(4.54,0.49)],
		[dark,silver,Color("#e6ebf0"),dark,silver,Color("#faf1e7"),silver,dark,dark])
	if i%2 == 0 or not has_rail(i-1,side):
		_steel.frustum(p+Vector3.UP*0.13,0.117,0.106,0.73,4,dark,atan2(out.z,out.x)+PI/4.0)
	if not has_rail(i+1,side):
		_steel.frustum(world._edge(i+1,side*4.62,0.13),0.117,0.106,0.73,4,dark)
	if i%4 == 0:
		var mid: Vector3 = p-out*0.205+Vector3.UP*0.70
		world._panel(_amber,mid,along*0.089,0.105,Color("#383644"),-out)
		world._panel(_amber,mid-out*0.01,along*0.058,0.079,Color("#ffb41b"),-out)
	if i>=1024 and i<1036:
		_profile(_steel,i,side,[Vector2(4.64,1.31),Vector2(4.64,1.40),Vector2(4.76,1.40),Vector2(4.76,1.31)],
			[Color("#28699e"),Color("#75a6c8"),Color("#28699e")])
		_steel.frustum(p+out*0.095+Vector3.UP*0.15,0.057,0.057,1.2,5,Color("#377ca8"))

func _cut(start: int,finish: int,side: int,relief: float) -> void:
	var prev := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19210+start
	for i: int in range(start,finish+1):
		var fade: float = smoothstep(0,5,mini(i-start,finish-i))
		var wave: float = 0.78+0.12*sin(i*0.31)+0.085*sin(i*0.069)+rng.randf_range(-0.06,0.08)
		var height: float = maxf(0.12,relief*wave*fade)
		var ridge: float = 5.85+height*0.34
		var exterior: Vector3 = world._edge(i,side*(ridge+4.0))
		var near: Vector3 = world._nearest(exterior.x,exterior.z)
		if near.x<5.4 and absf(near.z-i)>5.0:
			prev.clear()
			continue
		exterior.y = world._height(exterior.x,exterior.z)-0.25
		var out: Vector3 = world._rights[i]*side
		var here := PackedVector3Array([world._edge(i,side*4.69,-0.72)])
		for tier: int in range(5):
			var t: float = (float(tier)+rng.randf_range(-0.19,0.19))*0.25 if tier>0 and tier<4 else tier*0.25
			var width: float = lerpf(4.67,ridge,pow(t,1.6))+rng.randf_range(-0.29,0.29)
			var pos: Vector3 = world._edge(i,side*width,height*t)
			if tier>0: pos += Vector3.UP.cross(out)*rng.randf_range(-0.53,0.53)
			here.append(pos)
		here.append(exterior)
		if not prev.is_empty():
			for j: int in range(here.size()-1):
				var color: Color = Color("#382f3b").lerp(Color("#81594c"),rng.randf_range(0.05,0.88))
				var normal: Vector3 = -out
				if j==5:
					normal = Vector3.UP
					color = Color("#988046")
				var shade: Color = color.lerp(Color("#301f32"),rng.randf_range(0.04,0.31))
				_cuts.triangle(prev[j],here[j],prev[j+1],color,normal)
				_cuts.triangle(here[j],here[j+1],prev[j+1],shade,normal)
		prev = here

# Small panels use vector pictograms, including legible digits at 083 and 115.
func _waymarks() -> void:
	for at: Array in [[1247,1,1],[1251,1,1],[1392,1,-1]]:
		var i: int = at[0]
		var normal: Vector3 = world._rights[i].cross(Vector3.UP)*at[2]
		var across: Vector3 = -world._rights[i]*at[2]
		var face: Vector3 = _post(i,at[1],1.22,5.27)+normal*0.095
		world._panel(_signs,face,across*0.83,0.44,Color("#fff6e8"),normal)
		world._panel(_signs,face+normal*0.014,across*0.79,0.4,Color("#124581"),normal)
		for shift: float in [-0.29,0.29]:
			var tip: Vector3 = face+across*(shift+0.29)+normal*0.027
			for dy: float in [-0.35,0.35]:
				var end: Vector3 = tip-across*0.34+Vector3.UP*dy
				_signs.quad(tip,end,end-across*0.23,tip-across*0.23,Color("#fff7db"),normal)
	_bus_stop()
	_number(1647,"95",true)
	_number(2193,"40",false)
	_warning(2251,true)
	# 094 confirms a warning triangle facing downhill. The rockfall symbol
	# follows the supplied art direction; glare hides the actual glyph.
	_warning(1986,false)
	for row: Array in [[2319,2325,-1],[2374,2379,1],[2414,2420,1],[2434,2437,1],[2513,2520,-1]]:
		for i: int in range(row[0],row[1]):
			var color := Color("#d8472d") if i%2==0 else Color("#f8f2de")
			_profile(_kerb,i,row[2],[Vector2(4.69,-0.48),Vector2(4.69,0.14),Vector2(4.85,0.71),
				Vector2(5.13,0.71),Vector2(5.31,-0.73)],[color,color,color.lightened(0.15),color])

func _post(i: int, side: int, height: float, offset: float) -> Vector3:
	var p: Vector3 = world._edge(i,side*offset,height)
	_signs.frustum(p-Vector3.UP*(height+0.96),0.052,0.047,height+0.96,6,Color("#92979b"))
	return p

func _bus_stop() -> void:
	var right: Vector3 = world._rights[1323]
	var n: Vector3 = right.cross(Vector3.UP)
	var p: Vector3 = _post(1323,1,2.1,4.87)+n*0.07
	world._panel(_signs,p,right*0.34,0.50,Color("#26539c"),n)
	world._panel(_signs,p+n*0.01+Vector3.UP*0.17,right*0.25,0.23,Color.WHITE,n)
	world._panel(_signs,p+n*0.02+Vector3.UP*0.14,right*0.21,0.078,Color("#222232"),n)
	for j: int in range(5):
		world._panel(_signs,p+n*0.03+Vector3.UP*0.17+right*(j-2)*0.08,right*0.03,0.03,Color.WHITE,n)
	for side: int in [-1,1]:
		_disk(p+n*0.03+Vector3.UP*0.054+right*side*0.13,right,n,0.045,Color("#222232"))

func _disk(p: Vector3, right: Vector3, n: Vector3, radius: float, color: Color) -> void:
	for j: int in range(24):
		var a: float = j*TAU/24
		var b: float = (j+1)*TAU/24
		_signs.triangle(p,p+radius*(right*cos(a)+Vector3.UP*sin(a)),
			p+radius*(right*cos(b)+Vector3.UP*sin(b)),color,n)

func _number(i: int, digits: String, milestone: bool) -> void:
	var r: Vector3 = world._rights[i]
	var n: Vector3 = r.cross(Vector3.UP)
	var p: Vector3 = _post(i,1,0.86 if milestone else 1.65,4.95 if milestone else 4.26)+n*0.07
	if milestone:
		world._panel(_signs,p,r*0.265,0.38,Color("#d66320"),n)
		world._panel(_signs,p+n*0.012-Vector3.UP*0.06,r*0.23,0.29,Color.WHITE,n)
		p -= Vector3.UP*0.11
	else:
		_disk(p,r,n,0.44,Color("#ba2622"))
		_disk(p+n*0.012,r,n,0.35,Color("#ffc533"))
	var segments := {"9":[0,1,2,3,5,6],"5":[0,2,3,5,6],"4":[1,2,5,6],"0":[0,1,2,3,4,5]}
	var coords := [Vector2(0,2),Vector2(1,1),Vector2(1,-1),Vector2(0,-2),Vector2(-1,-1),Vector2(-1,1),Vector2.ZERO]
	var s: float = 0.058 if milestone else 0.073
	for digit: int in range(2):
		for idx: int in segments[digits[digit]]:
			var xy: Vector2 = coords[idx]
			var center: Vector3 = p+n*0.023+r*(xy.x+3.1*(digit-0.5))*s+Vector3.UP*xy.y*s
			var horizontal: bool = xy.x==0
			world._panel(_signs,center,r*s*(1.13 if horizontal else 0.22),s*(0.22 if horizontal else 1.03),Color("#231d24"),n)

func _warning(i: int, works: bool) -> void:
	var side: int = 1 if works else -1
	var r: Vector3 = world._rights[i]*side
	var n: Vector3 = r.cross(Vector3.UP)
	var p: Vector3 = _post(i,side,1.58,4.3 if works else 4.81)+n*0.09
	var up := Vector3.UP
	var ink := Color("#211d27")
	_signs.triangle(p-r*0.61-up*0.35,p+r*0.61-up*0.35,p+up*0.70,Color("#d4241d"),n)
	p += n*0.012
	_signs.triangle(p-r*0.47-up*0.27,p+r*0.47-up*0.27,p+up*0.54,Color("#ffbc22") if works else Color.WHITE,n)
	p += n*0.012
	if works:
		_disk(p+up*0.18-r*0.025,r,n,0.067,ink)
		for line: Array in [[-0.04,0.12,-0.15,-0.02],[-0.15,-0.02,-0.29,-0.2],[-0.15,-0.02,-0.08,-0.2],[-0.02,0.07,0.19,-0.15]]:
			var a: Vector3 = p+r*line[0]+up*line[1]
			var b: Vector3 = p+r*line[2]+up*line[3]
			_signs.quad(a,b,b+r*0.065,a+r*0.065,ink,n)
		_signs.triangle(p+r*0.09-up*0.20,p+r*0.34-up*0.20,p+r*0.24-up*0.08,ink,n)
	else:
		_signs.triangle(p+r*0.05+up*0.25,p+r*0.36-up*0.21,p-r*0.10-up*0.21,ink,n)
		for j: int in range(4):
			_disk(p-up*(j*0.105-0.18)-r*(0.026+j*0.075),r,n,0.032+0.008*j,ink)
