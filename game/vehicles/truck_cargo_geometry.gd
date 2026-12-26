extends RefCounted
## Geometry only. The visual owns the six slots, suspension and falling fruit.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Dimensions = preload("res://game/vehicles/truck_dimensions.gd")
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")
const WOOD_SHADER = preload("res://game/vehicles/truck_wood.gdshader")
const PLANKS := [Color("#ac622b"), Color("#c67b32"), Color("#d18a3d")]
const BATTEN := Color("#b77436")
const IRON := Color("#46382e")
const STEEL := Color("#746454")
const BOLT := Color("#bea583")
const CUT := Color("#996127")
const PEEL := Color("#94ac25")
const RIPE := Color("#dfb82c")
const TIP := Color("#66471a")

var _wood := Builder.new()
var _steel := Builder.new()
var _rng := RandomNumberGenerator.new()

func build(truck) -> void:
	_rng.seed = 10008
	_bed()
	var boards: MeshInstance3D = truck._emit(_wood, "WoodBed", truck._sprung, 0.86)
	var timber := ShaderMaterial.new()
	timber.shader = WOOD_SHADER
	boards.material_override = timber
	truck._emit(_steel, "BedHardware", truck._sprung, 0.57, 0.16)
	_load_bunches(truck)


# An octagonal cross section gives each long edge a small worn bevel.
func _timber(center: Vector3, size: Vector3, tint: Color, bevel: float = 0.008) -> void:
	var axis := size.max_axis_index()
	var along := Vector3.ZERO
	var across := Vector3.ZERO
	var up := Vector3.ZERO
	along[axis] = 1.0
	across[(axis + 1) % 3] = 1.0
	up[(axis + 2) % 3] = 1.0
	var a := size.dot(across) * 0.5
	var b := size.dot(up) * 0.5
	var half := size[axis] * 0.5 * along
	var section := PackedVector2Array([
		Vector2(-a + bevel, -b), Vector2(a - bevel, -b),
		Vector2(a, -b + bevel), Vector2(a, b - bevel),
		Vector2(a - bevel, b), Vector2(-a + bevel, b),
		Vector2(-a, b - bevel), Vector2(-a, -b + bevel),
	])
	var start := PackedVector3Array()
	var end := PackedVector3Array()
	for point: Vector2 in section:
		var v := center + across * point.x + up * point.y
		start.append(v - half)
		end.append(v + half)
	tint.a = axis * 0.5
	for i: int in range(section.size()):
		var j := (i + 1) % section.size()
		var outward := (start[i] + end[j]) * 0.5 - center
		var shade := tint.lightened(0.06) if i % 2 else tint
		_wood.quad(start[i], start[j], end[j], end[i], shade, outward)
	_wood.face(start, tint.darkened(0.1), -along)
	_wood.face(end, tint.darkened(0.1), along)


func _bed() -> void:
	_steel.bevel_box(Vector3(0,0.844,0.746),Vector3(1.586,0.09,1.646),0.012,IRON)
	for i: int in range(8):
		_timber(Vector3((i-3.5)*0.18,0.918,0.746),Vector3(0.178,0.065,1.548),PLANKS[i%3].darkened(0.23))
	for side: int in [-1,1]:
		var end := 0.746+side*0.779
		_timber(Vector3(0,0.906,end),Vector3(1.615,0.076,0.079),BATTEN.darkened(0.14))
		_timber(Vector3(side*0.762,0.906,0.746),Vector3(0.082,0.076,1.495),BATTEN)
		for row: int in range(3):
			var y := 1.041+row*0.198
			_timber(Vector3(0,y,end),Vector3(1.527,0.19,0.068),PLANKS[row],0.009)
			_timber(Vector3(side*0.757,y,0.746),Vector3(0.071,0.19,1.55),PLANKS[row],0.009)
			for k: int in [-1,1]:
				_steel.rod(Vector3(side*0.792,y,0.746+k*0.665),Vector3(side*0.797,y,0.746+k*0.665),0.007,STEEL)
		for k: int in [-1,1]:
			var corner := Vector3(side*0.777,1.239,0.746+k*0.772)
			_timber(corner,Vector3(0.109,0.605,0.116),BATTEN,0.011)
			for y: float in [0.976,1.502]:
				var cap := Vector3(corner.x,y,corner.z)
				_steel.bevel_box(cap,Vector3(0.136,0.091,0.139),0.009,STEEL)
				for axis: Vector3 in [Vector3.RIGHT*side,Vector3.BACK*k]:
					_steel.rod(cap+axis*0.066,cap+axis*0.075,0.019,IRON,8)
					_steel.rod(cap+axis*0.074,cap+axis*0.079,0.013,BOLT)
		var hinge := Vector3(side*0.549,0.932,1.569)
		_steel.box(hinge,Vector3(0.068,0.106,0.016),STEEL)
		_steel.rod(hinge-Vector3.RIGHT*0.052,hinge+Vector3.RIGHT*0.052,0.019,IRON,8)
		_steel.bevel_box(Vector3(side*0.803,1.239,1.413),Vector3(0.019,0.066,0.053),0.008,Color("#d64b24"))


func _load_bunches(truck) -> void:
	# Keep the six original local pivots. Model the hands in metres around them.
	for slot: int in range(CargoLoad.CAPACITY):
		var row := int(slot / 2.0)
		var s := -1.0 if slot % 2 == 0 else 1.0
		var pivot := Vector3(s*[0.53,0.31,0.691][row],1.18,[0.493,0.989,1.343][row])
		pivot = pivot * Dimensions.BED_SCALE + Dimensions.BED_OFFSET
		var bunch := Builder.new()
		var centre := Vector3(s*0.351, [1.971,1.913,1.802][row]+0.017*s,0.281+row*0.462)
		var lean := Vector3(s*[0.069,-0.062,0.085][row],0,0.045*s)
		var crown := centre + lean - pivot
		var stalk := lean.normalized()*0.03 + Vector3.UP*0.026
		bunch.tube([crown-lean*1.6-Vector3.UP*0.52,crown,crown+stalk],[0.064,0.042,0.035],Color("#869227"),7)
		bunch.rod(crown+stalk,crown+stalk*1.16,0.033,CUT,7)
		# Six overlapping, differently oriented banana hands around each physical bunch.
		# Fans, not identical 360-degree flowers, reproduce the crowded overhead sheet.
		for tier: int in range(6):
			var heading: float = slot * 1.77 + tier * 2.24 + _rng.randf_range(-0.24,0.24)
			var axis := Vector3(cos(heading),0,sin(heading))
			var root: Vector3 = crown - lean*tier*0.48 - Vector3.UP*(tier*0.104 + 0.02) - axis*0.065
			var count: int = 9 if tier < 3 else 8
			for i: int in range(count):
				var t: float = heading + lerpf(-1.06,1.06,float(i)/float(count-1))
				var direction := Vector3(cos(t),0,sin(t))
				var reach := Vector3(0.350*direction.x,0,0.247*direction.z)
				var drop: float = 0.36+0.06*cos(t+slot)+_rng.randf_range(-0.025,0.025)
				_finger(bunch,root+direction*0.028,reach,drop,tier)
		var fruit: MeshInstance3D = truck._emit(bunch,"Bunch%d" % slot,truck._sprung,0.68)
		fruit.position = pivot
		truck._bunches.append(fruit)


func _finger(bunch: Builder, root: Vector3, reach: Vector3, drop: float, tier: int) -> void:
	# A pentagonal peel, hooked tip and thin dark blossom cap.
	const RUN := [0.0,0.27,0.59,0.87,1.0,0.996,0.963,0.952]
	const FALL := [0.0,0.22,0.43,0.59,0.65,0.63,0.51,0.40]
	const WIDTH := [0.015,0.040,0.056,0.057,0.049,0.031,0.013,0.007]
	var lateral := Vector3.UP.cross(reach).normalized()
	var gold := RIPE.lerp(Color("#d5aa2c"),_rng.randf_range(0.0,0.65)).darkened(tier*0.024)
	if _rng.randf() < 0.28:
		gold = gold.lerp(PEEL,0.48)
	var scale := _rng.randf_range(0.88,1.07)
	var path := PackedVector3Array()
	for i: int in range(RUN.size()):
		path.append(root+reach*RUN[i]+Vector3.DOWN*FALL[i]*drop+lateral*sin(PI*float(i)/float(RUN.size()-1))*0.038)
	var prev := PackedVector3Array()
	for i: int in range(path.size()):
		var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var radial := tangent.cross(lateral).normalized()
		var ring := PackedVector3Array()
		for j: int in range(5):
			var t := TAU*(j-0.5)/5.0
			ring.append(path[i]+(radial*cos(t)+lateral*sin(t))*WIDTH[i]*scale)
		if i > 0:
			var tint := gold
			if i == 1 or i == 6:
				tint = PEEL.lerp(gold,0.24)
			elif i == 7:
				tint = TIP
			for j: int in range(5):
				var k := (j+1)%5
				var n := (ring[j]+ring[k])*0.5-path[i]
				var shade := tint.lightened(0.18) if j == 0 else tint.darkened(0.095 if j in [2,3] else 0.0)
				var previous_centre: Vector3 = path[i-1]
				bunch.curved_quad(prev[j],prev[k],ring[k],ring[j],(prev[j]-previous_centre).normalized(),(prev[k]-previous_centre).normalized(),(ring[k]-path[i]).normalized(),(ring[j]-path[i]).normalized(),shade)
		prev = ring
	bunch.face(prev,TIP,path[-1]-path[-2])
