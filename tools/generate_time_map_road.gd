extends RefCounted
const Route = preload("res://tools/generate_time_map_route.gd")
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const Cut = preload("res://tools/generate_time_map_cut.gd")
const U := Vector3.UP
const STEEL := Color("a6b0b1")
const ZINC := Color("798992")
const WHITE := Color("f6f3e7")
const BLUE := Color("1d73b6")
const BASALT := Color("4a4945")
const CONCRETE := Color("c7b9a2")
var route: Route
var dem: Ground
var emit: Callable
var fixtures := Meshes.new()
var solids := Meshes.new()
var stone := Meshes.new()
var cliffs := Meshes.new()
var bridges := Meshes.new()
var bridge_hits := Meshes.new()
var verges := Meshes.new()
var cliff_hits := Meshes.new()
var rails_m := 0.0
var walls_m := 0.0
var cut_plan := Cut.new()

var custom_cut:=Vector2i(-1,-1)
func bake(r: Route, terrain: Ground, output: Callable, replaced:=Vector2i(-1,-1)) -> void:
	custom_cut=replaced
	route = r
	dem = terrain
	emit = output
	cut_plan.prepare(route,dem)
	pavement()
	approaches()
	for i: int in range(r.centres.size()-1):
		var s := (r.stations[i]+r.stations[i+1])*0.5
		if i>=custom_cut.x and i<custom_cut.y: continue
		var span := r.bridge_at(s)
		if span >= 0:
			deck(i, span)
		else:
			var note := r.observation(s)
			for side: int in [-1,1]:
				roadside(i, side, s, note)
		if (i+1)%120 == 0 or i == r.centres.size()-2:
			flush(i)
	for br: Dictionary in r.spans:
		supports(br)
	emit.call("Decks", bridges.mesh(), bridge_hits.vertices, "Props", "flat", 0.0)
	emit.call("Verges", verges.mesh(), verges.vertices, "Roads", "flat", 0.0)
	landmarks()
	emit.call("StreetFurniture", fixtures.mesh(), solids.vertices, "Props", "flat", 0.0)
	print("Approach branches=", r.connections.size(), " rail m=",rails_m," masonry m=",walls_m)

# Reuse the same profiles as the complete bake; no other mesh is touched.
func bake_cliffs(r: Route, terrain: Ground, output: Callable, replaced:=Vector2i(-1,-1)) -> void:
	cut_plan.prepare(r,terrain)
	for i: int in range(r.centres.size()-1):
		if i>=replaced.x and i<replaced.y:continue
		for side: int in [-1,1]:
			cut_plan.append_segment(i,side,cliffs,cliff_hits)
		if (i+1)%120 == 0 or i == r.centres.size()-2:
			if not cliffs.vertices.is_empty():
				output.call("Cut_%d" % i,cliffs.mesh(),cliff_hits.vertices)
			cliffs = Meshes.new()
			cliff_hits = Meshes.new()

func flush(i: int) -> void:
	emit.call("Barriers_%d" % i, fixtures.mesh(), solids.vertices, "Props", "flat", 560.0)
	emit.call("Walls_%d" % i, stone.mesh(), stone.vertices, "Props", "masonry", 700.0)
	emit.call("Cut_%d" % i, cliffs.mesh(), cliff_hits.vertices, "Props", "terrain", 830.0)
	fixtures = Meshes.new()
	solids = Meshes.new()
	cliffs = Meshes.new()
	cliff_hits = Meshes.new()
	stone = Meshes.new()

func pavement() -> void:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var section := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in range(route.stations.size()):
		var h := route.widths[i]*0.5
		var s := route.stations[i]
		var along := route.centres[mini(i+1,route.centres.size()-1)] - route.centres[maxi(i-1,0)]
		var normal := route.rights[i].cross(along).normalized()
		# A 20 cm apron at each boundary supports wheel/ray contact at the exact
		# terminal station without extending the geographic Path3D itself.
		var apron := Vector3.ZERO
		if i == 0: apron = -along.normalized()*0.20
		elif i == route.stations.size()-1: apron = along.normalized()*0.20
		for offset: float in [-route.extent(i,-1),-h,0.0,h,route.extent(i,1)]:
			positions.append(route.centres[i]+route.rights[i]*offset+apron)
			normals.append(normal)
			uv.append(Vector2(s,offset))
			# Extended white stroke at the exit (#102–103). Limits estimated.
			section.append(Vector2(h, maxf(smoothstep(6097.0,6098.0,s),1.0-smoothstep(23.0,25.0,s))))
		if i == 0 or (i-1>=custom_cut.x and i-1<custom_cut.y):
			continue
		for k: int in range(4):
			var a := 5*(i-1)+k
			if positions[a] != positions[a+1]:
				indices.append_array([a,a+6,a+1])
			if positions[a+5] != positions[a+6]:
				indices.append_array([a,a+5,a+6])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = section
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The collision strip has no artificial centre-line seam. Its outer edges
	# and surface heights exactly match the tessellated rendered pavement.
	var faces := PackedVector3Array()
	for i: int in range(route.stations.size()-1):
		if i>=custom_cut.x and i<custom_cut.y:continue
		var a := positions[5*i]
		var b := positions[5*i+4]
		var c := positions[5*(i+1)]
		var d := positions[5*(i+1)+4]
		faces.append_array([a,d,b,a,c,d])
	emit.call("LP1", surface, faces, "Roads", "asphalt", 0.0)

func approaches() -> void:
	# Follow each arm of the source way from its shared OSM node. Trim the
	# ribbon to the shoulder and drape only the first 24 metres of each path.
	var accesses := Meshes.new()
	for link: Dictionary in route.connections:
		var tags: Dictionary = link.tags
		if custom_cut.x>=0 and tags.get("ref","")=="LP-120":continue
		var unpaved: bool = tags.highway in ["path","track","footway"] and tags.get("surface") != "asphalt"
		var tint := Color("ae9369") if unpaved else Color("575961")
		var half := 1.65
		match tags.highway:
			"secondary": half = 2.8
			"residential", "unclassified": half = 2.1
			"path", "footway": half = 0.85
		if str(tags.get("width","")).is_valid_float():
			half = float(tags.width)*0.5
		var path: PackedVector2Array = link.path
		var prev := PackedVector3Array()
		var travel := 0.0
		for j: int in range(1,path.size()):
			var a := path[j-1]
			var b := path[j]
			var steps := ceili(a.distance_to(b))
			var right := (b-a).normalized().orthogonal()
			for k: int in range(steps):
				if travel > 24.0:
					break
				var p := a.lerp(b,float(k)/steps)
				travel += a.distance_to(b)/steps
				var pair := PackedVector3Array()
				for sign_dir: int in [-1,1]:
					var q := p + right*half*sign_dir
					var hit := route.nearest(q)
					var gap := route.margin(hit)
					var ground := dem.ground(q,0.09)
					if gap < 2.5:
						var i := int(hit.y)
						var shoulder := route.edge(i,link.side).lerp(route.edge(i+1,link.side),hit.z)
						ground = shoulder.lerp(ground,clampf(gap/2.5,0,1))
					pair.append(ground)
				if not prev.is_empty():
					accesses.quad(prev[0],prev[1],pair[1],pair[0],tint,U)
				prev = pair
	emit.call("Junctions", accesses.mesh(), accesses.vertices, "Roads", "flat", 0.0)

func deck(i: int, span: int) -> void:
	var a := route.edge(i,-1,0.49,-0.05)
	var b := route.edge(i,1,0.49,-0.05)
	var c := route.edge(i+1,1,0.49,-0.05)
	var d := route.edge(i+1,-1,0.49,-0.05)
	bridges.quad(a-U*0.86,b-U*0.86,c-U*0.86,d-U*0.86,CONCRETE,-U)
	for side: int in [-1,1]:
		var start := route.edge(i,side,0.49)
		var end := route.edge(i+1,side,0.49)
		bridges.quad(route.edge(i,side),start,end,route.edge(i+1,side),CONCRETE,U)
		bridges.fence(start,end,-0.91,CONCRETE)
		var p := route.edge(i,side,0.30)
		var q := route.edge(i+1,side,0.30)
		var dist: float = route.stations[i]-route.spans[span].start_m
		var border := WHITE if int(dist/3.3)%2 == 0 else BLUE
		if span==0:
			_start_bridge_rail(i,side,p,q,border)
		else:
			bridges.beam(p+U*0.17,q+U*0.17,0.38,0.34,border)
			bridges.beam(p+U*0.68,q+U*0.68,0.10,0.075,border)
			bridges.beam(p+U*1.03,q+U*1.03,0.105,0.095,border)
			bridges.beam(p+U*0.33,p+U*1.05,0.10,0.10,border)
		bridge_hits.beam(p+U*0.53,q+U*0.53,0.34,1.08,WHITE)
		var remain: float = route.spans[span].end_m-route.stations[i+1]
		if dist < 0.1 or remain < 0.1:
			var base := p if dist < 0.1 else q
			if span==0:
				bridges.beam(base,base+U*0.72,0.31,0.31,Color("8b8b85"))
				bridges.frustum(base+U*0.72,0.22,0.03,0.18,4,Color("a4a39c"),PI/4)
			else:
				bridges.beam(base,base+U*1.11,0.35,0.35,WHITE)
			if span != 0:
				for n: int in range(4):
					bridges.beam(base+U*(0.12+0.26*n),base+U*(0.23+0.26*n),0.36,0.36,BLUE)

# Panoramax A302-A308: double tube, corrugated blue/white rail, angled posts.
func _start_bridge_rail(i:int,side:int,p:Vector3,q:Vector3,border:Color)->void:
	var out:=route.rights[i]*side
	var out_q:=route.rights[i+1]*side
	var shape:=[Vector2(0,0.11),Vector2(-0.08,0.20),Vector2(0,0.28),Vector2(-0.08,0.36),Vector2(0,0.43)]
	for k:int in range(shape.size()-1):
		var a:Vector2=shape[k];var b:Vector2=shape[k+1]
		bridges.quad(p+out*a.x+U*a.y,q+out_q*a.x+U*a.y,q+out_q*b.x+U*b.y,p+out*b.x+U*b.y,border,-out)
	for y:float in [0.68,1.03]:
		bridges.beam(p+out*0.04+U*y,q+out_q*0.04+U*y,0.075,0.075,border)
	# Blue knee posts, amber road-facing reflector; positions approximate.
	bridges.beam(p+U*0.10,p+out*0.09+U*0.75,0.075,0.075,BLUE)
	bridges.beam(p+out*0.09+U*0.75,p+out*0.04+U*1.03,0.075,0.075,BLUE)
	bridges.box(p-out*0.09+U*0.28,route.rights[i]*0.021,U*0.035,U.cross(route.rights[i])*0.095,Color("e1a739"))
func supports(br: Dictionary) -> void:
	# Structural dimensions and pier placement are estimates, unlike the spans.
	for f: float in [0.0,0.50,1.0]:
		var i := route.index(lerpf(br.start_m,br.end_m,f))
		var p := route.centres[i]
		var foot := dem.ground(Route.plan(p),-0.8)
		if f == 0.50:
			if p.y-foot.y < 3.0:
				continue
			for side: int in [-1,1]:
				var top := p+route.rights[i]*side*1.85-U*0.75
				var bottom := dem.ground(Route.plan(top),-1.6)
				bridges.beam(bottom,top,1.15,1.15,CONCRETE)
				bridge_hits.beam(bottom,top,1.15,1.15,CONCRETE)
		else:
			var across := route.rights[i]*(route.widths[i]*0.5+0.45)
			var forward := U.cross(route.rights[i])
			# Abutments end beneath the deck slab, not 10 cm below the driving line.
			var top := p-U*0.75
			var bottom := Vector3(p.x,minf(foot.y,top.y-0.25),p.z)
			var up := (top-bottom)*0.5
			for builder: Meshes in [bridges,bridge_hits]:
				builder.box((top+bottom)*0.5,across,up,forward*0.53,CONCRETE)

func roadside(i: int, side: int, s: float, note: Dictionary) -> void:
	var key := Vector2i(i, side)
	var tags: Array = note.get("left" if side < 0 else "right", [])
	var entrance := route.entries.has(key)
	var rail := route.rails.has(key) or "metal_guardrail" in tags
	var p := route.edge(i,side)
	var q := route.edge(i+1,side)
	var outside := route.rights[i]*side
	var outside_next := route.rights[i+1]*side
	var v := p + outside*0.48 - U*0.055
	var w := q + outside_next*0.48 - U*0.055
	if entrance or (dem.local_access.is_valid() and dem.local_access.call(Route.plan((v+w)*0.5))):
		return
	verges.quad(p,q,w,v,Color("8c806a"),U)
	verges.fence(v,w,-0.25,Color("786955"))
	if rail and not (s > 5596 and s < 5612) and not (s > 6049 and s < 6085):
		guard(i,side)
	if ("stone_masonry" in tags and not "rock_cut" in tags) or "perforated_wall" in tags or route.walls.has(key):
		wall(i,side,tags)
	if "greenhouse_screen" in tags or "green_crop_screen" in tags:
		screen(i,side,"green_crop_screen" in tags)
	cut_plan.append_segment(i,side,cliffs,cliff_hits)
	if "concrete_parapet" in tags and not rail:
		fixtures.beam(v+U*0.32,w+U*0.32,0.34,0.73,CONCRETE)
		solids.beam(v+U*0.32,w+U*0.32,0.34,0.73,CONCRETE)

func guard(i: int, side: int) -> void:
	var a := route.edge(i,side,0.42)
	var b := route.edge(i+1,side,0.42)
	var out_a := route.rights[i]*side
	var out_b := route.rights[i+1]*side
	rails_m += a.distance_to(b)
	var shape := [Vector2(0,0.45),Vector2(-0.085,0.53),Vector2(0,0.62),Vector2(-0.085,0.71),Vector2(0,0.79)]
	for n: int in range(4):
		var l: Vector2 = shape[n]
		var h: Vector2 = shape[n+1]
		fixtures.quad(a+out_a*l.x+U*l.y,b+out_b*l.x+U*l.y,b+out_b*h.x+U*h.y,
			a+out_a*h.x+U*h.y,STEEL if n%2 else ZINC,-out_a)
	fixtures.beam(a-U*0.045,b-U*0.045,0.32,0.20,CONCRETE)
	if i%2 == 0:
		fixtures.beam(a-U*0.17,a+U*0.75,0.11,0.13,ZINC)
	if i%6 == 0:
		var p := a-out_a*0.098
		fixtures.beam(p+U*0.53,p+U*0.69,0.069,0.12,Color("ff7c2d") if side>0 else WHITE)
	solids.beam(a+U*0.36,b+U*0.36,0.18,0.88,STEEL)

func wall(i: int, side: int, tags: Array) -> void:
	var d: float = route.walls.get(Vector2i(i,side),0.87)
	var e: float = route.walls.get(Vector2i(i+1,side),d)
	var p := route.edge(i,side,d)
	var q := route.edge(i+1,side,e)
	var rise := dem.height(Route.plan(route.edge(i,side,5.2)))-p.y
	var h := clampf(0.85+rise*0.57,0.78,4.35)
	var perforated: bool = "perforated_wall" in tags
	if perforated:
		h = clampf(h,0.84,1.85)
	var base := U*((h-0.4)*0.5)
	stone.beam(p+base,q+base,0.48,h+0.4,WHITE)
	walls_m += p.distance_to(q)
	fixtures.beam(p+U*h,q+U*h,0.5,0.10,CONCRETE)
	if perforated:
		for n: int in range(1,6):
			fixtures.beam(p+U*(h+n*0.23),q+U*(h+n*0.23),0.17,0.115,Color("baae93"))
		for j: int in range(5):
			var post := p.lerp(q,j/5.0)+U*h
			fixtures.beam(post,post+U*1.15,0.14,0.105,Color("b1a58f"))
		solids.fence(p+U*h,q+U*h,1.15,WHITE)

func screen(i: int, side: int, green: bool) -> void:
	var p := route.edge(i,side,1.47,-0.18)
	var q := route.edge(i+1,side,1.47,-0.18)
	var h := 3.25 if green else 4.65
	var cloth := Color("245f50") if green else Color("dedbd0")
	fixtures.fence(p,q,h,cloth)
	# The shade cloth has a restrained frame rather than a blank bright slab.
	for fraction: float in [0.26,0.52,0.78]:
		fixtures.beam(p+U*h*fraction,q+U*h*fraction,0.025,0.025,cloth.darkened(0.13))
	fixtures.beam(p+U*h,q+U*h,0.055,0.075,ZINC)
	if i%2 == 0:
		fixtures.beam(p,p+U*h,0.075,0.075,ZINC)
	solids.fence(p,q,h,WHITE)

func landmarks() -> void:
	# Observations indexed in survey.json, in ascending left/right order.
	for ref: int in [45,52,53,54,55,60,63,83,94,103]:
		var i := route.index(route.photos[ref].chainage_m)
		var side := -1 if ref in [45,53,55,94,103] else 1
		var point := route.edge(i,side,0.65,-0.16)
		var across := route.rights[i]
		var along := U.cross(across)
		var center := point + U*2.08
		fixtures.beam(point, center,0.075,0.075,ZINC)
		solids.beam(point,center,0.10,0.10,ZINC)
		if ref in [53,54,55]:
			fixtures.box(center,across*0.71,U*0.31,along*0.035,BLUE)
			var direction := 1 if ref == 53 else -1
			for dx: float in [-0.31,0.31]:
				var middle := center+across*dx-along*0.054
				for dy: int in [-1,1]:
					var tip := middle+across*0.14*direction
					var tail := middle-across*0.10*direction+U*0.255*dy
					fixtures.quad(tip,tip-across*0.145*direction,tail-across*0.145*direction,tail,WHITE,-along)
		elif ref == 52:
			for n: int in range(12):
				var a := across*cos(n*TAU/12)+U*sin(n*TAU/12)
				var b := across*cos((n+1)*TAU/12)+U*sin((n+1)*TAU/12)
				fixtures.triangle(center,center+a*0.35,center+b*0.35,Color("d03c32"),along)
				fixtures.triangle(center+along*0.01,center+a*0.27+along*0.01,center+b*0.27+along*0.01,WHITE,along)
		elif ref == 94:
			fixtures.triangle(center+U*0.52,center+across*0.47-U*0.26,center-across*0.47-U*0.26,Color("ef7221"),along)
		else:
			fixtures.box(center,across*0.34,U*0.38,along*0.032,Color("efb92f") if ref == 63 else BLUE)
			fixtures.box(center+U*0.07,across*0.27,U*0.23,along*0.04,WHITE)
	# S500 nodes on the OSM centreline, placed at the verge for clearance.
	for sign_item: Dictionary in route.signs:
		var i := int(sign_item.index)
		if sign_item.type == "ES:R2":
			if i>=custom_cut.x and i<=custom_cut.y:continue
			var loc := dem.ground(sign_item.point,-0.19)
			var face := (route.centres[i]-loc).normalized()
			var axis := face.cross(U).normalized()
			fixtures.beam(loc,loc+U*2.15,0.075,0.075,ZINC)
			var centre := loc+U*2.15
			for n: int in range(8):
				var t := TAU*(n+0.5)/8.0
				var a := axis*cos(t)+U*sin(t)
				var b := axis*cos(t+PI/4)+U*sin(t+PI/4)
				fixtures.triangle(centre,centre+a*0.41,centre+b*0.41,Color("c03126"),face)
				fixtures.quad(centre+a*0.41,centre+b*0.41,centre+b*0.45,centre+a*0.45,WHITE,face)
			continue
		var p := route.edge(i,1,0.64,-0.18)
		var across := route.rights[i]
		fixtures.beam(p,p+U*2.0,0.08,0.08,ZINC)
		fixtures.box(p+U*2,across*0.82,U*0.32,U.cross(across)*0.042,WHITE)
		fixtures.box(p+U*2.26,across*0.81,U*0.025,U.cross(across)*0.045,Color("d7533f"))
	# One elevated pipe seen looking in opposite directions, #017 and #018.
	var start := route.index(1008)
	var end := route.index(1021)
	var a := route.edge(start,-1,1.35,5.75)
	var b := route.edge(end,1,2.4,8.35)
	fixtures.beam(a,b,0.205,0.205,Color("843e2b"))
	fixtures.beam(a,route.edge(start,-1,1.35,-0.32),0.12,0.12,BASALT)
	fixtures.beam(a,route.edge(start-6,-1,0.9,0.20),0.20,0.20,Color("843e2b"))
	for i: int in range(route.index(5760),route.index(5816)):
		fixtures.beam(route.edge(i,1,0.62,1.72),route.edge(i+1,1,0.62,1.72),0.19,0.19,BASALT)
	var prev := Vector3.ZERO
	for ref: int in [57,61,72,78,80,93,95,98,103]:
		var i := route.index(route.photos[ref].chainage_m)
		var side := 1 if ref < 90 else -1
		var p := route.edge(i, side,0.74,-0.24)
		var top := p+U*(5.2 if ref in [57,61,72] else 7.3)
		fixtures.beam(p,top,0.15,0.15,Color("886241"))
		solids.beam(p,top,0.15,0.15,WHITE)
		if ref in [57,61,72]:
			var x := route.rights[i]*0.79
			var z := U.cross(x)*0.64 + U*0.17
			fixtures.box(top,x,U*0.049,z,Color("263944"))
			for dx: float in [-1.0,0.0,1.0]:
				fixtures.beam(top+x*dx-z+U*0.06,top+x*dx+z+U*0.06,0.05,0.02,STEEL)
		if ref in [80,95,98]:
			var middle := (top+prev)*0.5-U*0.86
			fixtures.beam(prev,middle,0.036,0.036,BASALT)
			fixtures.beam(middle,top,0.036,0.036,BASALT)
		prev = top
	shelter()
	utility_tower()

func shelter() -> void:
	# The westbound photo #061 shows the shelter ahead, on uphill right.
	# Estimate its chainage from the sightline, not the camera GPS itself.
	var i := route.index(route.photos[61].chainage_m-13.0)
	var z := route.rights[i]
	var x := U.cross(z)
	var p := route.edge(i,1,1.3,-0.05)
	var wood := Color("a96d37")
	var tile := Color("ad4c2b")
	for dx: int in [-1,1]:
		for dz: int in [-1,1]:
			var leg := p+x*dx*1.78+z*dz*0.96
			fixtures.beam(leg-U*0.16,leg+U*2.48,0.14,0.14,wood)
	fixtures.box(p+U*1.16+z*0.96,x*1.8,U*1.23,z*0.08,wood)
	fixtures.box(p+U*1.16-x*1.78,x*0.075,U*1.23,z*0.96,wood)
	fixtures.box(p+U*1.6-x*1.86,x*0.015,U*0.42,z*0.64,WHITE)
	fixtures.box(p+U*0.51+z*0.58,x*1.57,U*0.085,z*0.31,Color("663c25"))
	solids.box(p+U*1.25,x*1.8,U*1.29,z*1.0,wood)
	for side: int in [-1,1]:
		var mid := p+U*2.45
		fixtures.quad(mid-x*2.15+z*side*1.28,mid+x*2.15+z*side*1.28,
			mid+x*1.15+U*0.78,mid-x*1.15+U*0.78,tile,U)
		fixtures.triangle(mid+x*side*2.15-z*1.28,mid+x*side*2.15+z*1.28,
			mid+x*side*1.15+U*0.78,tile.lightened(0.13),U)

func utility_tower() -> void:
	# Photo #002 shows a galvanized lattice pylon ahead on uphill left.
	# Its estimated position/height are illustrative; no surveying claim.
	var i := route.index(route.photos[2].chainage_m+30.0)
	var edge := route.edge(i,-1,3.8)
	var p := dem.ground(Route.plan(edge),-0.12)
	var right := route.rights[i]
	var forward := U.cross(right)
	var levels: Array[PackedVector3Array] = []
	for n: int in range(7):
		var radius: float = lerpf(1.05,0.29,n/6.0)
		var ring := PackedVector3Array()
		for dir: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			ring.append(p+U*n*2.35+right*dir.x*radius+forward*dir.y*radius)
		levels.append(ring)
	for n: int in range(levels.size()-1):
		for k: int in range(4):
			var next := (k+1)%4
			fixtures.beam(levels[n][k],levels[n+1][k],0.07,0.07,ZINC)
			fixtures.beam(levels[n][k],levels[n][next],0.055,0.055,STEEL)
			fixtures.beam(levels[n][k],levels[n+1][next],0.045,0.045,ZINC)
			fixtures.beam(levels[n][next],levels[n+1][k],0.045,0.045,ZINC)
	for h: float in [10.8,13.2]:
		fixtures.beam(p+U*h-right*1.65,p+U*h+right*1.65,0.10,0.10,STEEL)
		for side: int in [-1,1]:
			fixtures.beam(p+U*(h-0.36)+right*side*1.56,p+U*h+right*side*1.56,0.07,0.07,WHITE)
	# The tower base is outside the mapped driving envelope.
	solids.box(p+U*0.55,right*1.05,U*0.55,forward*1.05,STEEL)
