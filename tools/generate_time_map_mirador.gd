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
const FRONT_START := Vector3(-477.738,253.28,-116.855)
const FRONT_AXIS := Vector3(-0.473692,0,-0.880689)
const FRONT_OUT := Vector3(0.880689,0,-0.473692)
const FRONT_BLACK := Color("2b302d")
const FRONT_CREAM := Color("e4d7b6")
const FRONT_GREEN := Color("708067")
const FRONT_OCHRE := Color("c99a3f")
const ASPHALT := Color("50535b")
const CONCRETE := Color("b4b6b5")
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
	_facade_detail()
	output.call("MiradorSurfaces",area.mesh(),area.vertices,"Roads","flat",0.0)
	output.call("MiradorMarkings",paint.mesh(),PackedVector3Array(),"Roads","flat",0.0)
	output.call("MiradorBuilding",building.mesh(),building.vertices,"Buildings","flat",0.0)
	output.call("MiradorFacade",facade.mesh(),PackedVector3Array(),"Buildings","flat",0.0)
	output.call("MiradorStone",walls.mesh(),walls.vertices,"Props","masonry",0.0)
	output.call("MiradorFurniture",props.mesh(),hits.vertices,"Props","flat",0.0)
	var label:=Label3D.new()
	label.name="MiradorText"
	label.text="MIRADOR EL TIME"
	label.font_size=90
	label.pixel_size=0.0125
	label.outline_size=0
	label.modulate=Color("f6e5bb")
	label.position=FRONT_START+FRONT_AXIS*6.4+FRONT_OUT*0.95+U*3.93
	label.basis=Basis.looking_at(-FRONT_OUT,U)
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
					var color:=tint
					if poly==concrete:
						# Weathered exposed retaining apron. Darken near the actual
						# drop edge only, rather than altering the slab elevation.
						var q:=Route.plan((v[0]+v[1]+v[2])/3.0)
						var d:=q.distance_to(Geometry2D.get_closest_point_to_segment(q,concrete[5],concrete[6]))
						d=minf(d,q.distance_to(Geometry2D.get_closest_point_to_segment(q,concrete[6],concrete[7])))
						color=Color("656965").lerp(tint,smoothstep(0.1,5.75,d))
					area.triangle(v[0],v[1],v[2],color.lightened(0.009*sin(x*2.7+z*4.3)),U)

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
		if outward.dot(FRONT_OUT)>0.88 and absf((a-FRONT_START).dot(FRONT_OUT))<1.6:
			continue # Main elevation is detailed as a continuous composition below.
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

func _front(s:float, y:float, offset:float=0.0)->Vector3:
	return FRONT_START+FRONT_AXIS*s+FRONT_OUT*offset+U*y

func _front_panel(s:float, width:float, height:float, y:float, tint:Color, offset:float=0.08)->void:
	facade.box(_front(s,y,offset),FRONT_AXIS*width*0.5,U*height*0.5,FRONT_OUT*0.055,tint)

func _front_window(s:float, width:float, height:float, y:float, frame:Color, panes:int)->void:
	_front_panel(s,width,height,y,frame,0.16)
	_front_panel(s,width-0.16,height-0.16,y,GLASS,0.23)
	for k:int in range(1,panes):
		_front_panel(s-width*0.5+width*k/panes,0.075,height,y,frame,0.30)
	if height>1.3: _front_panel(s,width,0.075,y+height*0.16,frame,0.30)

func _facade_detail()->void:
	# One continuous frontage spans the two aligned OSM edges. The visual
	# zones follow observation, not a reconstruction of copyrighted imagery.
	_front_panel(6.1,12.15,2.77,1.53,FRONT_BLACK,0.11)
	for s:float in [1.6,4.7,7.8,10.8]:
		_front_window(s,2.68,1.95,1.62,Color("59605a"),3)
		# Simplified information displays, without copied posters or logos.
		_front_panel(s+0.69,0.57,0.93,1.25,Color("596a62"),0.32)
		for k:int in range(3):
			_front_panel(s+0.69,0.44,0.12,0.94+k*0.24,[Color("ba9863"),Color("c7c9a9"),Color("876e5c")][k],0.39)
	facade.box(_front(6.0,2.97,0.56),FRONT_AXIS*6.22,U*0.10,FRONT_OUT*0.72,FRONT_BLACK)
	# Projecting rectangular roof sign; text is native Label3D above the canopy.
	facade.box(_front(6.4,3.93,0.84),FRONT_AXIS*5.40,U*0.59,FRONT_OUT*0.105,FRONT_BLACK)
	for s:float in [1.8,10.6]:
		facade.beam(_front(s,3.10,0.80),_front(s,4.06,0.80),0.075,0.075,FRONT_BLACK)
	# Cream wall: two generous ochre shopfront bays, then progressively solid
	# panels and small windows. Different widths deliberately break repetition.
	_front_panel(23.05,21.65,2.78,1.54,FRONT_CREAM,0.065)
	facade.box(_front(23.05,2.99,0.56),FRONT_AXIS*10.83,U*0.13,FRONT_OUT*0.73,Color("d4c3a0"))
	for s:float in [12.4,18.3,25.15,31.9]:
		_front_panel(s,0.23,2.83,1.54,FRONT_GREEN,0.24)
	_front_window(13.45,1.48,2.2,1.33,FRONT_OCHRE,2)
	_front_window(16.0,2.87,1.47,1.88,FRONT_OCHRE,3)
	_front_panel(16.0,2.88,0.57,0.85,Color("d8a84f"),0.17)
	_front_window(20.3,2.93,1.52,1.79,FRONT_OCHRE,4)
	_front_window(24.1,1.15,1.23,1.68,FRONT_BLACK,2)
	_front_window(28.0,2.65,1.19,1.86,FRONT_BLACK,3)
	_front_panel(26.0,0.89,0.90,1.10,Color("ad8b75"),0.19)
	_front_panel(30.65,1.22,0.61,1.53,Color("b59a79"),0.19)
	# Simple abstract poster panes and a wall-mounted AC unit; no trade dress.
	for s:float in [18.9,22.4,29.9]:
		_front_panel(s,0.85,0.61,2.40,Color("c1bba8"),0.22)
		facade.box(_front(s,2.40,0.30),FRONT_AXIS*0.25,U*0.22,FRONT_OUT*0.075,Color("555c56"))
	for s:float in [13.55,14.7,21.05,23.1,26.0]:
		_front_panel(s,0.43,0.60,0.8,Color("c49b62"),0.33)
		_front_panel(s,0.32,0.09,0.97,Color("e5d3b0"),0.40)
	# Stone plinth uses individual coloured stone courses; keep wall geometry
	# and collision unchanged. Service end is plain off-white, no shop glass.
	for i:int in range(55):
		var s:=12.5+i*0.395
		for row:int in range(2):
			var shifted:=s+float(row)*0.17
			if shifted>33.65:continue
			_front_panel(shifted,0.37,0.235,0.17+row*0.25,Color("8c8171").lightened(0.12*sin(i*1.9+row*3.7)),0.24)
	_front_panel(34.15,1.85,2.8,1.54,Color("f4f0e2"),0.08)
	# pedestrian railing against the elevation, gaps at both accesses.
	for segment:Vector2 in [Vector2(12.6,13.3),Vector2(14.55,18.15),Vector2(18.9,24.8),Vector2(25.5,32.8)]:
		var count:=maxi(1,ceili((segment.y-segment.x)/1.4))
		for i:int in range(count):
			var a:=_front(lerpf(segment.x,segment.y,float(i)/count),0.06,0.75)
			var b:=_front(lerpf(segment.x,segment.y,float(i+1)/count),0.06,0.75)
			props.beam(a+U*0.86,b+U*0.86,0.062,0.062,WHITE)
			props.beam(a+U*0.36,b+U*0.36,0.05,0.055,RED if i%3==1 else WHITE)
			props.beam(a,a+U*0.89,0.075,0.075,WHITE)
	# Two pots with compact tree silhouettes, tucked beside the wall.
	for s:float in [9.6,28.8]:
		var p:=_front(s,0.02,0.56)
		props.frustum(p,0.30,0.38,0.44,8,Color("a77c59"))
		props.beam(p+U*0.38,p+U*1.50,0.11,0.11,Color("78654c"))
		for j:int in range(5):
			var a:=j*TAU/5.0
			var leaf:=p+U*(1.22+0.10*sin(a))+Vector3(cos(a),0,sin(a))*0.23
			props.frustum(leaf,0.27,0.34,0.38,5,Color("71864e").lightened(0.04*j))
	# Exposed cement terrace edge: ground-following dark masonry skirt rather
	# than an enormous pale slope. Visual only, outside the parking surface.
	for i:int in range(5,8):
		var a:=concrete[i];var b:=concrete[i+1]
		var normal:=(b-a).normalized().orthogonal()
		if Geometry2D.is_point_in_polygon((a+b)*0.5+normal*0.05,concrete):normal=-normal
		var count:=maxi(1,ceili(a.distance_to(b)/1.0))
		for j:int in range(count):
			var p:=a.lerp(b,float(j)/count);var q:=a.lerp(b,float(j+1)/count)
			var top_a:=Vector3(p.x,_concrete_height(p)-0.02,p.y)
			var top_b:=Vector3(q.x,_concrete_height(q)-0.02,q.y)
			var mid_a:=dem.ground(p+normal*2.7,0.10) as Vector3
			var mid_b:=dem.ground(q+normal*2.7,0.10) as Vector3
			var low_a:=dem.ground(p+normal*5.3,0.09) as Vector3
			var low_b:=dem.ground(q+normal*5.3,0.09) as Vector3
			var color:=Color("74695c").lightened(0.06*sin(j*2.1+i))
			facade.quad(top_a,top_b,mid_b,mid_a,color,U)
			facade.quad(mid_a,mid_b,low_b,low_a,color.darkened(0.10),U)
	# Taller visible dry-stone cladding follows the bank behind the existing
	# parking wall. It sits behind the original collision and cannot narrow
	# either entrance. Crest rests in the sampled slope, not an isolated fin.
	for i:int in range(1,5):
		var a:=gravel_outline[i];var b:=gravel_outline[i+1]
		var outward:=(b-a).normalized().orthogonal()
		if Geometry2D.is_point_in_polygon((a+b)*0.5+outward*0.06,gravel):outward=-outward
		var length:=a.distance_to(b);var count:=maxi(1,ceili(length/0.75))
		for j:int in range(count):
			var p:=a.lerp(b,float(j)/count);var q:=a.lerp(b,float(j+1)/count)
			var v:=p+outward*0.18;var w:=q+outward*0.18
			var bottom_a:=_gravel_height(p)+0.48;var bottom_b:=_gravel_height(q)+0.48
			var h1:=clampf(float(dem.height(p+outward*1.6))-bottom_a,0.12,2.1)
			var h2:=clampf(float(dem.height(q+outward*1.6))-bottom_b,0.12,2.1)
			var va:=Vector3(v.x,bottom_a,v.y);var vb:=Vector3(w.x,bottom_b,w.y)
			var ta:=va+U*h1;var tb:=vb+U*h2
			var out3:=Vector3(-outward.x,0,-outward.y)
			facade.quad(va,vb,tb,ta,Color("3a3933"),out3)
			var rows:=maxi(1,ceili(maxf(h1,h2)/0.38))
			for row:int in range(rows):
				var lo:=float(row)/rows;var hi:=float(row+1)/rows
				var face_a:=va.lerp(ta,lo)+out3*0.025;var face_b:=vb.lerp(tb,lo)+out3*0.025
				var face_c:=vb.lerp(tb,hi)+out3*0.025;var face_d:=va.lerp(ta,hi)+out3*0.025
				var gap:=0.035
				var c1:=face_a.lerp(face_b,gap)+U*0.018;var c2:=face_b.lerp(face_a,gap)+U*0.018
				var c3:=face_c.lerp(face_d,gap)-U*0.018;var c4:=face_d.lerp(face_c,gap)-U*0.018
				facade.quad(c1,c2,c3,c4,Color("4d4b42").lightened(0.075*sin(j*2.12+row*3.1)),out3)
			var back_a:=dem.ground(p+outward*1.6,0.05) as Vector3
			var back_b:=dem.ground(q+outward*1.6,0.05) as Vector3
			facade.quad(ta,tb,back_b,back_a,Color("48453c"),U)
	# More readable sign and unbranded waste/recycling labels.
	var p2:=Vector2(-467.9,-211.2);var sign:=Vector3(p2.x,_gravel_height(p2)+2.1,p2.y)
	props.box(sign,Vector3.RIGHT*0.44,U*0.44,Vector3.BACK*0.052,WHITE)
	props.box(sign+Vector3.BACK*0.061,Vector3.RIGHT*0.39,U*0.39,Vector3.BACK*0.018,Color("236aa1"))
	var letter:=sign+Vector3.BACK*0.088
	props.beam(letter-U*0.25-Vector3.RIGHT*0.11,letter+U*0.25-Vector3.RIGHT*0.11,0.065,0.07,WHITE)
	props.beam(letter+U*0.25-Vector3.RIGHT*0.11,letter+U*0.25+Vector3.RIGHT*0.15,0.065,0.07,WHITE)
	props.beam(letter+U*0.25+Vector3.RIGHT*0.15,letter+U*0.02+Vector3.RIGHT*0.15,0.065,0.07,WHITE)
	props.beam(letter+U*0.02+Vector3.RIGHT*0.15,letter+U*0.02-Vector3.RIGHT*0.11,0.065,0.07,WHITE)
	for i:int in range(3):
		var q:=Vector2(-469.3-i*0.55,-214.8-i*1.5)
		var c:=Vector3(q.x,_gravel_height(q)+0.75,q.y)+Vector3.BACK*0.65
		props.box(c,Vector3.RIGHT*0.37,U*0.13,Vector3.BACK*0.03,Color("d9d4c3"))
		props.box(c+Vector3.BACK*0.038,Vector3.RIGHT*0.26,U*0.075,Vector3.BACK*0.02,[Color("557e62"),Color("b8a344"),Color("3c6b98")][i])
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
	var sign2:=Vector2(-467.9,-211.2);var sign:=Vector3(sign2.x,_gravel_height(sign2),sign2.y)
	props.beam(sign,sign+U*2.4,0.085,0.085,Color("84918f"))
	props.box(sign+U*2.1,Vector3.RIGHT*0.35,U*0.35,Vector3.BACK*0.055,Color("236aa1"))
	var p:=sign+U*2.1+Vector3.BACK*0.064
	props.beam(p-U*0.23-Vector3.RIGHT*0.10,p+U*0.23-Vector3.RIGHT*0.10,0.06,0.06,WHITE)
	props.beam(p+U*0.23-Vector3.RIGHT*0.10,p+U*0.23+Vector3.RIGHT*0.14,0.06,0.06,WHITE)
	props.beam(p+U*0.23+Vector3.RIGHT*0.14,p+U*0.02+Vector3.RIGHT*0.14,0.06,0.06,WHITE)
	props.beam(p+U*0.02+Vector3.RIGHT*0.14,p+U*0.02-Vector3.RIGHT*0.10,0.06,0.06,WHITE)
	for i:int in range(3):
		var q:=Vector2(-469.3-i*0.55,-214.8-i*1.5);var c:=Vector3(q.x,_gravel_height(q)+0.58,q.y)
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
