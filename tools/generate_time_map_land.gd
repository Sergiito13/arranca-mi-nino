extends RefCounted
## Footprints, agricultural parcels and reservoirs. Work in projected XZ.
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Route = preload("res://tools/generate_time_map_route.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const U := Vector3.UP
const MIRADOR := 131386204
const CHALK := Color("fbf6e8")
const WOOD := Color("89583f")
const GLASS := Color("29525e")
const TILE := Color("b95937")
const NET := Color("ebe9dc")
const STEEL := Color("8c9894")
const ORCHARD := Color("639043")
const BANANA := Color("549147")
const DRY := Color("b59a58")
const FRAME := Color("397970")
const POOL := Color("387d86")
const CELL := 420.0
var custom_mirador := false
var custom_angustias:=false
var dem: Ground
var route: Route
var emit: Callable
var groups := {}
var blocked := {}
var plots: Array[Dictionary] = []
var count := {"buildings":0,"cisterns":0,"greenhouses":0,"osm_additional":0,"parcels":0}
var greenhouse_bounds: Array[Rect2] = []
var greenhouse_polygons: Array[PackedVector2Array] = []

class Block:
	var walls := Meshes.new()
	var extras := Meshes.new()
	var bodies := Meshes.new()
	var agricultural := Meshes.new()
	var agri_hits := Meshes.new()
	var water := Meshes.new()
	var pond_hits := Meshes.new()

func bake(terrain: Ground, houses: Array, features: Array, parcels: Array, output: Callable) -> void:
	dem = terrain
	route = dem.route
	emit = output
	for feature: Dictionary in features:
		if not feature.get("is_closed",false):
			continue
		var tags: Dictionary = feature.tags
		var poly := Meshes.polygon(feature.points_m)
		if poly.size() < 3:
			continue
		match str(tags.get("natural","")):
			"water": pond(poly)
			"wood": dem.paint([poly], Color("3c6b3f"))
			"scrub": dem.paint([poly], Color("998e50"))
		if tags.get("landuse") == "orchard":
			dem.paint([poly],ORCHARD)
	for parcel: Dictionary in parcels:
		field(parcel)
	# Official 2022 polygons take priority. Add OSM-only greenhouse areas
	# only for complete polygons without overlap with an accepted roof.
	for feature: Dictionary in features:
		if feature.tags.get("landuse") != "greenhouse_horticulture" or not feature.get("is_closed",false):
			continue
		var poly := Meshes.polygon(feature.points_m)
		if poly.size() < 3 or overlaps_greenhouse(poly):
			continue
		greenhouse(poly)
		count.osm_additional += 1
	for item: Dictionary in houses:
		if custom_mirador and int(item.osm_id)==MIRADOR: continue
		if custom_angustias and int(item.osm_id)==149165308: continue
		house(item)
	for key: Vector2i in groups:
		var block: Block = groups[key]
		var suffix := "_%d_%d" % [key.x+30,key.y+30]
		emit.call("Houses"+suffix,block.walls.mesh(),block.bodies.vertices,"Buildings","flat",0.0)
		emit.call("Facades"+suffix,block.extras.mesh(),PackedVector3Array(),"Buildings","flat",540.0)
		emit.call("Greenhouses"+suffix,block.agricultural.mesh(),block.agri_hits.vertices,"Buildings","flat",0.0)
		emit.call("Ponds"+suffix,block.water.mesh(),block.pond_hits.vertices,"Props","flat",0.0)
	groups.clear()
	print("Land use: ", count)

func group(p: Vector2) -> Block:
	var cell := Vector2i((p/CELL).floor())
	if not groups.has(cell):
		groups[cell] = Block.new()
	return groups[cell]

static func bounds(poly: PackedVector2Array) -> Rect2:
	var bb := Rect2(poly[0],Vector2.ZERO)
	for v: Vector2 in poly:
		bb = bb.expand(v)
	return bb

func exclude(poly: PackedVector2Array) -> void:
	var box := bounds(poly).grow(0.5)
	var lo := Vector2i((box.position/24).floor())
	var hi := Vector2i((box.end/24).floor())
	for x: int in range(lo.x,hi.x+1):
		for z: int in range(lo.y,hi.y+1):
			var key := Vector2i(x,z)
			if not blocked.has(key):
				blocked[key] = []
			blocked[key].append(poly)

func occupied(q: Vector2) -> bool:
	for poly: PackedVector2Array in blocked.get(Vector2i((q/24).floor()),[]):
		if Geometry2D.is_point_in_polygon(q,poly):
			return true
	return false

func house(item: Dictionary) -> void:
	var poly := Meshes.polygon(item.footprint_m)
	if poly.size() < 3:
		return
	var id := int(item.osm_id)
	var lookout := id == MIRADOR
	var bb := bounds(poly)
	var centre := bb.get_center()
	var block := group(centre)
	var high := -INF
	var low := INF
	var near := dem.has_physics(centre)
	for q: Vector2 in poly:
		var y := dem.height(q)
		high = maxf(high,y)
		low = minf(low,y)
	var floors := clampi(int(item.tags.get("building:levels",1 if id%5 != 0 else 2)),1,4)
	if lookout:
		floors = 1
	var y0 := high-0.18
	var y1 := y0+3.1*floors
	var roof := Color("463f40") if lookout else TILE if id%3 == 0 or id == 680790204 else Color("d7c6a9")
	var plaster := CHALK if near or id%4 else Color("ebc99a")
	if not block.walls.cap(poly,y1,roof):
		push_warning("Degenerate OSM footprint %d" % id)
		return
	count.buildings += 1
	exclude(poly)
	if near:
		block.bodies.cap(poly,y1,roof)
	for j: int in range(poly.size()):
		var v := poly[j]
		var w := poly[(j+1)%poly.size()]
		var a := Vector3(v.x,y0,v.y)
		var b := Vector3(w.x,y0,w.y)
		var length := a.distance_to(b)
		var axis := (b-a).normalized()
		var outward := axis.cross(U)
		if Geometry2D.is_point_in_polygon((v+w)*0.5+Route.plan(outward)*0.03,poly):
			outward = -outward
		var down := U*(y0-low+0.63)
		var up := U*(y1-y0)
		block.walls.quad(a-down,b-down,b+up,a+up,plaster,outward)
		if near:
			block.bodies.quad(a-down,b-down,b+up,a+up,plaster,outward)
		if not near or length < 1.5:
			continue
		block.extras.beam(a+up,b+up,0.44,0.21,roof.darkened(0.09))
		block.extras.beam(a+U*0.22,b+U*0.22,0.13,0.47,Color("897965"))
		var bays := maxi(1,floori(length/3.25))
		var trim := FRAME if id%2 else WOOD
		for k: int in range(bays):
			for level: int in range(floors):
				var mid := a.lerp(b,(k+0.5)/bays)+U*(level*3.1)+outward*0.05
				var door := k == 0 and level == 0 and length > 4
				if door:
					block.extras.box(mid+U*1.14,axis*0.62,U*1.14,outward*0.09,trim)
					block.extras.box(mid+U*1.64,axis*0.45,U*0.42,outward*0.10,GLASS)
				else:
					var window := mid+U*1.68
					block.extras.box(window,axis*0.63,U*0.68,outward*0.056,trim)
					block.extras.box(window,axis*0.545,U*0.595,outward*0.069,GLASS)
					block.extras.box(window,axis*0.039,U*0.65,outward*0.079,CHALK)
					block.extras.box(window-U*0.68,axis*0.71,U*0.084,outward*0.19,CHALK)
		if lookout and j == 5:
			var fascia := a.lerp(b,0.72)+U*3.79+outward*0.16
			signboard(block.extras,fascia,axis,outward)
			block.extras.box((a+b)*0.5+outward*1.43+U*2.85,axis*length*0.5,U*0.13,outward*1.6,roof)
			for k: int in range(7):
				var post := a.lerp(b,k/6.0)+outward*2.84
				block.extras.beam(post-U*1.2,post+U*2.78,0.13,0.13,WOOD)
	if near and poly.size() == 4 and roof == TILE:
		var m := 0 if poly[0].distance_to(poly[1]) < poly[1].distance_to(poly[2]) else 1
		var p := PackedVector3Array()
		for j: int in range(4):
			var q := poly[(m+j)%4]
			p.append(Vector3(q.x,y1+0.05,q.y))
		var ridge_a := (p[0]+p[1])*0.5+U*1.35
		var ridge_b := (p[2]+p[3])*0.5+U*1.35
		block.walls.quad(p[0],ridge_a,ridge_b,p[3],TILE,U)
		block.walls.quad(p[1],ridge_a,ridge_b,p[2],TILE.lightened(0.12),U)
		block.walls.triangle(p[0],p[1],ridge_a,plaster,ridge_a-ridge_b)
		block.walls.triangle(p[2],p[3],ridge_b,plaster,ridge_b-ridge_a)
		block.extras.beam(ridge_a,ridge_b,0.22,0.22,TILE)

func signboard(mesh: Meshes, center: Vector3, along: Vector3, front: Vector3) -> void:
	# Hand-built monoline lettering. No imported fonts, textures or logos.
	var x := U.cross(front).normalized()
	mesh.box(center,along*4.68,U*0.79,front*0.11,Color("302f30"))
	# Coordinates from a 3 x 4 grid (digits 0..9 plus a and b).
	var strokes := ["094b2","1a 02 9b","09b53 42","0a2 35","09a8510","09b20","09b53 42"]
	for i: int in range(strokes.size()):
		var origin := center+x*((i-3)*1.14-0.41)-U*0.54+front*0.14
		for stroke: String in strokes[i].split(" "):
			var prior := Vector3.ZERO
			for c: String in stroke:
				var k := "0123456789ab".find(c)
				var point := origin+x*(k%3)*0.41+U*floorf(k/3.0)*0.36
				if prior != Vector3.ZERO:
					mesh.beam(prior,point,0.105,0.105,CHALK)
				prior = point

func field(item: Dictionary) -> void:
	var rings := []
	for rows: Array in item.rings_m:
		var ring := Meshes.polygon(rows)
		if ring.size() > 2:
			rings.append(ring)
	if rings.is_empty():
		return
	count.parcels += 1
	var crop: String = item.attributes.CULTIVO_NA
	if item.attributes.TECNICA_NA == "Invernadero":
		for poly: PackedVector2Array in rings:
			greenhouse(poly)
		return
	var fruit := crop in ["Aguacate","Mango","Cítricos","Papaya","Almendro","Subtropicales Otras Mezclas","Higuera","Olivo"]
	var banana := crop == "Platanera"
	var color := BANANA if banana else ORCHARD if fruit else DRY
	if crop.begins_with("Superficie") or crop == "Barbecho":
		color = Color("ac8a5e")
	dem.paint(rings,color.lightened((int(item.source_record)%7)*0.014))
	if banana or fruit or crop == "Strelitzias":
		plots.append({"rings":rings,"type":"Bananas" if banana else "Orchards" if fruit else "Strelitzia"})

func overlaps_greenhouse(poly: PackedVector2Array) -> bool:
	var bb := bounds(poly)
	for i: int in range(greenhouse_bounds.size()):
		if not greenhouse_bounds[i].intersects(bb):
			continue
		if not Geometry2D.intersect_polygons(poly,greenhouse_polygons[i]).is_empty():
			return true
	return false

func greenhouse(poly: PackedVector2Array) -> void:
	var bb := bounds(poly)
	greenhouse_bounds.append(bb)
	greenhouse_polygons.append(poly)
	dem.paint([poly],Color("74905f"))
	exclude(poly)
	var block := group(bb.get_center())
	var net := block.agricultural
	count.greenhouses += 1
	# Clip the roof to the actual polygon in 12 m cells. Local elevations
	# avoid a single flat lid floating high over a terraced enclosure.
	for x: int in range(floori(bb.position.x),ceili(bb.end.x),12):
		for z: int in range(floori(bb.position.y),ceili(bb.end.y),12):
			var cell := PackedVector2Array([Vector2(x,z),Vector2(x+12,z),Vector2(x+12,z+12),Vector2(x,z+12)])
			for part: PackedVector2Array in Geometry2D.intersect_polygons(poly,cell):
				var ids := Geometry2D.triangulate_polygon(part)
				for k: int in range(0,ids.size(),3):
					var a := part[ids[k]]
					var b := part[ids[k+1]]
					var c := part[ids[k+2]]
					if not clear_of_road(a,b,c):
						continue
					net.triangle(dem.ground(a,4.1),dem.ground(b,4.1),dem.ground(c,4.1),NET,U)
	var a := poly[-1]
	for b: Vector2 in poly:
		var steps := ceili(a.distance_to(b)/5.0)
		for j: int in range(steps):
			var p := a.lerp(b,float(j)/steps)
			var q := a.lerp(b,float(j+1)/steps)
			if not clear_of_road(p,q,(p+q)*0.5):
				continue
			var start := dem.ground(p,-0.36)
			var end := dem.ground(q,-0.36)
			net.fence(start,end,4.46,NET.darkened(0.045))
			if dem.has_physics(p):
				net.beam(start,start+U*4.56,0.09,0.09,STEEL)
				net.beam(start+U*4.46,end+U*4.46,0.08,0.09,STEEL)
				block.agri_hits.fence(start,end,4.46,NET)
		a = b

func clear_of_road(a: Vector2, b: Vector2, c: Vector2) -> bool:
	for q: Vector2 in [a,b,c]:
		if route.margin(route.nearest(q)) < 0.8:
			return false
	return true

func pond(poly: PackedVector2Array) -> void:
	var block := group(bounds(poly).get_center())
	var levels := PackedFloat32Array()
	for q: Vector2 in poly:
		levels.append(dem.height(q))
	levels.sort()
	var top := levels[floori((levels.size()-1)*0.75)]+0.62
	if not block.water.cap(poly,top,POOL):
		return
	exclude(poly)
	count.cisterns += 1
	var p := poly[-1]
	for q: Vector2 in poly:
		var a := Vector3(p.x,top,p.y)
		var b := Vector3(q.x,top,q.y)
		block.water.fence(a,b,levels[0]-top-0.8,Color("736e62"))
		block.water.beam(a,b,0.31,0.32,Color("b1aa91"))
		if dem.has_physics(p) and clear_of_road(p,q,(p+q)*0.5):
			block.pond_hits.fence(a+U*0.12,b+U*0.12,levels[0]-top-0.9,Color.WHITE)
		p = q
