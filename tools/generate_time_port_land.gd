extends RefCounted
## Port buildings, plaza and agricultural infill in projected XZ metres.
## All model details and heights without tags are artistic estimates.
const Network=preload("res://tools/generate_time_port_network.gd")
const Grading=preload("res://tools/generate_time_port_terrain.gd")
const Builder=preload("res://tools/generate_time_map_mesh.gd")
const U:=Vector3.UP
const CHALK:=Color("fffaf0")
const INK:=Color("284653")
const WOOD:=Color("906541")
const STONE:=Color("b5a48b")
const EAVES:=Color("f5ebd6")
const BASALT:=Color("60564e")
const TINTS:=["f3ecd7","efcc86","eceddf","c0dac9","e7b395","e1eff2","f5f2e7"]
const TOWER_ID:=183191626
const RANGES:={"Palms":680.0,"Orchards":330.0,"Bananas":285.0,"Shrubs":175.0,"Trees":420.0,"DryGrass":125.0}
var net:Network
var soil:Grading
var emit:Callable
var rng:=RandomNumberGenerator.new()
var blocks:={}
var patches:={}
var shapes:={}
var count:=0
var plant_count:=0
var dock_count:=0
var bounds:=Rect2(-920,100,1120,1780)

class Cell:
	var buildings:=Builder.new()
	var walls:=Builder.new()
	var detail:=Builder.new()
	var solid:=Builder.new()
	var port:=Builder.new()
	var collisions:=Builder.new()
	var rocks:=Builder.new()

func cell(q:Vector2)->Cell:
	var key:=Vector2i((q/135).floor())
	if not blocks.has(key):
		blocks[key]=Cell.new()
	return blocks[key]

func bake(network:Network,grade:Grading,crops:Array,houses:Array,features:Array,output:Callable,plant:Callable)->void:
	net=network
	soil=grade
	emit=output
	rng.seed=1204083
	# Previously baked houses remain in place. Keep new planting outside.
	for feat:Dictionary in features:
		if int(feat.osm_id)==int(net.data.channel.id):
			continue
		if feat.tags.get("natural")=="water" or feat.tags.get("landuse")=="greenhouse_horticulture":
			var ring:=Builder.polygon(feat.points_m)
			if ring.size()>2:
				index_shape(ring)
	for h:Dictionary in houses:
		var p:=Builder.polygon(h.footprint_m)
		if p.size()>=3 and bounds.has_point(p[0]):
			index_shape(p)
	# Keep the existing greenhouse shells. Also protect official enclosures
	# not represented in OSM when adding ground cover to the port.
	for item:Dictionary in crops:
		if item.attributes.TECNICA_NA=="Invernadero":
			for ring:Array in item.rings_m:
				var poly:=Builder.polygon(ring)
				if poly.size()>2 and bounds.intersects(box_of(poly)):
					index_shape(poly)
	for h:Dictionary in net.data.buildings:
		house(h)
	for footprint:Array in net.data.industrial_roofs:
		utility_building(polyline(footprint))
	plaza()
	entrance()
	# Crown checks in pn05-08. Avoid duplicate plants and put mandatory
	# exclusions in place before the random scatter.
	for row:Array in net.data.palms:
		place("Palms",Network.row_plan(row),1.0)
	for row:Array in net.data.trees:
		place("Trees",Network.row_plan(row),1.0)
	ravine()
	harbour()
	for item:Dictionary in crops:
		field(item)
	# A170, A220 and pn05: straw-coloured tufts on the agricultural margin
	# and the open slope. Existing cell and pavement exclusions still apply.
	for i:int in range(0,net.main.points.size(),2):
		var s:=net.main.station[i]
		if s<430 or s>902 or net.main.is_access(i,1):
			continue
		var point:=Network.plan(net.main.edge(i,1,rng.randf_range(3.0,7.0) if s<843 else rng.randf_range(4.0,18.0)))
		place("DryGrass",point,rng.randf_range(0.7,1.08))
	for kind:String in patches:
		plant.call(kind,patches[kind],RANGES[kind])
	for key:Vector2i in blocks:
		var b:Cell=blocks[key]
		var suffix:="_%d_%d"%[key.x+100,key.y+100]
		emit.call("PortTown"+suffix,b.buildings.mesh(),b.walls.vertices,"Buildings","flat",0.0)
		emit.call("PortDetail"+suffix,b.detail.mesh(),b.solid.vertices,"Props","flat",340.0)
		emit.call("PortPiers"+suffix,b.port.mesh(),b.collisions.vertices,"Props","flat",0.0)
		emit.call("PortRocks"+suffix,b.rocks.mesh(),PackedVector3Array(),"Props","flat",215.0)
	print("Puerto landscape: ",count," buildings, ",plant_count," plants, ",dock_count," marine features")

func polyline(points:Array)->PackedVector2Array:
	var p:=PackedVector2Array()
	for row:Array in points:
		var pos:=Network.row_plan(row)
		if p.is_empty() or p[-1].distance_to(pos)>0.01:
			p.append(pos)
	return p

func box_of(poly:PackedVector2Array)->Rect2:
	var bb:=Rect2(poly[0],Vector2.ZERO)
	for p:Vector2 in poly:
		bb=bb.expand(p)
	return bb

func index_shape(poly:PackedVector2Array)->void:
	var bb:=box_of(poly)
	for x:int in range(floori(bb.position.x/30),floori(bb.end.x/30)+1):
		for z:int in range(floori(bb.position.y/30),floori(bb.end.y/30)+1):
			var key:=Vector2i(x,z)
			if not shapes.has(key):
				shapes[key]=[]
			shapes[key].append(poly)

# Four separate light-coloured roof outlines, pn05 / A225–236. No
# residential window pattern, imaginary company name or invented OSM IDs.
func utility_building(poly:PackedVector2Array)->void:
	index_shape(poly)
	var q:=box_of(poly).get_center()
	var b:=cell(q)
	var base:=soil.surface(q)
	for p:Vector2 in poly:
		base=maxf(base,soil.surface(p))
	var roof:=base+4.1
	if not b.buildings.cap(poly,roof,Color("d4e0df")):
		return
	for i:int in range(poly.size()):
		var p:=poly[i]
		var r:=poly[(i+1)%poly.size()]
		var low:=minf(soil.surface(p),soil.surface(r))-0.46
		var a:=Network.xyz(p,low)
		var c:=Network.xyz(r,low)
		b.buildings.fence(a,c,roof-low,CHALK)
		b.buildings.beam(Network.xyz(p,roof),Network.xyz(r,roof),0.17,0.2,Color("92a6ac"))
		if net.margin(net.nearest((p+r)*0.5))>1.0:
			b.walls.fence(a,c,roof-low,CHALK)
		if net.main_s(net.nearest(p))>0 and net.nearest(p).x<9.0:
			b.detail.beam(a,Network.xyz(p,roof),0.22,0.28,Color("c49b86"))

func canopy(poly:PackedVector2Array)->void:
	# OSM 249818174 is a long open parking canopy along QuayAccess.
	var q:=box_of(poly).get_center()
	var b:=cell(q)
	var h:=soil.surface(q)+3.65
	if not b.buildings.cap(poly,h,EAVES):
		return
	for j:int in range(poly.size()):
		var a:=poly[j]
		var c:=poly[(j+1)%poly.size()]
		b.buildings.beam(Network.xyz(a,h),Network.xyz(c,h),0.18,0.26,CHALK)
		var n:=ceili(a.distance_to(c)/6.0)
		for k:int in range(n):
			var p:=a.lerp(c,float(k)/n)
			if net.margin(net.nearest(p))<0.7:
				continue
			var foot:=Network.xyz(p,soil.surface(p)-0.25)
			b.buildings.beam(foot,Network.xyz(p,h),0.16,0.16,INK)
			b.walls.beam(foot,Network.xyz(p,h),0.16,0.16,INK)
	count+=1

func house(row:Dictionary)->void:
	var poly:=polyline(row.points)
	if poly.size()<3:
		return
	index_shape(poly)
	var id:=int(row.id)
	if id==249818174:
		canopy(poly)
		return
	if id==894865470:
		# The shed corner intersects the measured strip under the tree in
		# pn10. Clip only its render/collision footprint, never the atlas.
		var mask:=PackedVector2Array()
		for i:int in range(net.main.index(1897),net.main.index(1925)+1):
			mask.append(Network.plan(net.main.edge(i,-1,1.55)))
		for i:int in range(net.main.index(1925),net.main.index(1897)-1,-1):
			mask.append(Network.plan(net.main.points[i]))
		var parts:=Geometry2D.clip_polygons(poly,mask)
		if parts.is_empty():
			return
		poly=parts[0]
	var church:=id==TOWER_ID
	var bb:=box_of(poly)
	var q:=bb.get_center()
	var b:=cell(q)
	var base:=soil.surface(q)
	var low:=base
	var near:=false
	var levels:=int(row.tags.get("building:levels",3 if row.tags.building=="apartments" else 1+id%2))
	if row.tags.building in ["roof","toilets","shed","ruins"]:
		levels=1
	levels=clampi(levels,1,6)
	var tall:=float(row.tags.get("height",3.1*levels+0.55))
	for p:Vector2 in poly:
		low=minf(low,soil.surface(p))
		near=near or net.nearest(p).x<30
	if church:
		base=13.44-Network.DATUM
		tall=5.15
	elif id==245089453:
		# A425: commercial ground floor plus three recessed balconies.
		levels=4
		tall=3.1*levels+0.55
	# Respect mapped levels on 131387417, including the 2026 revision.
	var tint:=CHALK if church or id in [245089453,894865470] else Color(TINTS[id%TINTS.size()])
	var frontage:=id==245089453
	var roof:=base+tall
	var ground:=low-1.1
	if not b.buildings.cap(poly,roof,CHALK if church else EAVES):
		return
	count+=1
	for i:int in range(poly.size()):
		var a:=Network.xyz(poly[i],ground)
		var c:=Network.xyz(poly[(i+1)%poly.size()],ground)
		var x:=(c-a).normalized()
		var outward:=x.cross(U)
		if Geometry2D.is_point_in_polygon(Network.plan((a+c)*0.5+outward*0.1),poly):
			outward=-outward
		var offset:=U*(roof-ground)
		b.buildings.quad(a,c,c+offset,a+offset,tint,outward)
		b.buildings.beam(a+offset,c+offset,0.19,0.31,CHALK)
		if not church and near:
			b.buildings.fence(a+offset,c+offset,0.38,tint)
			b.buildings.beam(a+offset+U*0.38,c+offset+U*0.38,0.22,0.10,EAVES)
		var distance:=a.distance_to(c)
		if near:
			var sections:=ceili(distance/2.8)
			for j:int in range(sections):
				var p:=a.lerp(c,float(j)/sections)
				var r:=a.lerp(c,float(j+1)/sections)
				if net.margin(net.nearest(Network.plan((p+r)*0.5)))>0.9:
					b.walls.fence(p,r,roof-ground,tint)
		if church or distance<3.2 or not near or row.tags.building in ["roof","ruins"]:
			continue
		var windows:=clampi(floori(distance/3.8),1,12)
		for j:int in range(windows):
			var p:=a.lerp(c,(j+0.5)/windows)+outward*0.055
			for floor_id:int in range(levels):
				var door:=j==0 and floor_id==0
				p.y=base+floor_id*3.1+(1.09 if door else 1.58)
				var y:=U*(1.1 if door else 0.71)
				b.detail.quad(p-x*0.64-y,p+x*0.64-y,p+x*0.64+y,p-x*0.64+y,INK,outward)
				b.detail.beam(p-y,p+y,0.075,0.07,CHALK)
				b.detail.beam(p-y-x*0.77,p-y+x*0.77,0.26,0.13,CHALK)
				if frontage and floor_id>0 and distance>5.2:
					var sill:=p-U*1.21+outward*0.52
					b.detail.box(sill,x*(distance/windows*0.5),U*0.09,outward*0.59,CHALK)
					b.detail.box(p+outward*0.08,x*1.28,U*1.12,outward*0.06,Color("634642"))
					b.detail.box(p+outward*0.16,x*0.84,U*1.04,outward*0.045,INK)
					var rail:=sill+outward*0.55
					b.detail.beam(rail-x*1.52+U*0.94,rail+x*1.52+U*0.94,0.065,0.065,CHALK)
					for k:int in range(-3,4):
						var post:=rail+x*0.48*k
						b.detail.beam(post,post+U*0.94,0.042,0.042,CHALK)
				elif floor_id>0 and id%3!=0 and distance>5.2:
					var ledge:=p+outward*0.6-U*1.22
					b.detail.box(ledge,x*1.19,U*0.085,outward*0.64,EAVES)
					ledge+=outward*0.62
					b.detail.beam(ledge-x*1.16+U*0.95,ledge+x*1.16+U*0.95,0.085,0.085,INK)
					for k:int in [-1,0,1]:
						b.detail.beam(ledge+x*k*1.15,ledge+x*k*1.15+U*0.95,0.06,0.06,INK)
	if church:
		carmen(b,base)

## Local frame along the real south-west frontage. Commons views 09-11
## constrain the silhouette, the open belfry, lattice and stepped forecourt.
func carmen(b:Cell,base:float)->void:
	var x:=Vector3(0.728,0,0.685).normalized()
	var z:=x.cross(U)
	var a:=Vector3(-695.284,base,1196.56)
	var front:=a-x*9.0+z*0.16
	var apex:=front+U*7.02
	var mesh:=b.buildings
	mesh.triangle(front-x*4.95+U*5.05,front+x*4.95+U*5.05,apex,CHALK,z)
	for side:int in [-1,1]:
		mesh.beam(front+x*side*4.95+U*5.16+z*0.12,apex+z*0.12,0.54,0.31,CHALK)
	mesh.beam(apex,apex+U*2.17,0.14,0.14,INK)
	mesh.beam(apex+U*1.43-x*0.58,apex+U*1.43+x*0.58,0.14,0.14,INK)
	for window:Vector3 in [front,a-x*18.45+z*0.24]:
		var size:=1.45
		var h:=5.67 if window==front else 3.97
		mesh.box(window+U*h*0.5,x*size,U*h*0.5,z*0.08,Color("596469"))
		for j:int in range(-4,5):
			var p:=window+x*j*0.355+z*0.126
			mesh.beam(p,p+U*h,0.067,0.074,CHALK)
		for j:int in range(12):
			var p:=window+U*j*h/11+z*0.157
			mesh.beam(p-x*size,p+x*size,0.072,0.065,CHALK)
		for j:int in range(3):
			var p:=window+U*j*h/3+z*0.18
			mesh.beam(p-x*size,p+x*size+U*h/3,0.07,0.069,CHALK)
	# The wider opening left of the lattice is a dark recessed double door.
	mesh.box(a-x*25.8+U*1.74+z*0.25,x*2.12,U*1.74,z*0.14,INK)
	for j:int in range(8):
		var p:=a-x*15.8+z*(0.28+j*0.44)-U*(0.16*j+0.15)
		mesh.box(p-U*0.72,x*13.7,U*0.74,z*0.24,STONE.lightened(0.14))
	var tower:=a-x*1.47-z*0.11-U*1.2
	var ring:=mesh.ring(tower,2.04,24)
	for i:int in range(ring.size()):
		var p:=ring[i]
		var r:=ring[(i+1)%ring.size()]
		var normal:=((p+r)*0.5-tower).normalized()
		var high:=p+U*(12.05+0.25*(p-tower).dot(z))
		var end:=r+U*(12.05+0.25*(r-tower).dot(z))
		if normal.dot(z)>0.77 or normal.dot(-z)>0.80:
			mesh.fence(p,r,9.53,CHALK)
			mesh.quad(p+U*11.62,r+U*11.62,end,high,CHALK,normal)
		else:
			mesh.quad(p,r,end,high,CHALK,normal)
		mesh.triangle(high,end,tower+U*12.05,CHALK,U)
	mesh.beam(tower+U*11.43-x*1.9,tower+U*11.43+x*1.9,0.16,0.16,INK)
	mesh.frustum(tower+U*9.97,0.64,0.32,1.18,10,Color("886339"))
	mesh.frustum(tower+U*9.93,0.72,0.63,0.15,10,Color("c39750"))
	b.walls.frustum(tower,2.04,2.04,10.0,12,CHALK)

func plaza()->void:
	var x:=Vector3(0.728,0,0.685).normalized()
	var z:=x.cross(U)
	var origin:=Vector3(-695.284,0,1196.56)
	var b:=cell(Network.plan(origin))
	# Low terraces step down with the DEM toward the shaded western edge.
	var paving:=[Color("e1d7bf"),Color("e7dcc4"),Color("d6cdbb")]
	for i:int in range(12):
		for j:int in range(8):
			var p:=origin-x*(2.5+5*i)+z*(2.5+5*j)
			var h:=soil.surface(Network.plan(p))
			if i<6 and j==0:
				h=minf(h,12.0-Network.DATUM)
			p.y=h+0.19
			for pair:Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var along:=Vector2(-pair.y,pair.x)
				var r:=p+x*pair.x*2.5+z*pair.y*2.5
				var q:=p+x*along.x*2.5+z*along.y*2.5
				r.y=soil.surface(Network.plan(r))+0.19
				q.y=soil.surface(Network.plan(q))+0.19
				b.port.triangle(p,r,q,paving[(i+j)%3],U)
				if net.nearest(Network.plan(p)).x<23:
					b.collisions.triangle(p,r,q,STONE,U)
	for i:int in range(3):
		var center:=origin-x*(21+i*5.7)+z*35
		center.y=soil.surface(Network.plan(center))+0.12
		for side:int in [-1,1]:
			for end:int in [-1,1]:
				var post:=center+x*side*2.24+z*end*2.25
				b.detail.beam(post-U*0.5,post+U*3.5,0.16,0.16,INK)
			var top:=center+x*side*2.24+U*3.45
			b.detail.beam(top-z*2.6,top+z*2.6,0.19,0.24,INK)
		for j:int in range(-9,10):
			var top:=center+z*j*0.269+U*3.6
			b.detail.beam(top-x*2.65,top+x*2.65,0.17,0.11,WOOD)
	for i:int in range(8):
		var p:=origin-x*(3.6+i*3.88)+z*(6.4 if i%2==0 else 10.7)
		place("Palms",Network.plan(p),0.57 if i%3 else 1.02,0.13)
	for i:int in range(8):
		var p:=origin-x*2.9+z*(14+i*3.53)
		place("Shrubs",Network.plan(p),1.12,0.15)
	var hub:=Vector2(-807.8,1210.24)
	var center:=Network.xyz(hub,soil.surface(hub))
	b.port.frustum(center-U*0.32,7.9,7.72,0.56,20,EAVES)
	b.port.frustum(center+U*0.24,7.51,7.18,0.23,20,Color("7e9549"))
	b.collisions.frustum(center-U*0.32,7.9,7.7,0.77,20,STONE)
	place("Palms",hub,1.1,0.44)

## The planted splitter and palms between the beach and Taburiente are
## sketched from ortho_19. Never pave the promenade or continue through it.
func entrance()->void:
	var island:=PackedVector2Array([Vector2(-781.7,1267.2),Vector2(-774,1270.2),
		Vector2(-764,1272.3),Vector2(-764.5,1274.2),Vector2(-782.7,1289.0),
		Vector2(-784.4,1288.4),Vector2(-782.1,1276.7)])
	var hub:=Vector2(-776.5,1276.4)
	var b:=cell(hub)
	var center:=Network.xyz(hub,soil.surface(hub)+0.27)
	for i:int in range(island.size()):
		var a:=island[i]
		var c:=island[(i+1)%island.size()]
		var p:=Network.xyz(a,maxf(soil.surface(a)+0.24,net.deck(net.nearest(a))+0.13))
		var q:=Network.xyz(c,maxf(soil.surface(c)+0.24,net.deck(net.nearest(c))+0.13))
		b.port.triangle(p,q,center,Color("739855").lightened((i%3)*0.04),U)
		b.port.fence(p,q,-1.12,STONE)
		b.port.beam(p,q,0.25,0.17,CHALK)
		b.collisions.triangle(p,q,center,STONE,U)
		b.collisions.fence(p,q,-1.12,STONE)
	place("Palms",hub,0.73,0.22)
	place("Shrubs",Vector2(-770,1275),1.14,0.46)
	place("Shrubs",Vector2(-781,1282),0.95,0.37)
	for s:int in [1786,1792,1806,1812,1818,1824,1831,1838]:
		var p:=Network.plan(net.main.edge(net.main.index(s),-1,4.18))
		var lift:=net.main.points[net.main.index(s)].y+0.12-soil.surface(p)
		place("Palms",p,rng.randf_range(0.81,1.02),lift)
	# The volume beyond the seawall belongs to the original Atlantic mesh.
	for s:int in range(1789,1849,3):
		var i:=net.main.index(s)
		var j:=net.main.index(s+3.0)
		var p:=net.main.edge(i,-1,1.55,0.125)
		var q:=net.main.edge(j,-1,1.55,0.125)
		var r:=net.main.edge(j,-1,6.6,0.12)
		var t:=net.main.edge(i,-1,6.6,0.12)
		b.port.quad(p,q,r,t,Color("d4b69d"),U)
		b.port.fence(t,r,-2.1,STONE)
		b.collisions.quad(p,q,r,t,STONE,U)

func ravine()->void:
	var road:=net.main
	var tones:=[Color("726961"),Color("b0a48e"),Color("514943"),Color("948777")]
	for i:int in range(road.points.size()):
		var s:=road.station[i]
		if s<334 or s>1682:
			continue
		for n:int in range(3):
			var gap:=rng.randf_range(7.0 if s<966 else 10.5,36.0)
			var q:=Network.plan(road.edge(i,-1,gap)+U.cross(road.right[i])*rng.randf_range(-1.45,1.45))
			if net.margin(net.nearest(q))<4.0 or inside_shape(q):
				continue
			# Early farm rows and the urban paved fringe sit beside the
			# intermittent polygon, not in it. Keep boulders inside its banks.
			if not Geometry2D.is_point_in_polygon(q,soil.channel):
				continue
			var y:=soil.surface(q)
			if y>road.points[i].y+0.45:
				continue
			var b:=cell(q)
			var r:=rng.randf_range(0.16,0.88)
			var p:=Network.xyz(q,y-r*0.45)
			b.rocks.frustum(p,r,r*0.53,r*rng.randf_range(0.69,1.43),5,tones[rng.randi()%4],rng.randf()*TAU)
			if rng.randf()<0.045:
				place("Shrubs",q,rng.randf_range(0.49,0.89))
	# Scatter larger clusters farther out only inside the mapped intermittent
	# channel. Do not treat the outline as a full reservoir or a crop.
	var extent:=box_of(soil.channel)
	for i:int in range(ceili(extent.size.x/8)):
		for j:int in range(ceili(extent.size.y/8)):
			var q:=extent.position+Vector2(i+rng.randf(),j+rng.randf())*8
			if not Geometry2D.is_point_in_polygon(q,soil.channel):
				continue
			var distance:=net.nearest(q).x
			if distance<13 or distance>56 or inside_shape(q):
				continue
			var h:=soil.surface(q)
			if h+Network.DATUM<0.4:
				continue
			var b:=cell(q)
			for k:int in range(3):
				var radius:=rng.randf_range(0.29,1.06)
				var p:=Network.xyz(q+Vector2(rng.randf(),rng.randf())*2.1,h-radius*0.47)
				b.rocks.frustum(p,radius,radius*0.55,radius*1.15,6,tones[rng.randi()%4],rng.randf()*TAU)
	# Measured wall alignments. Ignore distant walls on other mountain roads.
	for row:Dictionary in net.data.lines:
		var kind:String=row.tags.get("barrier","")
		if kind.is_empty():
			continue
		var poly:=polyline(row.points)
		for i:int in range(poly.size()-1):
			var a:=poly[i]
			var c:=poly[i+1]
			var n:=ceili(a.distance_to(c)/3.5)
			for j:int in range(n):
				var p:=a.lerp(c,float(j)/n)
				var r:=a.lerp(c,float(j+1)/n)
				var mid:=(p+r)*0.5
				var hit:=net.nearest(mid)
				if hit.x>28 or net.margin(hit)<2.65 or net.margin(net.nearest(p))<1.6 or net.margin(net.nearest(r))<1.6:
					continue
				var v:=Network.xyz(p,soil.surface(p))
				var w:=Network.xyz(r,soil.surface(r))
				var b:=cell(mid)
				if int(row.id) in [249078168,249078170,249078172,249078174,249078175,1009329825]:
					# Anchor the seaward wall to the walk rather than the beach below.
					seawall(p,r,b)
					continue
				if kind=="guard_rail":
					b.detail.beam(v+U*0.69,w+U*0.69,0.11,0.26,Color("95aaae"))
					b.detail.beam(v-U*0.2,v+U*0.81,0.12,0.1,Color("789395"))
				else:
					var h:=1.02 if kind=="wall" else 0.52
					b.detail.fence(v-U*1.3,w-U*1.3,h+1.3,BASALT)
					b.detail.beam(v+U*h,w+U*h,0.34,0.14,STONE)
				b.solid.fence(v-U*0.4,w-U*0.4,1.22,BASALT)

func seawall(p:Vector2,q:Vector2,b:Cell)->void:
	var v:=Network.xyz(p,net.deck(net.nearest(p))+0.13)
	var w:=Network.xyz(q,net.deck(net.nearest(q))+0.13)
	b.detail.beam(v+U*0.26,w+U*0.26,0.34,0.96,Color("655954"))
	b.detail.beam(v+U*0.76,w+U*0.76,0.42,0.11,STONE)
	b.solid.fence(v-U*0.26,w-U*0.26,1.07,BASALT)

func harbour()->void:
	for row:Dictionary in net.data.lines:
		var kind:String=row.tags.get("man_made","")
		if kind not in ["pier","breakwater"]:
			continue
		var poly:=polyline(row.points)
		if poly.size()<2 or box_of(poly).position.y>2020:
			continue
		var closed:=poly[0]==poly[-1]
		var stone:=kind=="breakwater"
		var h:=(3.65 if stone else 1.34)-Network.DATUM
		var tint:=BASALT if stone else Color("d5c6ac")
		var b:=cell(box_of(poly).get_center())
		if closed:
			var lid:=poly.slice(0,-1)
			b.port.cap(lid,h,tint)
		for i:int in range(poly.size()-1):
			var a:=Network.xyz(poly[i],h)
			var c:=Network.xyz(poly[i+1],h)
			var length:=a.distance_to(c)
			if closed:
				b.port.fence(a,c,-4.4 if stone else -1.15,tint.darkened(0.21))
			else:
				b.port.beam(a,c,1.1 if not stone else 4.1,0.42 if not stone else 3.7,tint)
			if stone:
				var count_blocks:=ceili(length/2.1)
				var out:=(c-a).normalized().cross(U)
				for j:int in range(count_blocks):
					var p:=a.lerp(c,float(j)/count_blocks)-U*rng.randf_range(0.78,2.9)
					var size:=rng.randf_range(0.62,1.24)
					if p.z>1960 or net.margin(net.nearest(Network.plan(p)))<2:
						continue
					b.port.box(p,out*size,Vector3.UP*size*0.93,U.cross(out)*size,Color("746c63").lightened(rng.randf()*0.17))
			elif length>5.0 and closed:
				b.detail.frustum(a,0.095,0.09,0.55,6,INK)
				b.detail.frustum(a+U*0.53,0.135,0.135,0.07,6,EAVES)
			if stone and net.nearest(Network.plan((a+c)*0.5)).x<23.0:
				b.collisions.fence(a,c,-4.4,BASALT)
		dock_count+=1

func inside_shape(q:Vector2)->bool:
	for poly:PackedVector2Array in shapes.get(Vector2i((q/30).floor()),[]):
		if Geometry2D.is_point_in_polygon(q,poly):
			return true
	return false

## Only the documented crop fronts at the two rural entrances. Edge
## alignments follow the crop polygons. Masonry height is estimated.
func crop_edge(poly:PackedVector2Array)->void:
	for i:int in range(poly.size()):
		var a:=poly[i]
		var c:=poly[(i+1)%poly.size()]
		var n:=ceili(a.distance_to(c)/2.75)
		for j:int in range(n):
			var p:=a.lerp(c,float(j)/n)
			var r:=a.lerp(c,float(j+1)/n)
			var mid:=(p+r)*0.5
			var hit:=net.nearest(mid)
			if net.main_s(hit)<235.0 or hit.w<0 or hit.x>9.3 or net.margin(hit)<0.72:
				continue
			if net.main_s(hit)<844 and net.margin(hit)<2.65:
				continue
			if net.margin(net.nearest(p))<0.46 or net.margin(net.nearest(r))<0.46:
				continue
			if net.main.is_access(net.intervals[int(hit.y)],1):
				continue
			var b:=cell(mid)
			var v:=Network.xyz(p,soil.surface(p))
			var w:=Network.xyz(r,soil.surface(r))
			var l:=Vector3.UP*0.98
			b.detail.fence(v-U*0.86,w-U*0.86,1.84,Color("746859"))
			b.detail.beam(v+l,w+l,0.34,0.12,STONE)
			b.solid.fence(v-U*0.46,w-U*0.46,1.5,STONE)

func field(item:Dictionary)->void:
	var attr:Dictionary=item.attributes
	var crop:String=attr.CULTIVO_NA
	if attr.TECNICA_NA=="Invernadero" or crop not in ["Platanera","Aguacate","Mango","Papaya","Cítricos"]:
		return
	var kind:="Bananas" if crop=="Platanera" else "Orchards"
	var step:=3.84 if kind=="Bananas" else 6.1
	var rings:Array[PackedVector2Array]=[]
	for ring:Array in item.rings_m:
		var poly:=Builder.polygon(ring)
		if poly.size()>=3:
			rings.append(poly)
	if rings.is_empty():
		return
	if int(item.source_record) in [40846,40862,43909,43917,43924,43928]:
		crop_edge(rings[0])
	var bb:=box_of(rings[0]).intersection(bounds)
	if not bb.has_area():
		return
	for i:int in range(ceili(bb.size.x/step)):
		for j:int in range(ceili(bb.size.y/step)):
			var p:=bb.position+Vector2(i+0.5,j+0.5)*step+Vector2(rng.randf()-0.5,rng.randf()-0.5)*0.5
			var hit:=net.nearest(p)
			if hit.x>53 or net.margin(hit)<2.6 or (hit.x>33 and rng.randf()<0.56):
				continue
			var inside:=false
			for poly:PackedVector2Array in rings:
				if Geometry2D.is_point_in_polygon(p,poly):
					inside=not inside
			if inside:
				place(kind,p,rng.randf_range(0.8,1.22))

func place(kind:String,q:Vector2,scale:float,up:=0.0)->void:
	if soil.occupied.has(Vector2i((q/2.8).floor())) or inside_shape(q):
		return
	if net.margin(net.nearest(q))<2.1:
		return
	var pos:=Network.xyz(q,soil.surface(q)+up)
	if pos.y+Network.DATUM<0.55:
		return
	var key:=Vector2i((q/110).floor())
	if not patches.has(kind):
		patches[kind]={}
	if not patches[kind].has(key):
		var transforms:Array[Transform3D]=[]
		patches[kind][key]=transforms
	var basis:=Basis(U,rng.randf()*TAU).scaled(Vector3(scale,scale*rng.randf_range(0.93,1.07),scale))
	patches[kind][key].append(Transform3D(basis,pos))
	soil.reserve(q)
	plant_count+=1
	if kind in ["Palms","Orchards","Trees"] and net.nearest(q).x<23.0:
		var b:=cell(q)
		b.solid.frustum(pos-U*0.34,0.25*scale,0.18*scale,3.5*scale,6,WOOD)
		if kind=="Palms":
			b.detail.frustum(pos-U*0.15,0.89,0.88,0.24,10,STONE)
