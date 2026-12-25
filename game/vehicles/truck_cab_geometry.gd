extends RefCounted
## The cab is a hollow shell. Separate reveals return into the window openings
## so there is no painted panel behind the glass or coincident door skin.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Dimensions = preload("res://game/vehicles/truck_dimensions.gd")
const WHITE := Color("#eeece3")
const EDGE := Color("#d7d4cb")
const FOLD := Color("#767779")
const SEAL := Color("#1b2024")
const RUBBER := Color("#232529")
const GROOVE_COLOR := Color("#232323")
const SLATE := Color("#343c44")
const BRIGHT := Color("#b2b5b1")
const AMBER := Color("#c7762c")
const RED := Color("#aa2320")
const BELT := 1.035
const HEADER := 2.044
const FRONT := -1.55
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
		builder.reshape(Dimensions.CAB_SCALE, Dimensions.CAB_OFFSET, Dimensions.BED_SCALE, Dimensions.BED_OFFSET)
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
	return FRONT + maxf(0.0, y - BELT) * 0.30

func _half(y: float) -> float:
	return 0.932 - maxf(0.0, y - BELT) * 0.046

func _section(y: float, w: float, z: float, end: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-w+0.095, y, z), Vector3(w-0.095, y, z),
		Vector3(w-0.044, y, z+0.043), Vector3(w, y, z+0.130),
		Vector3(w, y, end-0.082), Vector3(w-0.082, y, end),
		Vector3(-w+0.082, y, end), Vector3(-w, y, end-0.082),
		Vector3(-w, y, z+0.130), Vector3(-w+0.044, y, z+0.043)])

func _shell() -> void:
	var rows: Array[PackedVector3Array] = []
	for y: float in [0.585, BELT, HEADER]:
		rows.append(_section(y, _half(y), _front(y), BACK))
	rows.append(_section(2.114, 0.863, -1.21, 0.081))
	rows.append(_section(2.174, 0.805, -1.158, 0.024))
	rows.append(_section(2.20, 0.709, -1.071, -0.068))
	for i: int in range(rows.size()-1):
		for j: int in range(rows[i].size()):
			if (i <= 1 and j in [3, 7]) or (i == 1 and j == 0):
				continue
			var k := (j + 1) % rows[i].size()
			var a := rows[i][j]
			var b := rows[i][k]
			var normal := Vector3.UP.cross(b - a)
			_paint.quad(a, b, rows[i+1][k], rows[i+1][j], WHITE, normal)
	_paint.face(rows[-1], WHITE, Vector3.UP)
	_interior.face(rows[2], SLATE, Vector3.DOWN)
	_interior.face(rows[1], SLATE, Vector3.UP)
	_interior.face(rows[0], SLATE, Vector3.DOWN)
	_interior.box(Vector3(0, 1.548, 0.040), Vector3(1.63, 1.016, 0.068), Color("#46505a"))
	# The gasket on the rear wall and high brake light sit in the cab-to-bed gap.
	_trim.bevel_box(Vector3(0, 1.94, 0.112), Vector3(0.30, 0.058, 0.037), 0.01, SEAL)
	_stops.box(Vector3(0, 1.94, 0.134), Vector3(0.262, 0.033, 0.011), RED)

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
		Vector2(-0.701, 1.065), Vector2(0.701, 1.065), Vector2(0.816, 1.122),
		Vector2(0.778, 1.978), Vector2(0.689, 2.030), Vector2(-0.689, 2.030),
		Vector2(-0.778, 1.978), Vector2(-0.816, 1.122)], [
		Vector2(-0.689, 1.099), Vector2(0.689, 1.099), Vector2(0.783, 1.142),
		Vector2(0.747, 1.959), Vector2(0.672, 1.999), Vector2(-0.672, 1.999),
		Vector2(-0.747, 1.959), Vector2(-0.783, 1.142)], 0)
	# Centre pivot, angled metal arm and the short rubber blade on the sheet.
	_trim.rod(Vector3(0.06, 1.026, -1.547), Vector3(0.06, 1.026, -1.588), 0.023, SEAL, 10)
	_trim.rod(Vector3(0.06, 1.026, -1.584), Vector3(-0.429, 1.192, -1.518), 0.013, RUBBER)
	_trim.rod(Vector3(-0.109, 1.184, -1.521), Vector3(-0.706, 1.210, -1.514), 0.009, SEAL)
	_trim.rod(Vector3(-0.295, 1.192, -1.528), Vector3(-0.596, 1.205, -1.522), 0.007, SLATE)

func _door(side: int) -> void:
	var f := FRONT + 0.130
	var r := BACK - 0.082
	var top := _front(HEADER) + 0.130
	# Corresponding vertices let the door wrap the stepped lower window sill
	# without filling it. Keep the low observation corner ahead of the elbow.
	_window([
		Vector2(f, BELT), Vector2(-0.965, BELT), Vector2(-0.9, BELT),
		Vector2(-0.69, BELT), Vector2(-0.61, BELT), Vector2(-0.1, BELT),
		Vector2(r, BELT), Vector2(r, HEADER), Vector2(-0.12, HEADER),
		Vector2(-0.92, HEADER), Vector2(top, HEADER), Vector2(_front(1.217)+0.130, 1.217)], [
		Vector2(-1.346, 1.139), Vector2(-1.081, 1.139), Vector2(-1.043, 1.154),
		Vector2(-0.817, 1.350), Vector2(-0.775, 1.363), Vector2(-0.159, 1.363),
		Vector2(-0.119, 1.399), Vector2(-0.119, 1.939), Vector2(-0.157, 1.978),
		Vector2(-0.994, 1.978), Vector2(-1.082, 1.925), Vector2(-1.346, 1.217)], [
		Vector2(-1.317, 1.168), Vector2(-1.096, 1.168), Vector2(-1.06, 1.181),
		Vector2(-0.835, 1.374), Vector2(-0.783, 1.391), Vector2(-0.177, 1.391),
		Vector2(-0.148, 1.414), Vector2(-0.148, 1.925), Vector2(-0.175, 1.949),
		Vector2(-0.989, 1.949), Vector2(-1.058, 1.906), Vector2(-1.317, 1.215)], side)
	_seam([Vector2(-0.320, 1.387), Vector2(-0.320, 1.956)], side, 0.011, SEAL, -0.024)
	_seam([Vector2(-0.319, 1.598), Vector2(-0.142, 1.598)], side, 0.007, SLATE, -0.025)
	var arch := PackedVector2Array()
	var lip := PackedVector2Array()
	var fold := PackedVector2Array()
	for i: int in range(13):
		var angle := PI * float(i) / 12.0
		var ray := Vector2(-cos(angle), sin(angle))
		arch.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.523, 0.442))
		lip.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.548, 0.465))
		fold.append(Vector2(FENDER_Z, AXLE) + ray * Vector2(0.575, 0.491))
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
	# The step cutout aft of the front wheel leaves the tank and footplate visible.
	var start_y := AXLE + 0.491 * sqrt(maxf(0.0, 1.0 - pow((f - FENDER_Z) / 0.575, 2.0)))
	var edge := PackedVector2Array([Vector2(f, maxf(0.585, start_y))])
	for point: Vector2 in fold:
		if point.x > f and point.x < -0.16 and point.y > 0.585:
			edge.append(point)
	edge.append(Vector2(-0.16, 0.675))
	edge.append(Vector2(r, 0.675))
	for i: int in range(edge.size() - 1):
		var lower_a := edge[i]
		var lower_b := edge[i+1]
		var panel := _panel([lower_a, lower_b, Vector2(lower_b.x, BELT), Vector2(lower_a.x, BELT)], side)
		_paint.face(panel, WHITE, normal)
	# Close the beam-to-cab return: the bumper and the wheel opening are
	# part of the same lower side pressing, not two disconnected shells.
	_paint.face(_panel([Vector2(-1.47, 0.585), Vector2(f, 0.585),
		Vector2(fold[0].x, 0.585), Vector2(fold[0].x, AXLE),
		Vector2(-1.47, 0.395)], side, -0.004), WHITE, normal)
	_paint.face(_panel([Vector2(-1.46, 0.56), Vector2(fold[0].x, 0.56),
		Vector2(fold[0].x, 0.73), Vector2(-1.46, 0.73)], side, -0.025), WHITE, normal)
	# Inner splash panel hides the body seam behind the tyre from oblique views.
	_trim.box(Vector3(side * 0.62, 0.56, -1.13), Vector3(0.20, 0.40, 0.55), RUBBER)
	_trim.bevel_box(Vector3(0.760*side, 0.625, -0.077), Vector3(0.28, 0.35, 0.23), 0.025, Color("#353430"))
	_steel.bevel_box(Vector3(0.807*side, 0.398, -0.085), Vector3(0.265, 0.082, 0.24), 0.018, FOLD)
	for i: int in range(4):
		_trim.box(Vector3((0.79+0.04*i)*side, 0.446, -0.085), Vector3(0.022, 0.014, 0.21), RUBBER)
	_seam([Vector2(f+0.008, 0.621), Vector2(f+0.008, 1.087), Vector2(-1.145, 1.930),
		Vector2(-1.107, 1.983), Vector2(-1.047, 2.026), Vector2(-0.104, 2.026),
		Vector2(-0.050, 1.982), Vector2(-0.050, 0.971), Vector2(-0.105, 0.924),
		Vector2(-0.52, 0.924), Vector2(-0.685, 0.91), Vector2(-0.858, 0.846),
		Vector2(-0.981, 0.740), Vector2(-1.064, 0.621), Vector2(f+0.008, 0.621)],
		side, 0.0048, Color("#69685f"), 0.004)
	_trim.bevel_box(Vector3(0.933*side, 1.056, -0.240), Vector3(0.034, 0.085, 0.227), 0.014, SEAL)
	_trim.bevel_box(Vector3(0.951*side, 1.067, -0.240), Vector3(0.024, 0.036, 0.202), 0.009, SLATE)
	_steel.rod(Vector3(0.93*side, 0.985, -0.158), Vector3(0.94*side, 0.985, -0.158), 0.014, FOLD, 8)
	# Recessed ribbed tread below the leading edge of each door.
	_trim.bevel_box(Vector3(0.931*side, 0.458, -1.225), Vector3(0.031, 0.151, 0.303), 0.01, Color("#403c35"))
	_steel.bevel_box(Vector3(0.93*side, 0.388, -1.225), Vector3(0.13, 0.032, 0.31), 0.009, Color("#756e64"))
	for rail: int in range(3):
		_trim.box(Vector3((0.951+rail*0.017)*side, 0.406, -1.225), Vector3(0.009, 0.007, 0.295), RUBBER)
	# Lock cylinder, recessed handle and the two small exposed hinge seams.
	_steel.rod(Vector3(0.935*side, 0.985, -0.158), Vector3(0.946*side, 0.985, -0.158), 0.012, BRIGHT, 8)
	_trim.rod(Vector3(0.947*side, 0.985, -0.163), Vector3(0.947*side, 0.985, -0.153), 0.002, SEAL, 4)
	for y: float in [0.79, 1.18]:
		var hinge_z := _front(y) + 0.145
		_trim.bevel_box(Vector3(side * (_half(y) - 0.004), y, hinge_z), Vector3(0.020, 0.069, 0.047), 0.005, FOLD)
		_steel.rod(Vector3(side * (_half(y) + 0.007), y - 0.026, hinge_z), Vector3(side * (_half(y) + 0.007), y + 0.026, hinge_z), 0.007, FOLD, 8)
	_seam([Vector2(-1.28, 1.193), Vector2(-1.17, 1.65), Vector2(-1.11, 1.90)], side, 0.006, SEAL, -0.014)

func _seam(points: PackedVector2Array, side: int, radius: float, color: Color, depth: float = 0.001) -> void:
	var line := _panel(points, side, depth)
	for i: int in range(1, line.size()):
		_trim.rod(line[i-1], line[i], radius, color)

func _mirror(side: int) -> void:
	for y: float in [1.207, 1.710]:
		var z := -1.381 if y < 1.5 else -1.238
		var x := _half(y) * side
		_trim.bevel_box(Vector3(x, y, z), Vector3(0.055, 0.099, 0.063), 0.013, RUBBER)
		var lower := y < 1.5
		var mount := Vector3(1.069*side, y, -1.34)
		_trim.rod(Vector3(x, y, z), mount, 0.012, SEAL)
		_trim.rod(mount, Vector3(1.069*side, 1.40 if lower else 1.52, -1.34), 0.012, SEAL)
	_trim.bevel_box(Vector3(1.069*side, 1.455, -1.326), Vector3(0.183, 0.326, 0.114), 0.030, RUBBER)
	_trim.rod(Vector3(1.069*side, 1.296, -1.38), Vector3(1.069*side, 1.480, -1.38), 0.016, SEAL)
	_steel.bevel_box(Vector3(1.069*side, 1.455, -1.268), Vector3(0.146, 0.275, 0.012), 0.008, Color("#40494b"))
	_mirror_faces.bevel_box(Vector3(1.069*side, 1.455, -1.260), Vector3(0.132, 0.258, 0.008), 0.010, Color("#a8becb"))
	_mirror_faces.box(Vector3(1.069*side, 1.520, -1.255), Vector3(0.109, 0.07, 0.002), Color("#c4d2d7"))

func _dashboard() -> void:
	var dash := Color("#343c43")
	var upholstery := Color("#404951")
	_interior.bevel_box(Vector3(0, 1.102, -1.227), Vector3(1.727, 0.163, 0.467), 0.035, dash)
	_interior.bevel_box(Vector3(-0.41, 1.201, -1.161), Vector3(0.457, 0.116, 0.232), 0.043, RUBBER)
	for side: int in [-1, 1]:
		var x := 0.432 * side
		_interior.bevel_box(Vector3(x, 1.106, -0.473), Vector3(0.636, 0.156, 0.56), 0.058, upholstery)
		_interior.bevel_box(Vector3(x, 1.349, -0.244), Vector3(0.606, 0.502, 0.170), 0.069, dash)
		_interior.bevel_box(Vector3(x, 1.352, -0.329), Vector3(0.401, 0.428, 0.069), 0.032, upholstery)
		for pin: float in [-0.105, 0.105]:
			_interior.rod(Vector3(x+pin, 1.568, -0.243), Vector3(x+pin, 1.694, -0.243), 0.012, BRIGHT)
		_interior.bevel_box(Vector3(x, 1.703, -0.234), Vector3(0.329, 0.168, 0.137), 0.041, upholstery)
		_interior.bevel_box(Vector3(x, 1.996, -1.149), Vector3(0.511, 0.085, 0.049), 0.016, SLATE)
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
	_interior.rod(Vector3(0, 2.035, -1.132), Vector3(0, 1.923, -1.123), 0.009, RUBBER)
	_interior.bevel_box(Vector3(0, 1.923, -1.123), Vector3(0.220, 0.063, 0.035), 0.012, SEAL)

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
	# Two radiator openings split by a painted rib. The inset dark return and
	# thin horizontal louvres remain inside the bumper's foremost plane.
	for row: int in range(2):
		var y := 0.696 + row * 0.087
		var width := 0.764 + row * 0.075
		_recess(0, y, width, 0.072, 0.022, -1.557, Color("#101319"), FOLD, _trim)
		_trim.box(Vector3(0, y-0.008, -1.561), Vector3(width-0.079, 0.011, 0.005), RUBBER)
	_seam([Vector2(-0.799, 0.847), Vector2(0, 0.833), Vector2(0.799, 0.847)], 0, 0.004, FOLD)
	for side: int in [-1, 1]:
		_seam([Vector2(side*0.794, 0.610), Vector2(side*0.794, BELT),
			Vector2(side*0.702, 1.065)], 0, 0.004, FOLD)
		_seam([Vector2(0.439*side, 0.599), Vector2(0.502*side, 0.807),
			Vector2(0.797*side, 0.815)], 0, 0.004, FOLD)
		_trim.rod(Vector3(0.799*side, 0.847, -1.551), Vector3(0.889*side, 0.847, -1.508), 0.004, FOLD)
		_trim.rod(Vector3(0.889*side, 0.847, -1.508), Vector3(0.933*side, 0.847, -1.420), 0.004, FOLD)
	# Body-coloured bumper with rolled corners, a narrow seam and blank plate.
	_paint.bevel_box(Vector3(0, 0.548, -1.466), Vector3(1.82, 0.126, 0.148), 0.015, WHITE)
	_trim.bevel_box(Vector3(0, 0.586, -1.504), Vector3(1.821, 0.04, 0.115), 0.015, SEAL)
	_paint.bevel_box(Vector3(0, 0.464, -1.495), Vector3(1.90, 0.228, 0.176), 0.035, WHITE)
	_paint.bevel_box(Vector3(0, 0.454, -1.589), Vector3(0.492, 0.151, 0.022), 0.005, EDGE)
	for side: int in [-1, 1]:
		_trim.rod(Vector3(side*0.769, 0.381, -1.583), Vector3(side*0.769, 0.547, -1.583), 0.003, FOLD)
		_steel.rod(Vector3(side*0.215, 0.483, -1.599), Vector3(side*0.215, 0.483, -1.6005), 0.005, BRIGHT)

func _corner_indicator(side: int) -> void:
	# Follow the pressed cab corner, rather than putting a box on top of it.
	var curve := PackedVector2Array([Vector2(0.790,-1.562),Vector2(0.837,-1.562),
		Vector2(0.887,-1.518),Vector2(0.936,-1.424)])
	var normal := Vector3.FORWARD + Vector3.RIGHT * side * 0.5
	for i: int in range(curve.size()-1):
		var a := curve[i]
		var b := curve[i+1]
		_trim.quad(Vector3(side*a.x,0.666,a.y),Vector3(side*b.x,0.666,b.y),
			Vector3(side*b.x,0.794,b.y),Vector3(side*a.x,0.794,a.y),FOLD,normal)
		var lower := 0.683
		var upper := 0.775
		_indicators.quad(Vector3(side*a.x,lower,a.y-0.003),Vector3(side*b.x,lower,b.y-0.003),
			Vector3(side*b.x,upper,b.y-0.003),Vector3(side*a.x,upper,a.y-0.003),
			AMBER.lightened(0.035*float(i)),normal)
		for j: int in range(4):
			var y := 0.692 + 0.023*j
			_indicators.quad(Vector3(side*a.x,y,a.y-0.004),Vector3(side*b.x,y,b.y-0.004),
				Vector3(side*b.x,y+0.003,b.y-0.004),Vector3(side*a.x,y+0.003,a.y-0.004),
				Color("#dc944b"),normal)
func _lighting(side: int) -> void:
	# Glass flutes, reflector and amber corner lens wrap around the front corner.
	var x := side * 0.639
	_recess(x, 0.716, 0.297, 0.177, -0.006, -1.555, FOLD, SLATE, _steel)
	# Shallow plated reflector bowl, individual bulb and clear fluted lens.
	var rim := PackedVector3Array([Vector3(x-0.125,0.65,-1.574),Vector3(x+0.125,0.65,-1.574),Vector3(x+0.125,0.78,-1.574),Vector3(x-0.125,0.78,-1.574)])
	var bowl := PackedVector3Array([Vector3(x-0.047,0.69,-1.560),Vector3(x+0.047,0.69,-1.560),Vector3(x+0.047,0.74,-1.560),Vector3(x-0.047,0.74,-1.560)])
	_reflector.strip(rim, bowl, Vector3.FORWARD, Color("#b9b7a9"))
	_reflector.face(bowl, Color("#8d9496"), Vector3.FORWARD)
	_lamps.bevel_box(Vector3(x, 0.716, -1.574), Vector3(0.035, 0.030, 0.016), 0.008, Color("#bab7a3"))
	for i: int in range(13):
		var rib_x := x+0.019*(i-6)
		_lens.box(Vector3(rib_x, 0.715, -1.589), Vector3(0.003, 0.123, 0.003), Color("#e4e6df"))
	_lens.bevel_box(Vector3(x, 0.715, -1.585), Vector3(0.254, 0.140, 0.006), 0.003, Color("#d9e3df"))
	_corner_indicator(side)
	_steel.bevel_box(Vector3(side*0.927, 0.731, -1.38), Vector3(0.019, 0.107, 0.118), 0.007, FOLD)
	_indicators.bevel_box(Vector3(side*0.934, 0.729, -1.384), Vector3(0.015, 0.091, 0.096), 0.007, AMBER)
	# Individual rear lamp housings hang below the wooden tailgate.
	_trim.bevel_box(Vector3(side*0.728, 0.718, 1.546), Vector3(0.346, 0.190, 0.075), 0.015, SEAL)
	_steel.bevel_box(Vector3(side*0.728, 0.622, 1.546), Vector3(0.363, 0.032, 0.101), 0.009, FOLD)
	_stops.bevel_box(Vector3(side*0.722, 0.720, 1.588), Vector3(0.169, 0.124, 0.024), 0.011, RED)
	_reverse.bevel_box(Vector3(side*0.609, 0.720, 1.586), Vector3(0.046, 0.121, 0.022), 0.008, BRIGHT)
	_indicators.bevel_box(Vector3(side*0.846, 0.720, 1.586), Vector3(0.063, 0.121, 0.024), 0.008, AMBER)
	_tail_lens.bevel_box(Vector3(side*0.722,0.720,1.606),Vector3(0.166,0.121,0.003),0.001,Color("#de5547"))
	_tail_lens.bevel_box(Vector3(side*0.609,0.720,1.604),Vector3(0.044,0.118,0.003),0.001,Color("#cfd8d7"))
	_tail_lens.bevel_box(Vector3(side*0.846,0.720,1.606),Vector3(0.061,0.118,0.003),0.001,Color("#ec9a48"))
	for i: int in range(4):
		_stops.box(Vector3(side*0.722, 0.682+i*0.024, 1.601), Vector3(0.145, 0.006, 0.004), Color("#b5352c"))
		_reverse.box(Vector3(side*0.609, 0.682+i*0.024, 1.598), Vector3(0.038, 0.005, 0.003), Color("#aebdbc"))
		_indicators.box(Vector3(side*0.846, 0.682+i*0.024, 1.600), Vector3(0.050, 0.005, 0.003), Color("#e8a34c"))

	# Vertical prisms cross the horizontal ribs on the insides of the rear lenses.
	for i: int in range(13):
		var rib_x := 0.652 + 0.0115 * i
		_tail_lens.box(Vector3(side * rib_x, 0.720, 1.608), Vector3(0.002, 0.097, 0.0015), Color("#ff8c76"))
	for x_offset: float in [0.568, 0.889]:
		_steel.rod(Vector3(side*x_offset, 0.72, 1.582), Vector3(side*x_offset, 0.72, 1.59), 0.007, FOLD, 6)
