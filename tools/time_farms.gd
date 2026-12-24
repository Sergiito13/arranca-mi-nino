extends RefCounted
## Farm fronts on the LP-1. Indices refer to the 2 m samples of the original
## path, increasing uphill. Distances from its centre allow for the wider road.
const Builder = preload("res://tools/diorama_mesh_builder.gd")
const WALL_OFFSET := 6.85
const LIMIT := 5.75
enum Front { STONE, LATTICE, WHITE_NET, GREEN_NET, REEDS, HIGH_NET }

# Bounds are estimates from the pictured foreground, not cadastral boundaries.
# Negative side = left uphill, including when a photograph faces downhill.
const FRONTS := [
	[582, 598, 1, Front.STONE],                          # 001-002
	[1127, 1141, -1, Front.HIGH_NET],                    # 047
	[1184, 1196, -1, Front.LATTICE], [1185, 1195, 1, Front.GREEN_NET], # 050
	[1236, 1253, -1, Front.HIGH_NET], [1241, 1253, 1, Front.REEDS],   # 055-056
	[1269, 1279, -1, Front.LATTICE], [1272, 1280, 1, Front.LATTICE], # 058
	[1293, 1307, 1, Front.LATTICE], [1296, 1304, -1, Front.LATTICE], # 059
	[1318, 1323, -1, Front.LATTICE], [1343, 1351, 1, Front.LATTICE], # 060, 065
	[1457, 1469, -1, Front.LATTICE], [1469, 1477, -1, Front.STONE],  # 072
	[1562, 1575, 1, Front.WHITE_NET], [1567, 1578, -1, Front.LATTICE], # 075-076
	[1621, 1630, 1, Front.LATTICE],                      # 082
	[2053, 2061, 1, Front.STONE], [2076, 2089, 1, Front.STONE], # 104-107
	[2314, 2326, 1, Front.STONE], [2368, 2381, 1, Front.STONE], # 120, 123
]
# First sample, last sample, side, rows. Only the near-field groves are
# anchored to the photographs. Spacing and counts are artistic estimates.
const GROVES := [
	[582, 599, 1, 3], [583, 593, -1, 3],
	[1186, 1197, -1, 2], [1186, 1196, 1, 3],
	[1270, 1279, -1, 2], [1294, 1307, 1, 3], [1301, 1314, -1, 3],
	[1316, 1327, -1, 2], [1343, 1374, 1, 3],
	[1456, 1470, -1, 2], [1463, 1482, 1, 3], [1621, 1632, -1, 2],
]

var _masonry := Builder.new()
var _details := Builder.new()
var _trunks := Builder.new()
var _leaves := Builder.new()
var _palms := PackedVector3Array()
var _rng := RandomNumberGenerator.new()

func build(world) -> void:
	_rng.seed = 42029
	for front: Array in FRONTS:
		for i: int in range(front[0], front[1]):
			_front(world, i, front[2], front[3])
	_shelter(world)
	_mirador(world)
	# 062, 068, 072, 104, 118, 120, 123, 124 and 126.
	for point: Array in [[1330,1], [1333,1], [1386,-1], [1389,-1], [1392,-1],
			[1473,-1], [2059,1], [2280,1], [2321,-1], [2377,-1], [2398,1], [2423,1]]:
		_palm(world, point[0], point[1])
	var count := 0
	for grove: Array in GROVES:
		count += _grove(world, grove[0], grove[1], grove[2], grove[3])
	world._add_mesh(world._prop_group, "FarmMasonry", _masonry.mesh(), WorldLayers.PROPS)
	world._add_mesh(world._prop_group, "FarmTrunks", _trunks.mesh(), WorldLayers.PROPS)
	world._add_mesh(world._prop_group, "FarmDetails", _details.mesh())
	world._add_mesh(world._prop_group, "Vegetation_Farms", _leaves.mesh())
	print("LP-1 farms: %d palms and %d bananas" % [_palms.size(), count])

func _clear(world, p: Vector3, radius: float) -> bool:
	if world._nearest(p.x, p.z).x <= LIMIT + radius:
		return false
	for x: int in range(floori((p.x-radius)/world.GRID_STEP), floori((p.x+radius)/world.GRID_STEP)+1):
		for z: int in range(floori((p.z-radius)/world.GRID_STEP), floori((p.z+radius)/world.GRID_STEP)+1):
			if world._yards.has(Vector2i(x, z)):
				return false
	return true

func _landmark_clear(world, p: Vector3, radius: float) -> bool:
	# The coarse 3 m yard cells overlap the stop near building 328.
	# Check the actual footprint and retain the same 0.9 m clearance.
	if _clear(world, p, radius):
		return true
	if world._nearest(p.x, p.z).x <= LIMIT + radius:
		return false
	var center := Vector2(p.x, p.z)
	for building: Dictionary in world._data["buildings"]:
		var polygon := PackedVector2Array()
		for row: Array in building["footprint_m"]:
			var v: Vector3 = world._scaled(row[0], row[1], 0)
			polygon.append(Vector2(v.x, v.z))
		if polygon.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(center, polygon):
			return false
		for i: int in range(polygon.size()):
			var closest := Geometry2D.get_closest_point_to_segment(center, polygon[i-1], polygon[i])
			if center.distance_to(closest) < radius+0.9:
				return false
	return true

func _front(world, i: int, side: int, kind: int) -> void:
	var a: Vector3 = world._edge(i, side * WALL_OFFSET)
	var b: Vector3 = world._edge(i+1, side * WALL_OFFSET)
	var facing: Vector3 = -world._rights[i] * side
	# Include the ends and interior of the span, also near other hairpins.
	var steps := ceili(a.distance_to(b) / 0.75)
	if steps == 0:
		return
	for j: int in range(steps+1):
		if not _clear(world, a.lerp(b, float(j)/steps), 0.64):
			return
	var base_a := Vector3(a.x, world._height(a.x, a.z)-0.25, a.z)
	var base_b := Vector3(b.x, world._height(b.x, b.z)-0.25, b.z)
	var sill := 0.85 if kind != Front.WHITE_NET and kind != Front.REEDS else 0.18
	a.y = maxf(a.y+sill, base_a.y+0.45)
	b.y = maxf(b.y+sill, base_b.y+0.45)
	var inset := -facing * 0.21
	var rock := Color("#58463d").lerp(Color("#89776a"), _rng.randf_range(0.1, 0.65))
	_masonry.quad(base_a, base_b, b, a, rock, facing)
	_masonry.quad(a, b, b+inset, a+inset, Color("#ac9380"), Vector3.UP)
	_masonry.quad(base_a+inset, base_b+inset, b+inset, a+inset, rock, -facing)
	# Faceted dry-stone courses avoid a single flat concrete face.
	for j: int in range(4):
		var start := (j + 0.04) / 4.0
		var end := (j + 0.97) / 4.0
		var p := a.lerp(b, start) + facing*0.015
		var q := a.lerp(b, end) + facing*0.015
		var foot := Vector3.DOWN * _rng.randf_range(0.19, 0.35)
		_details.quad(p, q, q+foot, p+foot*0.75, rock.lightened(0.12), facing)
	if kind == Front.STONE:
		return
	var h := Vector3.UP * 1.32
	if kind == Front.LATTICE or kind == Front.HIGH_NET:
		# Openings are actual gaps between the courses and staggered webs.
		var block := Color("#b8aa91")
		for row: int in range(5):
			var dh := h * (row / 4.0)
			_leaves.quad(a+dh, b+dh, b+dh+Vector3.UP*0.11, a+dh+Vector3.UP*0.11, block, facing)
			if row == 4:
				break
			for column: int in range(6):
				var s := (column+0.5*(row%2))/6.0
				var p := a.lerp(b, s) + dh + Vector3.UP*0.11
				var q := a.lerp(b, s+0.062) + dh + Vector3.UP*0.11
				_leaves.quad(p, q, q+Vector3.UP*0.22, p+Vector3.UP*0.22, block.darkened(0.08), facing)
		if kind == Front.LATTICE:
			return
		a += h
		b += h
	var shade := Color("#e0dbc7")
	if kind == Front.GREEN_NET:
		shade = Color("#508d6b")
	if kind == Front.REEDS:
		shade = Color("#91683e")
	var rise := 3.6 if kind == Front.WHITE_NET else 2.25
	var top_a := a + Vector3.UP*(rise+0.07*sin(i*1.73))
	var top_b := b + Vector3.UP*(rise+0.07*sin((i+1)*1.73))
	var peak := (top_a+top_b)*0.5 - Vector3.UP*0.09
	var middle := (a+b)*0.5 - facing*0.08
	_leaves.quad(a, middle, peak, top_a, shade, facing)
	_leaves.quad(middle, b, top_b, peak, shade.darkened(0.045), facing)
	_details.frustum(a, 0.048, 0.041, rise+0.16, 5, Color("#685d4b"))
	if kind == Front.REEDS:
		for j: int in range(1, 10):
			var pole := a.lerp(b, j/10.0) + facing*0.09
			_details.frustum(pole, 0.039, 0.03, rise+0.08*sin(j*1.4), 4, shade.lightened(0.1))

func _grove(world, start: int, end: int, side: int, rows: int) -> int:
	var count := 0
	for row: int in range(rows):
		for i: int in range(start, end, 2):
			var p: Vector3 = world._edge(i, side*(9.25+3.45*row))
			if not _clear(world, p, 2.25):
				continue
			p.y = world._height(p.x, p.z)
			var occupied := false
			for palm: Vector3 in _palms:
				if p.distance_to(palm) < 3.2:
					occupied = true
			if occupied:
				continue
			# Check the local slope before planting on a terrace.
			var along: Vector3 = world._rights[i]*side
			var a := p - along*1.5
			var b := p + along*1.5
			if absf(world._height(a.x, a.z)-world._height(b.x, b.z)) > 1.55:
				continue
			var size := _rng.randf_range(0.92, 1.17)
			world._banana(_leaves, p, size, _rng.randf_range(0, TAU))
			_trunks.frustum(p-Vector3.UP*0.14, 0.118*size, 0.065*size, 1.31*size+0.12, 6, Color("#8e8339"))
			count += 1
	return count

func _palm(world, i: int, side: int) -> void:
	var p: Vector3
	var found := false
	for offset: float in [9.6, 11.6, 13.6]:
		p = world._edge(i, offset*side)
		if _landmark_clear(world, p, 3.2):
			found = true
			break
	if not found:
		return
	p.y = world._height(p.x, p.z)
	_palms.append(p)
	var height := _rng.randf_range(5.1, 6.8) + (2.1 if i==1473 else 0.0)
	var bark := Color("#674934")
	_trunks.frustum(p-Vector3.UP*0.23, 0.35, 0.22, height+0.23, 8, bark)
	var crown := p + Vector3.UP*height
	_details.frustum(crown-Vector3.UP*0.78, 0.26, 0.51, 0.86, 8, Color("#896028"))
	# Three overlapping fans of mature, opening and upright fronds.
	for j: int in range(24):
		var angle := j*2.399963 + i
		var forward := Vector3(cos(angle), 0, sin(angle))
		var across := forward.cross(Vector3.UP)
		var age := j/23.0
		var color := Color("#9bbb3d").lerp(Color("#215b35"), age)
		var previous := crown
		var width := Vector3.ZERO
		for k: int in range(1, 6):
			var t := k/5.0
			var y := (2.35-4.1*age)*t + sin(PI*t)*(0.25+age)
			var tip := crown + forward*((0.72+3.1*age-1.6*age*age)*t) + Vector3.UP*y
			var fan := across*(sin(PI*t)*0.43)
			var fold := previous.lerp(tip, 0.5) + Vector3.UP*0.07
			_leaves.triangle(previous-width, previous+width, fold, color, Vector3.UP)
			_leaves.triangle(previous+width, tip+fan, fold, color.darkened(0.17), Vector3.UP)
			_leaves.triangle(tip+fan, tip-fan, fold, color, Vector3.UP)
			_leaves.triangle(tip-fan, previous-width, fold, color.lightened(0.06), Vector3.UP)
			previous = tip
			width = fan

func _shelter(world) -> void:
	# 060-062. The pale ochre shelter is on the left when facing downhill.
	var i := 1325
	var p: Vector3 = world._edge(i, 8.55)
	var outward: Vector3 = world._rights[i]
	var along := Vector3.UP.cross(outward)
	if not _landmark_clear(world, p, 2.35):
		push_warning("Bus shelter omitted: footprint conflict")
		return
	p.y = maxf(p.y - 0.08, world._height(p.x, p.z)+0.4)
	var up := Vector3.UP
	var plaster := Color("#deaa67")
	var wood := Color("#593623")
	var roof := Color("#cb5430")
	var a := p-along*1.65-outward*0.87
	var b := p+along*1.65-outward*0.87
	var c := p+along*1.65+outward*0.87
	var d := p-along*1.65+outward*0.87
	var corners := [a, b, c, d]
	_masonry.quad(a, b, c, d, Color("#c7b09c"), up)
	for j: int in range(4):
		var f: Vector3 = corners[j]
		var g: Vector3 = corners[(j+1)%4]
		var normal := ((f+g)*0.5-p).normalized()
		_masonry.quad(f, g, Vector3(g.x, world._height(g.x,g.z)-0.25, g.z),
			Vector3(f.x, world._height(f.x,f.z)-0.25, f.z), plaster.darkened(0.22), normal)
		_trunks.frustum(f, 0.065, 0.055, 2.34, 6, wood)
		var left := p + (f-p)*1.16 + up*2.32
		var right := p + (g-p)*1.16 + up*2.32
		var tip := p + up*3.06
		_details.triangle(left, right, tip, roof.lightened(0.03*(j%2)), up)
		_details.triangle(left, right, tip, wood, -up)
		_details.quad(left, right, right-up*0.11, left-up*0.11, roof.darkened(0.25), normal)
	_masonry.quad(c, d, d+up*2.32, c+up*2.32, plaster, outward)
	_masonry.quad(b, c, c+up*2.32, b+up*2.32, plaster, along)
	_details.quad(d, c, c+up*2.32, d+up*2.32, plaster.darkened(0.1), -outward)
	_details.quad(c, b, b+up*2.32, c+up*2.32, plaster.darkened(0.1), -along)
	var notice := (b+c)*0.5+along*0.035+up*1.51
	_details.quad(notice-outward*0.58, notice+outward*0.58,
		notice+outward*0.58+up*0.67, notice-outward*0.58+up*0.67, Color("#fff9dc"), along)
	var seat := p+up*0.48+outward*0.31
	_details.quad(seat-along*1.3, seat+along*1.3, seat+along*1.3+outward*0.52,
		seat-along*1.3+outward*0.52, wood, up)
	for s: float in [-1.0, 1.0]:
		_details.frustum(seat+along*s+outward*0.25-up*0.48, 0.07, 0.07, 0.48, 5, wood)

# Photo 100. Hand-drawn strokes on the canopy, in a 4 x 6 unit letter grid.
const LETTERS := {
	"M": [[0,0,0,6,2,3,4,6,4,0]],
	"I": [[2,0,2,6]],
	"R": [[0,0,0,6,3,6,4,5,4,4,3,3,0,3], [1,3,4,0]],
	"A": [[0,0,2,6,4,0], [0.7,2,3.3,2]],
	"D": [[0,0,0,6,2.7,6,4,4.7,4,1.3,2.7,0,0,0]],
	"O": [[0,1,0,5,1,6,3,6,4,5,4,1,3,0,1,0,0,1]],
}

func _mirador(world) -> void:
	# Original footprint 5. The long road-facing edge starts at vertex 4.
	var footprint: Array = world._data["buildings"][5]["footprint_m"]
	var points := PackedVector3Array()
	var grade := -INF
	for row: Array in footprint:
		var v: Vector3 = world._scaled(row[0], row[1], 0)
		grade = maxf(grade, world._height(v.x, v.z))
		points.append(v)
	if Vector2(points[0].x, points[0].z).distance_to(Vector2(-245.28,-50.115)) > 0.02:
		push_warning("Mirador footprint changed")
		return
	var right := (points[5]-points[4]).normalized()
	var up := Vector3.UP
	var normal := right.cross(up)
	var iron := Color("#403c38")
	var white := Color("#fff9e2")
	var corner := points[4]
	corner.y = grade + 3.2
	var a := corner - right*1.6
	var b := corner + right*4.85
	var c := b + normal*2.52
	var d := a + normal*2.52
	_details.quad(a, b, c, d, Color("#88816e"), up)
	_details.quad(a, b, c, d, iron, -up)
	_details.quad(c, d, d-up*0.15, c-up*0.15, iron, normal)
	for anchor: Vector3 in [c-right*0.4, d+right*0.4]:
		var y: float = world._height(anchor.x, anchor.z)
		_details.frustum(Vector3(anchor.x, y, anchor.z), 0.075, 0.07, anchor.y-y+0.28, 6, iron)
	var base := d + right*0.21 + up*0.24
	var finish := c - right*0.21 + up*0.24
	_details.quad(base, finish, finish+up*1.16, base+up*1.16, iron, normal)
	_details.quad(base, finish, finish+up*1.16, base+up*1.16, iron, -normal)
	for k: int in range(7):
		var origin := base+right*(0.32+k*0.81)+up*0.18+normal*0.023
		for stroke: Array in LETTERS["MIRADOR"[k]]:
			for j: int in range(2, stroke.size(), 2):
				var u: Vector3 = origin+right*(0.13*stroke[j-2])+up*(0.13*stroke[j-1])
				var tip: Vector3 = origin+right*(0.13*stroke[j])+up*(0.13*stroke[j+1])
				var tangent := (tip-u).normalized()
				var w := tangent.cross(normal)*0.064
				u -= tangent*0.036
				tip += tangent*0.036
				_details.quad(u-w, u+w, tip+w, tip-w, white, normal)
	# Forecourt on the valley side. The four poles have no flags in photo 100.
	var front: Vector3 = world._edge(2041, -6.0, -0.18)
	var back: Vector3 = world._edge(2046, -6.0, -0.18)
	var outer_a := Vector3(front.x, front.y, corner.z+0.45)
	var outer_b := Vector3(corner.x, back.y, corner.z+0.45)
	var paving := Color("#a99b88")
	for i: int in range(2041, 2046):
		var f: Vector3 = world._edge(i, -6.0, -0.18)
		var g: Vector3 = world._edge(i+1, -6.0, -0.18)
		_masonry.quad(f, g, outer_a.lerp(outer_b, (i-2040)/5.0), outer_a.lerp(outer_b, (i-2041)/5.0), paving, up)
		_masonry.quad(f, g, g-up*1.25, f-up*1.25, paving.darkened(0.13), world._rights[i])
	for pair: Array in [[front, outer_a], [outer_a, outer_b], [outer_b, back]]:
		var f: Vector3 = pair[0]
		var g: Vector3 = pair[1]
		var bottom_f := Vector3(f.x, world._height(f.x, f.z)-0.25, f.z)
		var bottom_g := Vector3(g.x, world._height(g.x, g.z)-0.25, g.z)
		_masonry.quad(f, g, bottom_g, bottom_f, iron, up.cross(g-f))
	for j: int in range(4):
		var p := outer_a.lerp(outer_b, j*0.14)
		_details.frustum(p, 0.065, 0.045, 5.1, 6, white)
	# Paved walk and timber rails above the road barrier in photo 104.
	for i: int in range(2051, 2064):
		var f: Vector3 = world._edge(i, -6.0, -0.16)
		var g: Vector3 = world._edge(i+1, -6.0, -0.16)
		var h: Vector3 = world._edge(i+1, -7.35, -0.16)
		var p: Vector3 = world._edge(i, -7.35, -0.16)
		_masonry.quad(f, g, h, p, paving, up)
		_masonry.quad(f, g, g-up*1.2, f-up*1.2, paving.darkened(0.13), world._rights[i])
		_details.frustum(p, 0.065, 0.065, 1.03, 5, iron)
		for y: float in [0.44, 0.94]:
			_leaves.quad(p+up*y, h+up*y, h+up*(y+0.08), p+up*(y+0.08), iron, world._rights[i])
