extends RefCounted
## Local roadside detail: OSM building/roads and PNOA parking outlines.
## Rendered surfaces are also the collision surfaces; no parked vehicles.
const Route = preload("res://tools/generate_time_map_route.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const U := Vector3.UP
const REGION := Rect2(-550,-310,110,220)
const PLASTER := Color("e8dfc7")
const GREEN := Color("53786d")
const AMBER := Color("ac884f")
const GLASS := Color("314b50")
const ROCK := Color("75685b")
const WHITE := Color("f6f1dc")
const RED := Color("a64d3e")
const ASPHALT := Color("50535b")
const CONCRETE := Color("bcb7a6")
const GRAVEL := Color("928674")
var route: Route
var dem: RefCounted
var concrete: PackedVector2Array
var gravel: PackedVector2Array
var gravel_outline: PackedVector2Array
var terrace: PackedVector2Array
var footprint: PackedVector2Array
var north: PackedVector3Array
var north_widths := PackedFloat32Array()
var area := Meshes.new()
var paint := Meshes.new()
var walls := Meshes.new()
var props := Meshes.new()
var hits := Meshes.new()
var building := Meshes.new()
var facade := Meshes.new()

func prepare(r: Route, ground: RefCounted, layout: Dictionary, houses: Array, features: Array) -> void:
	route=r
	dem=ground
	concrete=Meshes.polygon(layout.concrete_polygon_m)
	gravel=Meshes.polygon(layout.gravel_polygon_m)
	gravel_outline=gravel
	for entry:Array in layout.gravel_entries_m:
		var merged:=Geometry2D.merge_polygons(gravel,Meshes.polygon(entry))
		if merged.size()==1: gravel=merged[0]
	terrace=Meshes.polygon(layout.terrace_polygon_m)
	for house: Dictionary in houses:
		if int(house.osm_id)==int(layout.building_osm_id): footprint=Meshes.polygon(house.footprint_m)
	var points := PackedVector2Array([Route.plan(route.centres[-1])])
	for id: Variant in layout.north_road_osm_ways:
		for item: Dictionary in features:
			if int(item.osm_id)!=int(id): continue
			for p: Array in item.points_m:
				var q:=Route.xy(p)
				if q.y>=points[-1].y-0.01: continue
				points.append(q)
				if q.distance_to(Route.xy(layout.north_end_m))<0.2: break
			if points[-1].distance_to(Route.xy(layout.north_end_m))<0.2: break
	var y:=route.centres[-1].y
	var width:=route.widths[-1]
	north.append(route.centres[-1]);north_widths.append(width)
	var cumulative:=0.0
	for i: int in range(1,points.size()):
		var distance:=points[i].distance_to(points[i-1])
		var steps:=maxi(1,ceili(distance/1.5))
		for j: int in range(1,steps+1):
			var p:=points[i-1].lerp(points[i],float(j)/steps)
			var sample: float=dem.height(p)
			y=clampf(sample,y-distance/steps*0.075,y+distance/steps*0.075)
			cumulative+=distance/steps
			north.append(Vector3(p.x,y,p.y));north_widths.append(lerpf(width,7.0,smoothstep(0.0,12.0,cumulative)))
	print("Mirador north LP-1 connection: ",cumulative," m; ",north.size()," samples")

func exclusions() -> Array[PackedVector2Array]:
	return [concrete,gravel,terrace,footprint,_north_polygon()]

func _north_polygon() -> PackedVector2Array:
	var poly:=PackedVector2Array()
	for side: int in [-1,1]:
		for k: int in range(north.size()):
			var i:=k if side<0 else north.size()-1-k
			poly.append(Route.plan(north[i]+Route.right_at(north,i)*side*(north_widths[i]*0.5+0.65)))
	return poly

func _edge_distance(p: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p,poly): return 0.0
	var d:=INF
	for i: int in range(poly.size()):
		d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return d

func _north_nearest(p: Vector2) -> Vector3:
	var best:=Vector3(INF,0,0)
	for i: int in range(north.size()-1):
		var a:=Route.plan(north[i]);var b:=Route.plan(north[i+1])
		var u:=clampf((p-a).dot(b-a)/a.distance_squared_to(b),0.0,1.0)
		var d:=p.distance_to(a.lerp(b,u))
		if d<best.x: best=Vector3(d,lerpf(north[i].y,north[i+1].y,u),lerpf(north_widths[i],north_widths[i+1],u)*0.5)
	return best

func _concrete_height(p: Vector2) -> float:
	var hit:=route.nearest(p)
	if hit.y<0: return 253.28
	var i:=int(hit.y)
	var road_y:=lerpf(route.centres[i].y,route.centres[i+1].y,hit.z)
	return lerpf(road_y-0.025,253.28,smoothstep(0.0,10.0,maxf(0.0,route.margin(hit))))

func _gravel_height(p: Vector2) -> float:
	var near:=_north_nearest(p)
	return near.y-0.035+minf(maxf(near.x-near.z,0.0)*0.016,0.22)

func terrain_height(p: Vector2, h: float) -> float:
	if not REGION.has_point(p): return h
	var hit:=route.nearest(p)
	if route.margin(hit)<0.15 and p.y>=north[0].z: return h
	var dc:=_edge_distance(p,concrete)
	var dg:=_edge_distance(p,gravel)
	var dt:=_edge_distance(p,terrace)
	var nr:=_north_nearest(p)
	var dn:=maxf(0.0,nr.x-nr.z)
	if p.y>north[0].z+0.3 or p.y<north[-1].z-0.7: dn=INF
	if dc<2.8: h=lerpf(_concrete_height(p)-0.25,h,smoothstep(0.3,2.8,dc))
	if dt<2.2: h=lerpf(253.08,h,smoothstep(0.1,2.2,dt))
	if dg<2.6: h=lerpf(_gravel_height(p)-0.22,h,smoothstep(0.2,2.6,dg))
	if dn<3.0: h=lerpf(nr.y-0.22,h,smoothstep(0.15,3.0,dn))
	return h

func open_access(p: Vector2) -> bool:
	return REGION.has_point(p) and _edge_distance(p,concrete)<0.70

func bake(output: Callable, parent: Node3D) -> void:
	_surface(concrete,_concrete_height,CONCRETE)
	_surface(gravel,_gravel_height,GRAVEL)
	_surface(terrace,func(_p:Vector2)->float:return 253.28,Color("d4c6a9"))
	_north_road()
	_building()
	_parking_detail()
	output.call("MiradorSurfaces",area.mesh(),area.vertices,"Roads","flat",0.0)
	output.call("MiradorMarkings",paint.mesh(),PackedVector3Array(),"Roads","flat",0.0)
	output.call("MiradorBuilding",building.mesh(),building.vertices,"Buildings","flat",0.0)
	output.call("MiradorFacade",facade.mesh(),PackedVector3Array(),"Buildings","flat",0.0)
	output.call("MiradorStone",walls.mesh(),walls.vertices,"Props","masonry",0.0)
	output.call("MiradorFurniture",props.mesh(),hits.vertices,"Props","flat",0.0)
	var label:=Label3D.new()
	label.name="MiradorText"
	label.text="MIRADOR EL TIME"
	label.font_size=82
	label.pixel_size=0.012
	label.outline_size=0
	label.modulate=WHITE
	label.position=Vector3(-483.2,256.22,-130.0)
	label.basis=Basis.looking_at(Vector3(-0.88,0,0.47),U)
	label.shaded=true
	parent.add_child(label)
	label.owner=parent.owner

func _surface(poly: PackedVector2Array, height: Callable, tint: Color) -> void:
	# Tessellate into metre cells so smooth grades are shared by all faces.
	var bb:=Rect2(poly[0],Vector2.ZERO)
	for p: Vector2 in poly: bb=bb.expand(p)
	for x: int in range(floori(bb.position.x),ceili(bb.end.x)):
		for z: int in range(floori(bb.position.y),ceili(bb.end.y)):
			var cell:=PackedVector2Array([Vector2(x,z),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)])
			for part: PackedVector2Array in Geometry2D.intersect_polygons(poly,cell):
				var ids:=Geometry2D.triangulate_polygon(part)
				for i: int in range(0,ids.size(),3):
					var v:=PackedVector3Array()
					for k: int in range(3):
						var p:=part[ids[i+k]]
						v.append(Vector3(p.x,height.call(p),p.y))
					area.triangle(v[0],v[1],v[2],tint.lightened(0.009*sin(x*2.7+z*4.3)),U)

func _north_road() -> void:
	for i: int in range(north.size()-1):
		var a:=north[i];var b:=north[i+1]
		var r1:=Route.right_at(north,i);var r2:=Route.right_at(north,i+1)
		var w1:=north_widths[i]*0.5;var w2:=north_widths[i+1]*0.5
		area.quad(a-r1*w1,b-r2*w2,b+r2*w2,a+r1*w1,ASPHALT,U)
		for side: int in [-1,1]:
			_strip(a+r1*side*(w1-0.14),b+r2*side*(w2-0.14),0.10,WHITE)
		if i%5<2: _strip(a,b,0.12,WHITE)

func _strip(a: Vector3,b: Vector3,width: float,tint: Color) -> void:
	var d:=Vector3(-(b.z-a.z),0,b.x-a.x).normalized()*width*0.5
	paint.quad(a-d+U*0.018,b-d+U*0.018,b+d+U*0.018,a+d+U*0.018,tint,U)

func _building() -> void:
	var base:=253.28
	var roof:=256.55
	building.cap(footprint,roof,Color("adab99"))
	var roof_axis:=Vector3(-0.47,0,-0.88)
	var roof_across:=Vector3(0.88,0,-0.47)
	facade.box(Vector3(-504,roof+0.035,-125),roof_axis*10.0,U*0.035,roof_across*5.7,Color("799085"))
	for i:int in range(3):
		facade.box(Vector3(-501-i*3.1,roof+0.18,-118-i*5.1),roof_axis*0.65,U*0.18,roof_across*0.56,Color("e5dfd0"))
	for i: int in range(footprint.size()):
		var a2:=footprint[i];var b2:=footprint[(i+1)%footprint.size()]
		var a:=Vector3(a2.x,base,a2.y);var b:=Vector3(b2.x,base,b2.y)
		var width:=a.distance_to(b)
		if width<0.05:continue
		var axis:=(b-a).normalized()
		var outward:=axis.cross(U)
		if Geometry2D.is_point_in_polygon((a2+b2)*0.5+Route.plan(outward)*0.03,footprint):outward=-outward
		building.quad(a-U*1.6,b-U*1.6,b+U*(roof-base),a+U*(roof-base),PLASTER,outward)
		facade.beam(a+U*0.22,b+U*0.22,0.08,0.57,ROCK)
		facade.beam(a+U*3.13+outward*0.24,b+U*3.13+outward*0.24,0.58,0.29,PLASTER)
		if width<3.0:continue
		var street:=outward.x>0.45 and outward.z<0.65
		var bays:=maxi(1,roundi(width/2.65))
		for j: int in range(bays):
			var mid:=a.lerp(b,(j+0.5)/bays)+outward*0.055
			var span:=minf(width/bays*0.39,1.12)
			var tall:=street and j>=bays/2
			var y:=1.52 if tall else 1.77
			var half:=1.19 if tall else 0.64
			facade.box(mid+U*y,axis*span,U*half,outward*0.06,AMBER)
			facade.box(mid+U*y+outward*0.085,axis*(span-0.09),U*(half-0.12),outward*0.027,GLASS)
			facade.box(mid+U*y+outward*0.135,axis*0.045,U*half,outward*0.035,AMBER)
			facade.box(mid+axis*span*1.17+U*1.55,axis*0.12,U*1.51,outward*0.11,GREEN)
			if tall:facade.box(mid+axis*0.13+U*1.13+outward*0.17,axis*0.026,U*0.12,outward*0.026,WHITE)
		if street:
			facade.box((a+b)*0.5+outward*0.52+U*2.97,axis*width*0.5,U*0.12,outward*0.65,Color("bab4a3"))
			if width>12.0:
				var glass_center:=a.lerp(b,0.24)+U*1.65+outward*0.155
				facade.box(glass_center,axis*width*0.21,U*1.22,outward*0.035,GLASS)
				for k: int in range(5):
					facade.box(glass_center+axis*width*(k-2)*0.102,axis*0.035,U*1.22,outward*0.065,Color("495450"))
				facade.box(glass_center+U*1.36,axis*width*0.21,U*0.28,outward*0.065,Color("323b38"))

func _solid_box(center:Vector3,x:Vector3,y:Vector3,z:Vector3,tint:Color)->void:
	props.box(center,x,y,z,tint);hits.box(center,x,y,z,tint)

func _railing(a:Vector3,b:Vector3)->void:
	var len:=a.distance_to(b)
	var cells:=maxi(1,ceili(len/1.4))
	for i:int in range(cells):
		var p:=a.lerp(b,float(i)/cells);var q:=a.lerp(b,float(i+1)/cells)
		props.beam(p+U*0.98,q+U*0.98,0.09,0.09,RED)
		props.beam(p+U*0.42,q+U*0.42,0.055,0.055,WHITE)
		props.beam(p,p+U*1.02,0.08,0.08,WHITE)
		hits.fence(p,q,1.02,WHITE)

func _parking_detail() -> void:
	# Cement bay stripes against the local, leaving open manoeuvring width.
	var start:=Vector2(-491.7,-148.0); var end:=Vector2(-479.1,-124.3)
	var axis:=(end-start).normalized();var side:=Vector2(axis.y,-axis.x)
	for i:int in range(8):
		var a:=start+axis*(i*2.6)+side*0.6;var b:=a+side*4.6
		if Geometry2D.is_point_in_polygon(a,concrete) and Geometry2D.is_point_in_polygon(b,concrete):
			_strip(Vector3(a.x,_concrete_height(a),a.y),Vector3(b.x,_concrete_height(b),b.y),0.10,WHITE)
	# Stone retaining bank on the inside of the hairpin, beyond the verge.
	for i:int in range(route.index(6050.0),route.index(6073.0)):
		var a:=route.edge(i,1,1.65,-0.15);var b:=route.edge(i+1,1,1.65,-0.15)
		var rise:=clampf(float(dem.height(Route.plan(a+route.rights[i]*2.2)))-a.y+0.45,0.65,2.25)
		walls.beam(a+U*rise*0.5,b+U*rise*0.5,0.48,rise,ROCK)
		props.beam(a+U*rise,b+U*rise,0.55,0.12,Color("b0a48f"))
	# Outermost retaining edge only; no railing across the road entrance.
	var edge_a:=Vector3(-470.8,_concrete_height(Vector2(-470.8,-128)),-128)
	var edge_b:=Vector3(-478,_concrete_height(Vector2(-478,-117.6)),-117.6)
	_railing(edge_a,edge_b)
	for i:int in range(4):
		var p:=Vector3(-500.5-i*3.4,253.28,-104.5-i*1.95)
		props.beam(p,p+U*5.7,0.075,0.075,WHITE)
		props.frustum(p,0.24,0.15,0.43,8,ROCK)
	# Discrete planters and flower colour beside the facade.
	for p2:Vector2 in [Vector2(-489.9,-149.5),Vector2(-480.6,-125.0),Vector2(-481.4,-121.4)]:
		var p:=Vector3(p2.x,_concrete_height(p2),p2.y)
		props.frustum(p,0.25,0.38,0.48,8,RED)
		props.frustum(p+U*0.43,0.28,0.13,0.43,7,GREEN)
		props.frustum(p+U*0.80,0.13,0.22,0.10,6,Color("db9a5c"))
	# The gravel strip runs parallel to the source LP-1. Retaining wall on
	# the outer side, outside the parking aisle; preserve both mouths.
	for i:int in range(1,5):
		var a2:=gravel_outline[i];var b2:=gravel_outline[i+1]
		var a:=Vector3(a2.x,_gravel_height(a2),a2.y);var b:=Vector3(b2.x,_gravel_height(b2),b2.y)
		walls.beam(a+U*0.18,b+U*0.18,0.34,0.72,ROCK)
	# Parking sign, recycling containers by the outside edge, away from aisle.
	var sign2:=Vector2(-464.8,-211.2);var sign:=Vector3(sign2.x,_gravel_height(sign2),sign2.y)
	props.beam(sign,sign+U*2.4,0.085,0.085,Color("84918f"))
	props.box(sign+U*2.1,Vector3.RIGHT*0.35,U*0.35,Vector3.BACK*0.055,Color("236aa1"))
	var p:=sign+U*2.1+Vector3.BACK*0.064
	props.beam(p-U*0.23-Vector3.RIGHT*0.10,p+U*0.23-Vector3.RIGHT*0.10,0.06,0.06,WHITE)
	props.beam(p+U*0.23-Vector3.RIGHT*0.10,p+U*0.23+Vector3.RIGHT*0.14,0.06,0.06,WHITE)
	props.beam(p+U*0.23+Vector3.RIGHT*0.14,p+U*0.02+Vector3.RIGHT*0.14,0.06,0.06,WHITE)
	props.beam(p+U*0.02+Vector3.RIGHT*0.14,p+U*0.02-Vector3.RIGHT*0.10,0.06,0.06,WHITE)
	for i:int in range(3):
		var q:=Vector2(-466.5-i*0.55,-214.8-i*1.5);var c:=Vector3(q.x,_gravel_height(q)+0.58,q.y)
		_solid_box(c,Vector3.RIGHT*0.50,U*0.58,Vector3.BACK*0.63,[Color("657d66"),Color("c0a23c"),Color("4e7190")][i])
		props.box(c+U*0.62,Vector3.RIGHT*0.56,U*0.06,Vector3.BACK*0.68,Color("373f3d"))
	# Rest area, palm and bus shelter on the outside of the original road.
	var stop:=Vector2(-472.5,-187.8);var base:=dem.ground(stop,0.1) as Vector3
	var palm:=base+Vector3(1.7,0,-4.2)
	props.frustum(palm,0.46,0.23,5.1,9,Color("9b8060"))
	for i:int in range(12):
		var angle:=i*TAU/12;var dir:=Vector3(cos(angle),0,sin(angle));var across:=U.cross(dir)*0.32
		var tip:=palm+U*4.35+dir*2.8;var mid:=palm+U*5.55+dir*1.45
		props.quad(palm+U*5.1,mid+across,tip,mid-across,Color("597541").lightened(float(i%3)*0.07),U)
	for dx:float in [-1.25,1.25]:
		props.beam(base+Vector3(dx,0,0),base+Vector3(dx,2.52,0),0.11,0.11,GREEN)
		props.beam(base+Vector3(dx,0,-1.0),base+Vector3(dx,2.52,-1.0),0.11,0.11,GREEN)
	props.box(base+Vector3(0,2.55,-0.5),Vector3.RIGHT*1.48,U*0.08,Vector3.BACK*0.75,Color("b8aa8a"))
	props.box(base+Vector3(0,0.54,-0.66),Vector3.RIGHT*0.96,U*0.08,Vector3.BACK*0.26,AMBER)
	props.box(base+Vector3(0,0.98,-0.89),Vector3.RIGHT*0.96,U*0.25,Vector3.BACK*0.045,AMBER)
