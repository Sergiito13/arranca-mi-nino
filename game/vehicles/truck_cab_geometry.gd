extends RefCounted
## The cab is a hollow shell. Separate reveals return into the window openings
## so there is no painted panel behind the glass or coincident door skin.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Dimensions = preload("res://game/vehicles/truck_dimensions.gd")
const WHITE := Color("#fff3df")
const EDGE := Color("#d6bfa3")
const FOLD := Color("#767779")
const SEAL := Color("#1b2024")
const RUBBER := Color("#232529")
const GROOVE_COLOR := Color("#232323")
const SLATE := Color("#343c44")
const BRIGHT := Color("#b2b5b1")
const AMBER := Color("#f18b22")
const RED := Color("#aa2320")
const BELT := 1.217
const HEADER := 2.044
const FRONT := -1.427
const BACK := 0.1
const FENDER_Z := -0.48128
const AXLE := 0.395
var _paint := Builder.new()
var _trim: Builder
var _steel: Builder
var _glass := Builder.new()
var _windscreen := Builder.new()
var _lamps := Builder.new()
var _lens := Builder.new()
var _tail_lens := Builder.new()
var _reflector := Builder.new()
var _indicators := Builder.new()
var _mirror_faces := Builder.new()
var _stops := Builder.new()
var _reverse := Builder.new()
var _interior := Builder.new()

func build(truck) -> void:
	_trim = Builder.new()
	_steel = Builder.new()
	_shell()
	_front_window()
	_dashboard()
	_fascia()
	for side: int in [-1, 1]:
		_door(side)
		_mirror(side)
		_lighting(side)
	for builder: Builder in [_paint, _trim, _steel, _glass, _windscreen, _lamps, _lens, _tail_lens, _reflector, _indicators, _mirror_faces, _stops, _reverse, _interior]:
		builder.reshape(Dimensions.CAB_SCALE * Vector3(0.94,1,1), Dimensions.CAB_OFFSET, Dimensions.BED_SCALE, Dimensions.BED_OFFSET)
	truck._emit(_trim, "CabTrim", truck._sprung, 0.86)
	truck._emit(_steel, "CabMetal", truck._sprung, 0.52, 0.15)
	var skin: MeshInstance3D = truck._emit(_paint, "CabAndPaint", truck._sprung, 0.6)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://game/vehicles/cab_paint.gdshader")
	skin.material_override = paint
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://game/vehicles/cab_glass.gdshader")
	for window: MeshInstance3D in [truck._emit(_windscreen, "WindshieldGlass", truck._sprung, 0.3),
			truck._emit(_glass, "DoorGlass", truck._sprung, 0.3)]:
		window.material_override = glass
		window.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	truck._emit(_interior, "CabInterior", truck._sprung, 0.85)
	truck._lamp_material(_lamps, "Headlamps", Color("#ffeac4"), 0.0)
	truck._emit(_reflector, "LampReflectors", truck._sprung, 0.28, 0.58)
	truck._emit(_indicators, "AmberIndicators", truck._sprung, 0.26)
	truck._emit(_mirror_faces, "MirrorGlass", truck._sprung, 0.21, 0.25)
	var lens: MeshInstance3D = truck._emit(_lens, "HeadlampGlass", truck._sprung, 0.18)
	var clear_lens := lens.material_override as StandardMaterial3D
	clear_lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_lens.albedo_color = Color(0.85, 0.87, 0.88, 0.32)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tail: MeshInstance3D = truck._emit(_tail_lens, "RearLampGlass", truck._sprung, 0.20)
	var tail_glass := tail.material_override as StandardMaterial3D
	tail_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tail_glass.albedo_color = Color(1,1,1,0.24)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	truck._brake_light = truck._lamp_material(_stops, "BrakeLamps", Color("#ff2912"), 0.0)
	truck._reverse_light = truck._lamp_material(_reverse, "ReverseLamps", Color("#fff5d8"), 0.0)

func _front(y: float) -> float:
	return FRONT + clampf(y - 0.82, 0.0, BELT - 0.82) * 0.19 + maxf(0.0, y - BELT) * 0.245

func _half(y: float) -> float:
	return 0.932 - maxf(0.0, y - BELT) * 0.038

func _section(y: float, w: float, z: float, end: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-w+0.095, y, z), Vector3(w-0.095, y, z),
		Vector3(w-0.044, y, z+0.043), Vector3(w, y, z+0.130),
		Vector3(w, y, end-0.082), Vector3(w-0.082, y, end),
		Vector3(-w+0.082, y, end), Vector3(-w, y, end-0.082),
		Vector3(-w, y, z+0.130), Vector3(-w+0.044, y, z+0.043)])

func _shell() -> void:
	var rows: Array[PackedVector3Array] = []
	for y: float in [0.585, 0.82, BELT, HEADER]:
		rows.append(_section(y, _half(y), _front(y), BACK))
	rows.append(_section(2.114, 0.863, -1.127, 0.081))
	rows.append(_section(2.174, 0.805, -1.081, 0.024))
	rows.append(_section(2.20, 0.709, -1.025, -0.068))
	for i: int in range(rows.size()-1):
		for j: int in range(rows[i].size()):
			if (i <= 2 and j in [3, 7]) or (i == 2 and j in [0, 5]):
				continue
			var k := (j + 1) % rows[i].size()
			var a := rows[i][j]
			var b := rows[i][k]
			var normal := Vector3.UP.cross(b - a)
			_paint.quad(a, b, rows[i+1][k], rows[i+1][j], WHITE, normal)
	_paint.face(rows[-1], WHITE, Vector3.UP)
	_interior.face(rows[3], SLATE, Vector3.DOWN)
	_interior.face(rows[2], SLATE, Vector3.UP)
	_interior.face(rows[0], SLATE, Vector3.DOWN)
	# Opposite the windscreen, a wide sliding light frames the bananas.
	var wall := PackedVector3Array()
	var rubber := PackedVector3Array()
	var pane := PackedVector3Array()
	for sign_y: int in [-1, 1]:
		var y := BELT if sign_y < 0 else HEADER
		for sign_x: int in [-sign_y, sign_y]:
			wall.append(Vector3(sign_x * (_half(y) - 0.082), y, BACK))
			rubber.append(Vector3(sign_x * 0.634, 1.674 + sign_y * 0.233, BACK))
			pane.append(Vector3(sign_x * 0.607, 1.674 + sign_y * 0.206, BACK - 0.012))
	_paint.strip(wall, rubber, Vector3.BACK, WHITE)
	_interior.strip(wall, rubber, Vector3.FORWARD, SLATE)
	_trim.strip(rubber, pane, Vector3.BACK, RUBBER)
	_trim.strip(rubber, pane, Vector3.FORWARD, RUBBER)
	_glass.face(pane, Color.WHITE, Vector3.BACK)
	_trim.bevel_box(Vector3(0, 1.963, 0.112), Vector3(0.30, 0.058, 0.037), 0.01, SEAL)
	_stops.box(Vector3(0, 1.963, 0.134), Vector3(0.262, 0.033, 0.011), RED)
	for s: int in [-1, 1]:
		_paint.rod(Vector3(s*0.588,2.178,-1.067), Vector3(s*0.588,2.178,0.006), 0.009, EDGE)
		_trim.rod(Vector3(s*0.903,HEADER,-1.015),Vector3(s*0.903,HEADER,0.018),0.006,FOLD)

# Front points use (x,y), door points use (z,y). Offset follows the outward axis.
func _panel(points: PackedVector2Array, side: int, offset: float = 0.0) -> PackedVector3Array:
	var result := PackedVector3Array()
	for p: Vector2 in points:
		if side == 0:
			result.append(Vector3(p.x, p.y, _front(p.y)-offset))
		else:
			result.append(Vector3(side * (_half(p.y)+offset), p.y, p.x))
	return result

func _window(outer: PackedVector2Array, aperture: PackedVector2Array, pane: PackedVector2Array, side: int) -> void:
	var n := Vector3.FORWARD if side == 0 else Vector3.RIGHT * side
	var a := _panel(outer, side)
	var b := _panel(aperture, side)
	var c := _panel(pane, side, -0.013)
	var d := _panel(pane, side, -0.033)
	_paint.strip(a, b, n, WHITE)
	_trim.strip(b, c, n, RUBBER)
	for i: int in range(c.size()):
		var j := (i+1) % c.size()
		var inward := (Vector3(0, 1.65, -0.65) - c[i]).slide(n)
		_trim.quad(c[i], c[j], d[j], d[i], SEAL, inward)
	_trim.strip(d, _panel(aperture, side, -0.046), -n, SEAL)
	_interior.strip(_panel(aperture, side, -0.046), a, -n, SLATE)
	var glass_builder := _windscreen if side == 0 else _glass
	glass_builder.polygon(d, n, Color.WHITE)

func _front_window() -> void:
	var w := _half(BELT) - 0.095
	var t := _half(HEADER) - 0.095
	_window([
		Vector2(-0.67, BELT), Vector2(0.67, BELT), Vector2(w, BELT),
		Vector2(t, HEADER), Vector2(0.67, HEADER), Vector2(-0.67, HEADER),
		Vector2(-t, HEADER), Vector2(-w, BELT)], [
		Vector2(-0.772, 1.273), Vector2(0.772, 1.273), Vector2(0.824, 1.304),
		Vector2(0.791, 1.983), Vector2(0.711, 2.024), Vector2(-0.711, 2.024),
		Vector2(-0.791, 1.983), Vector2(-0.824, 1.304)], [
		Vector2(-0.760, 1.305), Vector2(0.760, 1.305), Vector2(0.788, 1.325),
		Vector2(0.759, 1.961), Vector2(0.702, 1.991), Vector2(-0.702, 1.991),
		Vector2(-0.759, 1.961), Vector2(-0.788, 1.325)], 0)
	for x: float in [-0.675, 0.034]:
		var pivot := Vector3(x, 1.238, _front(1.238)-0.02)
		_trim.rod(pivot, pivot + Vector3.BACK * 0.032, 0.021, SEAL, 8)
		_trim.rod(pivot, Vector3(x+0.288,1.357,_front(1.357)-0.014),0.012,RUBBER)
		_seam([Vector2(x+0.025,1.354),Vector2(x+0.312,1.372),Vector2(x+0.648,1.366)],0,0.012,SEAL,0.01)

func _door(side: int) -> void:
	var f := FRONT + 0.130
	var r := BACK - 0.082
	var top := _front(HEADER) + 0.130
	_window([
		Vector2(_front(BELT)+0.13,BELT), Vector2(-0.975,BELT), Vector2(-0.89,BELT),
		Vector2(-0.69,BELT), Vector2(-0.61,BELT), Vector2(-0.31,BELT),
		Vector2(r,BELT), Vector2(r,HEADER), Vector2(-0.22,HEADER),
		Vector2(-0.88,HEADER), Vector2(top,HEADER), Vector2(_front(1.36)+0.13,1.36)], [
		Vector2(-1.154,1.246), Vector2(-0.963,1.246), Vector2(-0.92,1.262),
		Vector2(-0.718,1.414), Vector2(-0.674,1.429), Vector2(-0.245,1.445),
		Vector2(-0.204,1.476), Vector2(-0.204,1.918), Vector2(-0.239,1.95),
		Vector2(-0.913,1.95), Vector2(-0.992,1.896), Vector2(-1.154,1.348)], [
		Vector2(-1.121,1.277), Vector2(-0.972,1.277), Vector2(-0.935,1.29),
		Vector2(-0.731,1.441), Vector2(-0.684,1.46), Vector2(-0.256,1.475),
		Vector2(-0.237,1.493), Vector2(-0.237,1.901), Vector2(-0.253,1.921),
		Vector2(-0.906,1.921), Vector2(-0.964,1.875), Vector2(-1.121,1.351)], side)
	var arch := PackedVector2Array()
	var lip := PackedVector2Array()
	var fold := PackedVector2Array()
	for i: int in range(13):
		var angle := PI * float(i) / 12.0
		var ray := Vector2(-cos(angle), sin(angle))
		arch.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.513, 0.455))
		lip.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.539, 0.484))
		fold.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.563, 0.507))
	var normal := Vector3.RIGHT * side
	var a := _panel(arch, side, 0.017)
	var b := _panel(lip, side, 0.018)
	var c := _panel(fold, side)
	var lining := _panel(arch, side, -0.330)
	var inner_arch := PackedVector2Array()
	for point: Vector2 in arch:
		inner_arch.append(Vector2(FENDER_Z, AXLE) + (point - Vector2(FENDER_Z, AXLE)) * 0.84)
	_trim.strip(_panel(inner_arch, side, -0.035), _panel(arch, side, 0.019), normal, GROOVE_COLOR, false)
	_paint.strip(a, b, normal, Color("#b1aa9c"), false)
	_trim.strip(_panel(arch, side, 0.016), _panel(arch, side, -0.02), normal, RUBBER, false)
	_paint.strip(b, c, normal + Vector3.UP, WHITE, false)
	for i: int in range(a.size()-1):
		_trim.quad(a[i], a[i+1], lining[i+1], lining[i], RUBBER, Vector3(0, AXLE, FENDER_Z)-a[i])
	# Continue the stamped wing behind the tyre into the recessed step.
	var edge := PackedVector2Array([Vector2(f,0.585),Vector2(fold[0].x,0.585)])
	for p: Vector2 in fold:
		if p.x > fold[0].x and p.x < r and p.y > 0.585:
			edge.append(p)
	edge.append(Vector2(r,0.594))
	edge.append(Vector2(r,BELT))
	edge.append(Vector2(_front(BELT)+0.13,BELT))
	edge.append(Vector2(f,0.82))
	_paint.polygon(_panel(edge,side),normal,WHITE)
	_paint.face(_panel([Vector2(f,0.585),Vector2(fold[0].x,0.585),
		Vector2(fold[0].x,AXLE),Vector2(f,AXLE)],side),WHITE,normal)
	_paint.face(_panel([Vector2(fold[0].x,0.585),fold[0],fold[1],fold[2]],side),WHITE,normal)
	_trim.bevel_box(Vector3(0.73*side,0.592,-0.05),Vector3(0.29,0.31,0.204),0.024,RUBBER)
	_steel.bevel_box(Vector3(0.818*side,0.396,-1.151),Vector3(0.266,0.065,0.278),0.014,FOLD)
	_seam([Vector2(-1.261,0.623),Vector2(-1.261,0.817),Vector2(-1.18,1.217),
		Vector2(-1.036,1.875),Vector2(-0.995,1.962),Vector2(-0.94,1.995),
		Vector2(-0.141,1.995),Vector2(-0.122,1.962),Vector2(-0.122,0.92),
		Vector2(-0.537,0.92),Vector2(-0.759,0.857),Vector2(-0.931,0.743),
		Vector2(-1.01,0.623),Vector2(-1.261,0.623)],side,0.0048,Color("#907c68"),0.004)
	_seam([Vector2(-1.19,1.041),Vector2(-0.47,1.055)],side,0.005,EDGE)
	_trim.bevel_box(Vector3(side*0.938,1.051,-0.301),Vector3(0.036,0.096,0.194),0.013,SEAL)
	_trim.bevel_box(Vector3(side*0.96,1.058,-0.301),Vector3(0.024,0.033,0.167),0.007,SLATE)
	_steel.rod(Vector3(side*0.93,0.974,-0.246),Vector3(side*0.949,0.974,-0.246),0.013,BRIGHT,8)

func _seam(points: PackedVector2Array, side: int, radius: float, color: Color, depth: float = 0.001) -> void:
	var line := _panel(points, side, depth)
	for i: int in range(1, line.size()):
		_trim.rod(line[i-1], line[i], radius, color)

func _mirror(side: int) -> void:
	var foot := Vector3(side*0.94,1.175,-1.134)
	var elbow := Vector3(side*1.12,1.226,-1.151)
	_trim.bevel_box(foot,Vector3(0.043,0.108,0.072),0.01,SEAL)
	_trim.rod(foot,elbow,0.017,RUBBER)
	_trim.rod(elbow,Vector3(side*1.12,1.435,-1.151),0.016,SEAL)
	var p := Vector3(side*1.16,1.453,-1.093)
	_trim.bevel_box(p,Vector3(0.13,0.296,0.117),0.027,RUBBER)
	_mirror_faces.bevel_box(p+Vector3.BACK*0.06,Vector3(0.11,0.256,0.008),0.003,Color("#a8becb"))

func _dashboard() -> void:
	var dash := Color("#343c43")
	var upholstery := Color("#404951")
	_interior.bevel_box(Vector3(0, 1.102, -1.071), Vector3(1.65, 0.163, 0.426), 0.035, dash)
	_interior.bevel_box(Vector3(-0.41, 1.201, -1.161), Vector3(0.457, 0.116, 0.232), 0.043, RUBBER)
	for side: int in [-1, 1]:
		var x := 0.432 * side
		_interior.bevel_box(Vector3(x, 1.106, -0.473), Vector3(0.636, 0.156, 0.56), 0.058, upholstery)
		_interior.bevel_box(Vector3(x, 1.349, -0.244), Vector3(0.606, 0.502, 0.170), 0.069, dash)
		_interior.bevel_box(Vector3(x, 1.352, -0.329), Vector3(0.401, 0.428, 0.069), 0.032, upholstery)
		for pin: float in [-0.105, 0.105]:
			_interior.rod(Vector3(x+pin, 1.568, -0.243), Vector3(x+pin, 1.694, -0.243), 0.012, BRIGHT)
		_interior.bevel_box(Vector3(x, 1.703, -0.234), Vector3(0.329, 0.168, 0.137), 0.041, upholstery)
		_interior.bevel_box(Vector3(x, 1.996, -1.035), Vector3(0.511, 0.085, 0.049), 0.016, SLATE)
		_interior.bevel_box(Vector3(side * 0.823, 1.090, -0.637), Vector3(0.126, 0.304, 0.749), 0.04, dash)
	var centre := Vector3(-0.414, 1.315, -0.911)
	var u := Vector3.RIGHT
	var v := Vector3(0, 0.559, -0.829)
	_interior.rod(centre, centre + Vector3(0, -0.238, -0.231), 0.043, SEAL)
	_interior.bevel_box(centre, Vector3(0.113, 0.073, 0.078), 0.02, RUBBER)
	for i: int in range(20):
		var angle := TAU * float(i) / 20.0
		var next := angle + TAU / 20.0
		var a := centre + (u * cos(angle) + v * sin(angle)) * 0.174
		var b := centre + (u * cos(next) + v * sin(next)) * 0.174
		_interior.rod(a, b, 0.015, SEAL, 7)
		if i in [0, 10, 15]:
			_interior.rod(centre, a, 0.016, RUBBER)
	_interior.rod(Vector3(0, 2.035, -1.036), Vector3(0, 1.923, -1.043), 0.009, RUBBER)
	_interior.bevel_box(Vector3(0, 1.923, -1.043), Vector3(0.220, 0.063, 0.035), 0.012, SEAL)

# Small trapezoids in the face of the pressed-metal nose.
func _recess(centre: float, y: float, width: float, height: float, taper: float, z: float,
		color: Color, frame: Color, body: Builder) -> void:
	var w := width * 0.5
	var h := height * 0.5
	var points := PackedVector2Array([Vector2(-w+taper+0.013, -h), Vector2(w-taper-0.013, -h),
		Vector2(w-taper, -h+0.011), Vector2(w, h-0.008), Vector2(w-0.009, h),
		Vector2(-w+0.009, h), Vector2(-w, h-0.008), Vector2(-w+taper, -h+0.011)])
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for p: Vector2 in points:
		outer.append(Vector3(centre+p.x, y+p.y, z-0.012))
		inner.append(Vector3(centre+p.x*(1-0.017/width), y+p.y*(1-0.017/height), z))
	_steel.strip(outer, inner, Vector3.FORWARD, frame)
	body.face(inner, color, Vector3.FORWARD)

func _fascia() -> void:
	_recess(0,0.706,0.876,0.142,0.037,-1.436,Color("#111316"),FOLD,_trim)
	for row: int in range(3):
		_trim.box(Vector3(0,0.669+row*0.036,-1.448),Vector3(0.784+row*0.024,0.012,0.013),Color("#353335"))
	# Open lozenge with a forked centre in a bright oval bezel.
	var silver := Color("#e0d9ce")
	for i: int in range(18):
		var a := TAU*i/18.0
		var b := TAU*(i+1)/18.0
		_steel.rod(Vector3(0.124*cos(a),0.707+0.069*sin(a),-1.465),
			Vector3(0.124*cos(b),0.707+0.069*sin(b),-1.465),0.009,silver)
	for s: int in [-1,1]:
		_steel.rod(Vector3(s*0.066,0.761,-1.468),Vector3(0,0.697,-1.47),0.009,silver)
		_steel.rod(Vector3(s*0.108,0.721,-1.468),Vector3(0,0.697,-1.47),0.007,silver)
		_seam([Vector2(0.512*s,0.818),Vector2(0.576*s,1.207),Vector2(0.747*s,1.272)],0,0.005,EDGE)
	_steel.rod(Vector3(0,0.697,-1.47),Vector3(0,0.641,-1.47),0.012,silver)
	_seam([Vector2(-0.835,0.823),Vector2(0,0.809),Vector2(0.835,0.823)],0,0.005,FOLD)
	_trim.bevel_box(Vector3(0,0.591,-1.385),Vector3(1.829,0.043,0.138),0.012,SEAL)
	_paint.bevel_box(Vector3(0,0.469,-1.389),Vector3(1.91,0.247,0.218),0.034,WHITE)
	_recess(0,0.475,0.879,0.127,0.028,-1.501,SEAL,FOLD,_trim)
	for i: int in range(3):
		_trim.box(Vector3(0,0.448+i*0.029,-1.508),Vector3(0.79,0.009,0.01),SLATE)
	for s: int in [-1,1]:
		_recess(s*0.683,0.479,0.215,0.114,0.011,-1.501,Color("#bd691c"),EDGE,_indicators)
		_indicators.box(Vector3(s*0.683,0.452,-1.506),Vector3(0.165,0.014,0.005),Color("#f5a942"))
	_steel.bevel_box(Vector3(0,0.39,-1.519),Vector3(0.463,0.098,0.023),0.009,Color("#857562"))

func _corner_indicator(side: int) -> void:
	# Follow the pressed cab corner, rather than putting a box on top of it.
	var curve := PackedVector2Array([Vector2(0.790,-1.439),Vector2(0.837,-1.439),
		Vector2(0.887,-1.395),Vector2(0.936,-1.301)])
	var normal := Vector3.FORWARD + Vector3.RIGHT * side * 0.5
	for i: int in range(curve.size()-1):
		var a := curve[i]
		var b := curve[i+1]
		_trim.quad(Vector3(side*a.x,0.615,a.y),Vector3(side*b.x,0.615,b.y),
			Vector3(side*b.x,0.806,b.y),Vector3(side*a.x,0.806,a.y),FOLD,normal)
		var lower := 0.632
		var upper := 0.795
		_indicators.quad(Vector3(side*a.x,lower,a.y-0.003),Vector3(side*b.x,lower,b.y-0.003),
			Vector3(side*b.x,upper,b.y-0.003),Vector3(side*a.x,upper,a.y-0.003),
			AMBER.lightened(0.035*float(i)),normal)
		for j: int in range(4):
			var y := 0.639 + 0.021*j
			_indicators.quad(Vector3(side*a.x,y,a.y-0.004),Vector3(side*b.x,y,b.y-0.004),
				Vector3(side*b.x,y+0.003,b.y-0.004),Vector3(side*a.x,y+0.003,a.y-0.004),
				Color("#dc944b"),normal)
func _lighting(side: int) -> void:
	# Glass flutes, reflector and amber corner lens wrap around the front corner.
	var x := side * 0.639
	_recess(x, 0.716, 0.313, 0.196, -0.006, -1.432, FOLD, SLATE, _steel)
	# Shallow plated reflector bowl, individual bulb and clear fluted lens.
	var rim := PackedVector3Array([Vector3(x-0.125,0.65,-1.451),Vector3(x+0.125,0.65,-1.451),Vector3(x+0.125,0.78,-1.451),Vector3(x-0.125,0.78,-1.451)])
	var bowl := PackedVector3Array([Vector3(x-0.047,0.69,-1.437),Vector3(x+0.047,0.69,-1.437),Vector3(x+0.047,0.74,-1.437),Vector3(x-0.047,0.74,-1.437)])
	_reflector.strip(rim, bowl, Vector3.FORWARD, Color("#ede5cd"))
	_reflector.face(bowl, Color("#c1ccce"), Vector3.FORWARD)
	_lamps.bevel_box(Vector3(x, 0.716, -1.451), Vector3(0.035, 0.030, 0.016), 0.008, Color("#fff7db"))
	for i: int in range(13):
		var rib_x := x+0.019*(i-6)
		_lens.box(Vector3(rib_x, 0.715, -1.466), Vector3(0.003, 0.123, 0.003), Color("#e4e6df"))
	_lens.bevel_box(Vector3(x, 0.715, -1.462), Vector3(0.254, 0.140, 0.006), 0.003, Color("#d9e3df"))
	_corner_indicator(side)
	_steel.bevel_box(Vector3(side*0.927, 0.731, -1.257), Vector3(0.019, 0.107, 0.118), 0.007, FOLD)
	_indicators.bevel_box(Vector3(side*0.934, 0.729, -1.261), Vector3(0.015, 0.091, 0.096), 0.007, AMBER)
	# Individual rear lamp housings hang below the wooden tailgate.
	_trim.bevel_box(Vector3(side*0.728, 0.718, 1.5100), Vector3(0.346, 0.190, 0.075), 0.015, SEAL)
	_steel.bevel_box(Vector3(side*0.728, 0.622, 1.5100), Vector3(0.363, 0.032, 0.101), 0.009, FOLD)
	_stops.bevel_box(Vector3(side*0.722, 0.720, 1.5520), Vector3(0.169, 0.124, 0.024), 0.011, RED)
	_reverse.bevel_box(Vector3(side*0.609, 0.720, 1.5500), Vector3(0.046, 0.121, 0.022), 0.008, BRIGHT)
	_indicators.bevel_box(Vector3(side*0.846, 0.720, 1.5500), Vector3(0.063, 0.121, 0.024), 0.008, AMBER)
	_tail_lens.bevel_box(Vector3(side*0.722,0.720,1.5700),Vector3(0.166,0.121,0.003),0.001,Color("#de5547"))
	_tail_lens.bevel_box(Vector3(side*0.609,0.720,1.5680),Vector3(0.044,0.118,0.003),0.001,Color("#cfd8d7"))
	_tail_lens.bevel_box(Vector3(side*0.846,0.720,1.5700),Vector3(0.061,0.118,0.003),0.001,Color("#ec9a48"))
	for i: int in range(4):
		_stops.box(Vector3(side*0.722, 0.682+i*0.024, 1.5650), Vector3(0.145, 0.006, 0.004), Color("#b5352c"))
		_reverse.box(Vector3(side*0.609, 0.682+i*0.024, 1.5620), Vector3(0.038, 0.005, 0.003), Color("#aebdbc"))
		_indicators.box(Vector3(side*0.846, 0.682+i*0.024, 1.5640), Vector3(0.050, 0.005, 0.003), Color("#e8a34c"))

	# Vertical prisms cross the horizontal ribs on the insides of the rear lenses.
	for i: int in range(13):
		var rib_x := 0.652 + 0.0115 * i
		_tail_lens.box(Vector3(side * rib_x, 0.720, 1.5720), Vector3(0.002, 0.097, 0.0015), Color("#ff8c76"))
	for x_offset: float in [0.568, 0.889]:
		_steel.rod(Vector3(side*x_offset, 0.72, 1.5460), Vector3(side*x_offset, 0.72, 1.59), 0.007, FOLD, 6)
