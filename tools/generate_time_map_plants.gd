extends RefCounted
## Deterministic cell batches. Precise crop boundaries, illustrative planting.
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Route = preload("res://tools/generate_time_map_route.gd")
const Land = preload("res://tools/generate_time_map_land.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const U := Vector3.UP
const CELL := 120.0
const LEAF := Color("71b83b")
const FROND := Color("3c8738")
const BARK := Color("83603e")
var rng := RandomNumberGenerator.new()
var route: Route
var dem: Ground
var land: Land
var emit: Callable
var patches := {}
var broad := {}
var counts := {}
var stems := Meshes.new()
var range_m := {"Bananas":355.0,"Orchards":420.0,"Palms":750.0,"Trees":590.0,
	"Shrubs":185.0,"Strelitzia":850.0,"Bougainvillea":270.0,"DryGrass":125.0}

func bake(plots: Land, output: Callable) -> void:
	land = plots
	dem = plots.dem
	route = dem.route
	emit = output
	rng.seed = 42027
	for p: Vector3 in route.centres:
		var cell := Vector2i((Route.plan(p)/CELL).floor())
		for x: int in range(cell.x-2,cell.x+3):
			for y: int in range(cell.y-2,cell.y+3):
				broad[Vector2i(x,y)] = true
	for plot: Dictionary in land.plots:
		plant_rows(plot)
	for i: int in range(0,route.stations.size(),2):
		var s := route.stations[i]
		var note := route.observation(s)
		if note.is_empty() or route.bridge_indices[i] >= 0:
			continue
		for side: int in [-1,1]:
			var tags: Array = note.left if side < 0 else note.right
			if route.entries.has(Vector2i(i,side)):
				continue
			if "woody_vegetation" in tags and rng.randf() < 0.62:
				place("Trees",Route.plan(route.edge(i,side,rng.randf_range(3.0,10.0))),rng.randf_range(0.7,1.28))
			if "dry_grass" in tags or "rock_cut" in tags:
				for n: int in range(4):
					var pos := route.edge(i,side,rng.randf_range(1.05,9.0))
					pos += U.cross(route.rights[i])*rng.randf_range(-2.0,2.0)
					place("DryGrass",Route.plan(pos),rng.randf_range(0.7,1.75))
			if ("woody_vegetation" in tags or "dry_grass" in tags or "banana_crop" in tags) and rng.randf() < 0.72:
				place("Shrubs",Route.plan(route.edge(i,side,rng.randf_range(1.4,6.6))),rng.randf_range(0.6,1.4))
	for ref: int in [54,62,63,68,69,70,72,74,79,82]:
		var station: float = route.photos[ref].chainage_m
		var side := -1 if ref in [68,72,74,79] else 1
		var species := "Trees" if ref in [74,79] else "Bougainvillea" if ref == 82 else "Palms"
		var count := 7 if ref == 68 else 2 if ref in [62,69] else 5 if ref == 82 else 1
		for k: int in range(count):
			var s := station + (k-(count-1)*0.5)*(1.55 if ref == 82 else 5.2)
			var i := route.index(s)
			var gap := 3.2 if ref in [74,79] else 1.65 if ref == 82 else 2.75
			place(species,Route.plan(route.edge(i,side,gap)),1.57 if ref == 74 else rng.randf_range(0.88,1.17))
	for kind: String in patches:
		emit.call(kind,prototype(kind),patches[kind],range_m[kind])
	print("MultiMesh placements: ", counts)

func plant_rows(plot: Dictionary) -> void:
	var kind: String = plot.type
	var spacing := 3.85 if kind == "Bananas" else 6.7 if kind == "Orchards" else 2.4
	var boxes: Array[Rect2] = []
	for ring: PackedVector2Array in plot.rings:
		boxes.append(Land.bounds(ring))
	for region: Rect2 in boxes:
		var x := region.position.x+spacing*0.43
		while x < region.end.x:
			var z := region.position.y+spacing*0.47
			while z < region.end.y:
				var p := Vector2(x,z)+Vector2(rng.randf_range(-0.45,0.45),rng.randf_range(-0.45,0.45))
				z += spacing
				if kind == "Strelitzia":
					# Keep a collider under these two small mapped parcels.
					dem.physics[Vector2i((dem.close.grid(p)/8.0).floor())] = true
				elif not broad.has(Vector2i((p/CELL).floor())):
					continue
				elif not dem.has_physics(p) and rng.randf() > 0.17:
					continue
				var inside := false
				for ring: PackedVector2Array in plot.rings:
					if Geometry2D.is_point_in_polygon(p,ring):
						inside = not inside
				if inside:
					place(kind,p,rng.randf_range(0.80,1.17))
			x += spacing

func place(kind: String, p: Vector2, scale: float) -> void:
	var clearance := 1.85 if kind in ["Trees","Bananas","Orchards"] else 0.85
	var hit := route.nearest(p)
	if route.margin(hit) < clearance or land.occupied(p):
		return
	if hit.y >= 0 and hit.x < 9 and route.entries.has(Vector2i(roundi(hit.y+hit.z),int(hit.w))):
		if kind not in ["Palms","Bougainvillea"]:
			return
	var position := dem.ground(p)
	if position.y + route.origin < 0.1:
		return
	var cell := Vector2i((p/CELL).floor())
	if not patches.has(kind):
		patches[kind] = {}
		counts[kind] = 0
	if not patches[kind].has(cell):
		var batch: Array[Transform3D] = []
		patches[kind][cell] = batch
	var basis := Basis(U,rng.randf()*TAU).scaled(Vector3(scale,scale*rng.randf_range(0.9,1.1),scale))
	patches[kind][cell].append(Transform3D(basis,position))
	counts[kind] += 1
	if kind in ["Trees","Palms","Orchards"] and hit.x < 27.0:
		stems.frustum(position-U*0.4,0.28*scale,0.19*scale,3.8*scale,6,BARK)

func prototype(kind: String) -> ArrayMesh:
	var mesh := Meshes.new()
	match kind:
		"Bananas":
			mesh.frustum(-U*0.28,0.24,0.13,2.58,6,Color("9fa945"))
			for j: int in range(9):
				var angle := TAU*j/9.0
				var d := Vector3(cos(angle),0,sin(angle))
				var start := U*(1.85+j%3*0.25)
				var elbow := start+d*0.78+U*(0.78+0.12*(j%3))
				var tip := elbow+d*(0.92+0.2*(j%2))-U*(0.48-0.21*(j%4))
				blade(mesh,start,elbow,tip,0.39,FROND.lerp(LEAF,(j%4)/3.0))
			blade(mesh,U*2.15,U*3.18+Vector3.RIGHT*0.29,U*3.94+Vector3.RIGHT*0.42,0.245,LEAF)
		"Palms":
			mesh.frustum(-U*0.42,0.47,0.32,7.5,9,BARK)
			for j: int in range(11):
				mesh.frustum(U*(0.34+j*0.61),0.47-j*0.012,0.49-j*0.012,0.125,8,BARK.darkened(0.24))
			mesh.frustum(U*6.45,0.53,0.79,1.0,8,Color("776031"))
			for j: int in range(23):
				var angle := 2.4*j
				var d := Vector3(cos(angle),0,sin(angle))
				var start := U*(7.16+0.03*j)
				var elbow := start+d*1.53+U*(0.065*j+0.16)
				var tip := elbow+d*1.72-U*(2.5-j*0.09)
				var tone := Color("667234").lerp(Color("40893b"),j/22.0)
				blade(mesh,start,elbow,tip,0.32,tone)
				for k: int in range(7):
					var a := elbow.lerp(tip,k/7.0)
					var b := elbow.lerp(tip,(k+1)/7.0)
					for side: int in [-1,1]:
						mesh.triangle(a,b,b+d.cross(U)*side*(0.45-k*0.038)-U*0.24,tone,U)
		"Orchards","Trees":
			var big := kind == "Trees"
			var h := 3.8 if big else 2.37
			mesh.frustum(-U*0.42,0.36 if big else 0.22,0.16,h+0.5,7,BARK)
			for n: int in range(5):
				var d := Vector3(cos(n*2.4),0,sin(n*2.4))
				var top := U*(h+0.44*n)+d*(1.32 if big else 0.84)
				mesh.beam(U*h*0.54,top,0.15,0.15,BARK)
				crown(mesh,top,2.27 if big else 1.40,Color("367041").lightened(n*0.046))
		"Shrubs","Bougainvillea":
			for j: int in range(5):
				var p := Vector3(cos(j*2.4)*0.42,0.28+j*0.088,sin(j*2.4)*0.42)
				if kind == "Bougainvillea":
					p.y *= 2.4
				crown(mesh,p,0.59,Color("647e35"))
				if kind == "Bougainvillea":
					crown(mesh,p*1.18+U*0.21,0.48,Color("d82c43").lightened(j*0.038))
		"DryGrass","Strelitzia":
			var flower := kind == "Strelitzia"
			for j: int in range(8):
				var d := Vector3(cos(j*2.4),0,sin(j*2.4))
				var tip := d*0.23+U*(0.22+0.09*(j%3))
				if flower:
					blade(mesh,Vector3.ZERO,tip,tip*2.42,0.13,FROND)
				else:
					mesh.triangle(d.cross(U)*0.075-U*0.1,-d.cross(U)*0.075-U*0.1,tip,
						Color("bc9847").lightened(0.07*(j%4)),d)
			if flower:
				mesh.beam(Vector3.ZERO,U*1.23,0.035,0.035,FROND)
				mesh.triangle(U*1.2,U*1.68-Vector3.RIGHT*0.13,U*1.35+Vector3.RIGHT*0.3,Color("ff761b"),Vector3.BACK)
	if kind in ["Bananas","Trees","Orchards","Palms"]:
		return tree_lod(mesh,kind)
	return mesh.mesh()

func tree_lod(mesh: Meshes, kind: String) -> ArrayMesh:
	# Two indexed detail levels embedded in the same prototype. Godot
	# selects indices by projected error for a whole MultiMesh cell.
	var far := Meshes.new()
	var h := 2.45
	var r := 1.65
	var tint := FROND
	match kind:
		"Trees":
			h = 4.65
			r = 3.2
			tint = Color("377046")
		"Orchards":
			h = 3.1
			r = 2.0
		"Palms":
			h = 7.7
			r = 3.0
		"Bananas":
			tint = Color("69a93b")
	far.frustum(-U*0.28,0.22,0.15,h+0.3,4,BARK)
	var ring := far.ring(U*h,r,7)
	for i: int in range(ring.size()):
		var j := (i+1)%ring.size()
		far.triangle(ring[i],ring[j],U*(h+r*0.71),tint.lightened(0.06*(i%3)),U)
		far.triangle(ring[i],ring[j],U*(h-r*0.52),tint.darkened(0.19),-U)
	var count := mesh.vertices.size()
	mesh.vertices.append_array(far.vertices)
	mesh.normals.append_array(far.normals)
	mesh.colors.append_array(far.colors)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = mesh.vertices
	arrays[Mesh.ARRAY_NORMAL] = mesh.normals
	arrays[Mesh.ARRAY_COLOR] = mesh.colors
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(range(count))
	var lods := {0.24: PackedInt32Array(range(count,mesh.vertices.size()))}
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return result

func blade(mesh: Meshes, a: Vector3, b: Vector3, c: Vector3, width: float, color: Color) -> void:
	var along := (c-a).cross(U).normalized()
	for side: int in [-1,1]:
		var edge := b+along*width*side-U*0.12
		var tip := b.lerp(c,0.68)+along*width*side*0.68-U*0.085
		var tint := color if side == 1 else color.lightened(0.065)
		mesh.triangle(a,b,edge,tint,U)
		mesh.quad(b,c,tip,edge,tint.darkened(0.075),U)

func crown(mesh: Meshes, center: Vector3, radius: float, tone: Color) -> void:
	var ring := mesh.ring(center,radius,6,0.28)
	var upper := mesh.ring(center+U*radius*0.5,radius*0.71,6,0.64)
	for j: int in range(6):
		var k := (j+1)%6
		mesh.triangle(center-U*radius*0.77,ring[j],ring[k],tone.darkened(0.13),-U)
		mesh.quad(ring[j],ring[k],upper[k],upper[j],tone.lightened(j%3*0.035),ring[j]-center)
		mesh.triangle(upper[j],upper[k],center+U*radius*0.75,tone.lightened(0.14),U)
