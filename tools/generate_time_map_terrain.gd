extends RefCounted
## Indexed DEM tiles. Grid indices run west to east and south to north.
const Route = preload("res://tools/generate_time_map_route.gd")
const Builder = preload("res://tools/diorama_mesh_builder.gd")
const SUB := 4
const TILE := 84
const EAST := Vector2i.RIGHT
const NORTH := Vector2i.DOWN
const DIAG := Vector2i.ONE
var route: Route
var local_surface := Callable()
var local_access := Callable()
var close: Grid
var far_grid: Grid
var fine := {}
var physics := {}
var refined := {}
var tinted := {}
var noise := FastNoiseLite.new()
var tile_count := 0
var triangles := 0
var collidable := 0

class Grid:
	var size: Vector2i
	var start: Vector2
	var step: Vector2
	var data: PackedFloat32Array
	var datum: float

	func _init(source: Dictionary, elevation: float) -> void:
		size = Vector2i(source.cols, source.rows)
		start = Vector2(source.east_min_center_m, -float(source.north_min_center_m))
		step = Vector2(source.step_east_m, -float(source.step_north_m))
		data = PackedFloat32Array(source.elevations_m)
		datum = elevation

	func point(k: Vector2i) -> Vector2:
		return start + Vector2(k)*step

	func grid(p: Vector2) -> Vector2:
		return (p-start)/step

	func at(k: Vector2i) -> float:
		var j := k.clamp(Vector2i.ZERO, size-Vector2i.ONE)
		return data[j.x+j.y*size.x] - datum

	func physical(k: Vector2i) -> Vector3:
		var p := point(k)
		return Vector3(p.x, at(k), p.y)

	func normal(k: Vector2i) -> Vector3:
		return Vector3((at(k-EAST)-at(k+EAST))/(2.0*step.x), 1.0,
			(at(k-NORTH)-at(k+NORTH))/(2.0*step.y)).normalized()

class Tile:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var hits := PackedVector3Array()
	var ids := {}
	var collide := false

	func triangle(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)
		if collide:
			hits.append(positions[a])
			hits.append(positions[b])
			hits.append(positions[c])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

func prepare(r: Route, terrain: Dictionary, horizon: Dictionary) -> void:
	route = r
	noise.seed = 42027
	noise.frequency = 0.008
	close = Grid.new(terrain, r.origin)
	far_grid = Grid.new(horizon, r.origin)
	for centre: Vector3 in r.centres:
		var k := Vector2i(close.grid(Route.plan(centre)).floor())
		for x: int in range(k.x-4, k.x+5):
			for y: int in range(k.y-4, k.y+5):
				refined[Vector2i(x,y)] = true
		var cell := Vector2i(Vector2(k).floor() / 8.0)
		for x: int in range(cell.x-2,cell.x+3):
			for y: int in range(cell.y-2,cell.y+3):
				physics[Vector2i(x,y)] = true
	print("DEM: ", close.size, " / ", far_grid.size, " refined cells: ", refined.size())

func configure_local_surface(region: Rect2, surface: Callable, access: Callable) -> void:
	local_surface=surface
	local_access=access
	fine.clear()
	var a:=close.grid(region.position)
	var b:=close.grid(region.end)
	for x:int in range(floori(minf(a.x,b.x))-1,ceili(maxf(a.x,b.x))+2):
		for y:int in range(floori(minf(a.y,b.y))-1,ceili(maxf(a.y,b.y))+2):
			refined[Vector2i(x,y)]=true
			physics[Vector2i((Vector2(x,y)/8.0).floor())]=true

func has_physics(p: Vector2) -> bool:
	return physics.has(Vector2i((close.grid(p)/8.0).floor()))

## One height per fine vertex, shared across tile boundaries. Subdivision
## samples the original grid bilinearly and adds no source resolution.
func fine_height(k: Vector2i) -> float:
	if fine.has(k):
		return fine[k]
	var grid := Vector2(k)/SUB
	var cell := Vector2i(grid.floor())
	var f := grid - Vector2(cell)
	var h := lerpf(lerpf(close.at(cell),close.at(cell+EAST),f.x),
		lerpf(close.at(cell+NORTH),close.at(cell+DIAG),f.x),f.y)
	var q := close.start + grid * close.step
	var hit := route.nearest(q)
	var gap := route.margin(hit)
	if gap < 5.2:
		var i := int(hit.y)
		var deck := lerpf(route.centres[i].y, route.centres[i+1].y, hit.z)
		var s := lerpf(route.stations[i], route.stations[i+1], hit.z)
		var target := deck - 0.15
		# Never fill the ravine with the deck. Carry the abutment under
		# the access for two metres, also trimming the approach-side bank.
		for br: Dictionary in route.spans:
			var into := minf(s-br.start_m, br.end_m-s)
			if into > -2.0:
				target = lerpf(target, minf(h, deck-1.05), smoothstep(-2.0,0.0,into))
				break
		h = lerpf(target, h, smoothstep(1.95, 5.2, gap))
	if local_surface.is_valid(): h=local_surface.call(q,h)
	fine[k] = h
	return h

## Match the exact diagonal and barycentric heights of the baked triangles.
func height(p: Vector2) -> float:
	var g := close.grid(p)
	var use_fine := refined.has(Vector2i(g.floor()))
	if use_fine:
		g *= SUB
	var k := Vector2i(g.floor())
	var f := g - Vector2(k)
	var m := k + (EAST if f.x >= f.y else NORTH)
	var a := fine_height(k) if use_fine else close.at(k)
	var b := fine_height(m) if use_fine else close.at(m)
	var c := fine_height(k+DIAG) if use_fine else close.at(k+DIAG)
	return a*(1.0-maxf(f.x,f.y)) + b*absf(f.x-f.y) + c*minf(f.x,f.y)

func ground(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, height(p)+up, p.y)

## Scan-convert all rings in one even/odd pass so holes remain visible.
func paint(rings: Array, tint: Color) -> void:
	var spans := {}
	for poly: PackedVector2Array in rings:
		var a := close.grid(poly[-1])
		for p: Vector2 in poly:
			var b := close.grid(p)
			for y: int in range(maxi(0,ceili(minf(a.y,b.y))), mini(close.size.y,ceili(maxf(a.y,b.y)))):
				if not spans.has(y):
					spans[y] = []
				spans[y].append(lerpf(a.x,b.x,inverse_lerp(a.y,b.y,y)))
			a = b
	for y: int in spans:
		var row: Array = spans[y]
		row.sort()
		for j: int in range(1,row.size(),2):
			for x: int in range(maxi(0,ceili(row[j-1])),mini(close.size.x,ceili(row[j]))):
				tinted[Vector2i(x,y)] = tint

func color_at(p: Vector3, n: Vector3, tint: Color) -> Color:
	var amount := clampf(0.52 + noise.get_noise_2d(p.x,p.z)*0.82, 0.0, 1.0)
	var base := Color("a9936a").lerp(Color("79854f"), amount)
	base = base.lerp(Color("426348"), smoothstep(290,660,p.y)*0.85)
	base = base.lerp(Color("73574b"), smoothstep(1200,1550,p.y))
	if tint.a > 0.0:
		base = tint.lightened(0.06*amount)
	return base.lerp(Color("4f4e47"), smoothstep(0.10,0.54,1.0-n.y)*0.91)

func vertex(tile: Tile, grid: Grid, k: Vector2i, detailed: bool) -> int:
	if tile.ids.has(k):
		return tile.ids[k]
	var id := tile.positions.size()
	tile.ids[k] = id
	var p: Vector3
	var n: Vector3
	var tint := Color.TRANSPARENT
	if detailed:
		var q := close.start + Vector2(k)*close.step/SUB
		p = Vector3(q.x, fine_height(k), q.y)
		n = Vector3((fine_height(k-EAST)-fine_height(k+EAST))*SUB/(2*close.step.x),1,
			(fine_height(k-NORTH)-fine_height(k+NORTH))*SUB/(2*close.step.y)).normalized()
		tint = tinted.get(Vector2i((Vector2(k)/SUB).round()), tint)
	else:
		var base := k if grid == far_grid else Vector2i(Vector2(k)/SUB)
		p = grid.physical(base)
		n = grid.normal(base)
		if grid == close:
			tint = tinted.get(base, tint)
	tile.positions.append(p)
	tile.normals.append(n)
	tile.colors.append(color_at(p,n,tint))
	return id

func quad(tile: Tile, grid: Grid, k: Vector2i, stride: int, detail: bool) -> void:
	var a := vertex(tile, grid, k, detail)
	var b := vertex(tile, grid, k+NORTH*stride, detail)
	var c := vertex(tile, grid, k+DIAG*stride, detail)
	var d := vertex(tile, grid, k+EAST*stride, detail)
	tile.triangle(a,b,c)
	tile.triangle(a,c,d)

func transition(tile: Tile, cell: Vector2i) -> void:
	# A fan with the centre on the original SW–NE diagonal keeps both
	# coarse planes while inserting every shared fine-edge vertex.
	var k := cell*SUB
	var centre := tile.positions.size()
	var a := close.physical(cell)
	var b := close.physical(cell+DIAG)
	tile.positions.append((a+b)*0.5)
	tile.normals.append(close.normal(cell))
	tile.colors.append(color_at((a+b)*0.5,close.normal(cell),tinted.get(cell,Color.TRANSPARENT)))
	var corners := [k,k+NORTH*SUB,k+DIAG*SUB,k+EAST*SUB,k]
	var around := [-EAST,NORTH,EAST,-NORTH]
	for j: int in range(4):
		var start: Vector2i = corners[j]
		var finish: Vector2i = corners[j+1]
		var detail := refined.has(cell+around[j])
		var steps := SUB if detail else 1
		var prior := vertex(tile,close,start,detail)
		for i: int in range(1,steps+1):
			var key := start + Vector2i(Vector2(finish-start)*i/steps)
			var next := vertex(tile,close,key,detail)
			tile.triangle(centre,prior,next)
			prior = next

func bake(output: Callable) -> void:
	var lo := Vector2i(far_grid.grid(close.start).floor()) - DIAG
	var hi := Vector2i(far_grid.grid(close.point(close.size-DIAG)).ceil()) + DIAG
	var cut := Rect2i(lo,hi-lo)
	for grid: Grid in [close,far_grid]:
		for y: int in range(0, grid.size.y-1, TILE):
			for x: int in range(0, grid.size.x-1, TILE):
				var tile := Tile.new()
				for row: int in range(y,mini(y+TILE,grid.size.y-1)):
					for col: int in range(x,mini(x+TILE,grid.size.x-1)):
						var k := Vector2i(col,row)
						if grid == far_grid:
							if not cut.has_point(k):
								quad(tile,grid,k,1,false)
							continue
						tile.collide = physics.has(Vector2i(Vector2(k)/8.0))
						if refined.has(k):
							for j: int in range(SUB):
								for i: int in range(SUB):
									quad(tile,grid,k*SUB+Vector2i(i,j),1,true)
						elif refined.has(k+EAST) or refined.has(k-EAST) or refined.has(k+NORTH) or refined.has(k-NORTH):
							transition(tile,k)
						else:
							quad(tile,grid,k*SUB,SUB,false)
				if tile.indices.is_empty():
					continue
				var name := ("Dem" if grid == close else "Horizon") + "_%d_%d" % [x,y]
				output.call(name, tile.mesh(), tile.hits)
				tile_count += 1
				triangles += tile.indices.size()/3
				collidable += tile.hits.size()/3
	var seam := Builder.new()
	for side: int in [0,1]:
		stitch(seam, EAST, NORTH*(close.size.y-1)*side, lo+NORTH*cut.size.y*side,close.size.x-1,cut.size.x)
		stitch(seam, NORTH, EAST*(close.size.x-1)*side,lo+EAST*cut.size.x*side,close.size.y-1,cut.size.y)
	output.call("DemSeam", seam.mesh(), PackedVector3Array())
	print("DEM tiles=",tile_count," triangles=",triangles," seam=",seam.vertices.size()/3," collision=",collidable)

func stitch(mesh: Builder, direction: Vector2i, a: Vector2i, b: Vector2i, count: int, outer: int) -> void:
	var i := 0
	var j := 0
	while i < count or j < outer:
		var p := close.physical(a+i*direction)
		var q := far_grid.physical(b+j*direction)
		var next: Vector3
		if j == outer or (i < count and (i+1)*outer <= (j+1)*count):
			i += 1
			next = close.physical(a+i*direction)
		else:
			j += 1
			next = far_grid.physical(b+j*direction)
		mesh.triangle(p, q, next, color_at(q,Vector3.UP,Color.TRANSPARENT), Vector3.UP)
