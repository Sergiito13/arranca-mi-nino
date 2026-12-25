extends RefCounted
## Local PNOA-digitised LP-1 / LP-120 intersection and Las Angustias.
## The existing principal route supplies the deck/road heights at both seams.
const Route=preload("res://tools/generate_time_map_route.gd")
const Meshes=preload("res://tools/generate_time_map_mesh.gd")
const Parking=preload("res://tools/generate_time_bridge_parking.gd")
const U:=Vector3.UP
const REGION:=Rect2(180,-5,250,155)
const WHITE:=Color("f6f1dc")
const ASPHALT:=Color("555961")
const STONE:=Color("645b50")
const GREEN:=Color("4b6853")
var route:Route
var data:Dictionary
var road:PackedVector2Array
var gravel:PackedVector2Array
var plaza:PackedVector2Array
var footprint:PackedVector2Array
var axis:=PackedVector3Array()
var start_index:int
var end_index:int
var plaza_base:float
var pavement:=Meshes.new()
var paint:=Meshes.new()
var masonry:=Meshes.new()
var furniture:=Meshes.new()
var solid:=Meshes.new()
var church:=Meshes.new()
var details:=Meshes.new()
var signs:Array[Dictionary]=[]

func pts(rows:Array)->PackedVector2Array:return Parking.plan_points(rows)

func prepare(r:Route,dem:RefCounted,layout:Dictionary,houses:Array)->void:
	route=r
	data=layout
	start_index=route.index(data.cut_start_m)
	end_index=route.index(data.cut_end_m)
	road=PackedVector2Array([Route.plan(route.edge(start_index,-1))])
	road.append_array(pts(data.south_west_edge))
	road.append_array(pts(data.branch_north_edge))
	road.append(Route.plan(route.edge(end_index,-1)))
	road.append(Route.plan(route.edge(end_index,1)))
	road.append_array(pts(data.north_east_edge))
	road.append(Route.plan(route.edge(start_index,1)))
	gravel=pts(data.gravel)
	# Include the surveyed gate mouth only; no artificial alternate access.
	var merged:=Geometry2D.merge_polygons(gravel,pts(data.gate))
	if merged.size()==1:gravel=merged[0]
	plaza=pts(data.plaza)
	for house:Dictionary in houses:
		if int(house.osm_id)==int(data.church_osm_id):footprint=Meshes.polygon(house.footprint_m)
	# The branch trace is digitised from the orthophoto on the OSM alignment.
	var trace:=pts(data.branch_axis)
	for i:int in range(trace.size()-1):
		var a:=trace[i];var b:=trace[i+1]
		var n:=maxi(1,ceili(a.distance_to(b)/1.5))
		for j:int in range(n):
			var q:=a.lerp(b,float(j)/n)
			axis.append(Vector3(q.x,dem.height(q),q.y))
	var join:=trace[-1]
	axis.append(Vector3(join.x,main_height(join),join.y))
	for repeat:int in range(5):
		var prior:=axis.duplicate()
		for i:int in range(1,axis.size()-1):
			axis[i].y=lerpf(prior[i].y,(prior[i-1].y+prior[i+1].y)*0.5,0.65)
	for i:int in range(axis.size()-2,-1,-1):
		var delta:=Route.plan(axis[i]).distance_to(Route.plan(axis[i+1]))*0.095
		axis[i].y=clampf(axis[i].y,axis[i+1].y-delta,axis[i+1].y+delta)
	var join_y:=axis[-1].y
	var distance_from_join:=0.0
	for i:int in range(axis.size()-2,-1,-1):
		distance_from_join+=Route.plan(axis[i]).distance_to(Route.plan(axis[i+1]))
		axis[i].y=lerpf(join_y-distance_from_join*0.055,axis[i].y,smoothstep(18.0,56.0,distance_from_join))
	plaza_base=height(Vector2(245.0,97.5))+0.26
	print("Angustias junction seams: ",route.stations[start_index]," / ",route.stations[end_index]," branch samples ",axis.size())

func exclusions()->Array[PackedVector2Array]:return [road,gravel,plaza,footprint]

func distance(p:Vector2,poly:PackedVector2Array)->float:
	if Geometry2D.is_point_in_polygon(p,poly):return 0.0
	var best:=INF
	for i:int in range(poly.size()):
		best=minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return best

func main_hit(p:Vector2)->Vector3:
	var best:=INF
	var y:=route.centres[start_index].y
	var station:=route.stations[start_index]
	for i:int in range(start_index,end_index):
		var a:=Route.plan(route.centres[i]);var b:=Route.plan(route.centres[i+1])
		var u:=clampf((p-a).dot(b-a)/a.distance_squared_to(b),0.0,1.0)
		var d:=p.distance_squared_to(a.lerp(b,u))
		if d<best:
			best=d
			y=lerpf(route.centres[i].y,route.centres[i+1].y,u)
			station=lerpf(route.stations[i],route.stations[i+1],u)
	return Vector3(sqrt(best),y,station)

func main_height(p:Vector2)->float:return main_hit(p).y
func height(p:Vector2)->float:
	var best:=INF
	var y:=axis[0].y
	for i:int in range(axis.size()-1):
		var a:=Route.plan(axis[i]);var b:=Route.plan(axis[i+1])
		var u:=clampf((p-a).dot(b-a)/a.distance_squared_to(b),0.0,1.0)
		var d:=p.distance_squared_to(a.lerp(b,u))
		if d<best:best=d;y=lerpf(axis[i].y,axis[i+1].y,u)
	var hit:=main_hit(p)
	# Exact lane heights at the original centreline, then a broad blend
	# across the turning area. No abrupt nearest-bucket or grade boundary.
	return lerpf(hit.y,y,smoothstep(3.9,28.0,hit.x))
func plaza_height(p:Vector2)->float:return plaza_base+clampf((p.x-245.0)*0.008,-0.45,0.45)
func gravel_height(p:Vector2)->float:
	var d:=distance(p,road)
	return height(p)-0.02+minf(d*0.014,0.48)

func terrain_height(p:Vector2,h:float)->float:
	if not REGION.has_point(p):return h
	var dr:=distance(p,road)
	var dg:=distance(p,gravel)
	var dp:=distance(p,plaza)
	if dr<3.0:h=lerpf(height(p)-0.24,h,smoothstep(0.1,3.0,dr))
	if dg<2.8 and dr>0.15:h=lerpf(gravel_height(p)-0.22,h,smoothstep(0.1,2.8,dg))
	if dp<2.5 and dr>0.15:h=lerpf(plaza_height(p)-0.25,h,smoothstep(0.1,2.5,dp))
	return h

func open_access(p:Vector2)->bool:
	return REGION.has_point(p) and distance(p,road)<0.65

func path()->Path3D:
	var result:=Path3D.new()
	var curve:=Curve3D.new()
	curve.bake_interval=1.0
	for p:Vector3 in axis:curve.add_point(p)
	result.curve=curve
	return result

func at(p:Vector2,up:=0.0)->Vector3:return Vector3(p.x,height(p)+up,p.y)
func on(p:Vector2,h:Callable,up:=0.0)->Vector3:return Vector3(p.x,h.call(p)+up,p.y)

func bake(output:Callable,parent:Node3D)->void:
	_tessellate(road,height,ASPHALT)
	_tessellate(gravel,gravel_height,Color("998c73"))
	_tessellate(plaza,plaza_height,Color("aaa89c"))
	_markings()
	_walls_and_fence()
	_church()
	_plants()
	output.call("AngustiasPavement",pavement.mesh(),pavement.vertices,"Roads","flat",0.0)
	output.call("AngustiasPaint",paint.mesh(),PackedVector3Array(),"Roads","flat",0.0)
	output.call("AngustiasWalls",masonry.mesh(),masonry.vertices,"Props","masonry",0.0)
	output.call("AngustiasFurniture",furniture.mesh(),solid.vertices,"Props","flat",0.0)
	output.call("AngustiasChurch",church.mesh(),church.vertices,"Buildings","flat",0.0)
	output.call("AngustiasChurchDetail",details.mesh(),PackedVector3Array(),"Buildings","flat",0.0)
	for item:Dictionary in signs:
		var label:=Label3D.new()
		label.name=item.name
		label.text=item.text
		label.font_size=42
		label.pixel_size=item.get("pixel_size",0.0055)
		label.double_sided=false
		label.outline_size=0
		label.modulate=item.get("color",WHITE)
		label.position=item.position
		label.basis=Basis.looking_at(-item.face,U)
		label.shaded=true
		parent.add_child(label);label.owner=parent.owner

func _tessellate(poly:PackedVector2Array,h:Callable,tint:Color)->void:
	var bb:=Rect2(poly[0],Vector2.ZERO)
	for p:Vector2 in poly:bb=bb.expand(p)
	for x:int in range(floori(bb.position.x),ceili(bb.end.x)):
		for z:int in range(floori(bb.position.y),ceili(bb.end.y)):
			var cell:=PackedVector2Array([Vector2(x,z),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)])
			for part:PackedVector2Array in Geometry2D.intersect_polygons(poly,cell):
				var ids:=Geometry2D.triangulate_polygon(part)
				for k:int in range(0,ids.size(),3):
					var a:=on(part[ids[k]],h);var b:=on(part[ids[k+1]],h);var c:=on(part[ids[k+2]],h)
					var col:=tint.lightened(0.009*sin(x*3.1+z*2.7))
					if poly==gravel:
						var mix_factor:=clampf(0.40+0.32*sin(x*0.38+z*0.21)+0.23*sin(z*0.43-x*0.17),0.0,1.0)
						col=Color("8f8878").lerp(Color("ac9b78"),mix_factor)
					pavement.triangle(a,b,c,col,U)

func stripe(a:Vector2,b:Vector2,width:=0.13,edge_mark:=false)->void:
	var side:=(b-a).normalized().orthogonal()*width*0.5
	if a.distance_squared_to(b)<0.0001:return
	var n:=maxi(1,ceili(a.distance_to(b)))
	for j:int in range(n):
		var p:=a.lerp(b,float(j)/n);var q:=a.lerp(b,float(j+1)/n)
		# Only render on the digitised road; clip ends at the physical boundary.
		if not Geometry2D.is_point_in_polygon((p+q)*0.5,road):continue
		if edge_mark and Geometry2D.is_point_in_polygon((p+q)*0.5,pts(data.gate)) and j%2==1:continue
		paint.quad(at(p-side,0.025),at(q-side,0.025),at(q+side,0.025),at(p+side,0.025),WHITE,U)

func line(points:PackedVector2Array,dashed:=false,width:=0.13)->void:
	var d:=0.0
	for i:int in range(points.size()-1):
		var a:=points[i];var b:=points[i+1]
		var n:=maxi(1,ceili(a.distance_to(b)/0.4))
		for j:int in range(n):
			var p:=a.lerp(b,float(j)/n);var q:=a.lerp(b,float(j+1)/n)
			if not dashed or fmod(d,5.0)<2.2:stripe(p,q,width)
			d+=p.distance_to(q)

func outline(poly:PackedVector2Array)->void:
	for i:int in range(poly.size()):stripe(poly[i],poly[(i+1)%poly.size()],0.16)

func arrow(p:Vector2,dir:Vector2)->void:
	var f:=dir.normalized()
	stripe(p-f*1.35,p+f*1.05,0.18)
	paint.triangle(at(p+f*1.45,0.025),at(p+f*0.45+f.orthogonal()*0.43,0.025),at(p+f*0.45-f.orthogonal()*0.43,0.025),WHITE,U)

func stop_text(center:Vector2,forward:Vector2)->void:
	var f:=forward.normalized();var right:=f.orthogonal()
	var letters:=["ba96785210","9ab a741","0369ab85210","0369ab876"]
	# Monoline road stencil, 0.65 m wide by 1.15 m tall per letter.
	for i:int in range(4):
		var origin:=center+right*((i-1.5)*0.73)-f*0.57
		for stroke:String in letters[i].split(" "):
			var previous:=Vector2(INF,INF)
			for letter:String in stroke:
				var k:="0123456789ab".find(letter)
				if k<0:continue
				var p:=origin+right*((k%3)*0.22-0.22)+f*(floorf(k/3.0)*0.36)
				if is_finite(previous.x):stripe(previous,p,0.11)
				previous=p

func _markings()->void:
	# Edge paint lies just inside the traced kerbs. Intersection central
	# markings are explicit instead of the generic principal-road shader.
	for i:int in range(road.size()-1):
		if i in [data.south_west_edge.size(),data.south_west_edge.size()+data.branch_north_edge.size()+1]:continue
		var a:=road[i];var b:=road[i+1];var v:=(b-a).normalized().orthogonal()*0.13
		if not Geometry2D.is_point_in_polygon((a+b)*0.5+v,road):v=-v
		stripe(a+v,b+v,0.13,true)
	line(pts(data.branch_dashes),true)
	line(pts(data.main_center),false)
	line(pts(data.main_merge),true)
	outline(pts(data.island))
	for h:Array in data.hatch_lines:line(pts(h),false,0.30)
	for h:Array in data.yield_markings:outline(pts(h))
	var stop:=pts(data.stop_line)
	stripe(stop[0],stop[1],0.30)
	var dir:=Vector2(0.70,-0.70)
	stop_text((stop[0]+stop[1])*0.5-dir*1.3,dir)
	for p:Vector2 in [Vector2(398.7,46.6),Vector2(383.0,41.5),Vector2(391.3,22.0)]:arrow(p,Vector2(-0.75,-0.66))
	arrow(Vector2(366.0,44.2),Vector2(-0.7,0.7))
	# Pavement joints on the church plaza, to match the observed square grid.
	var box:=Rect2(plaza[0],Vector2.ZERO)
	for p:Vector2 in plaza:box=box.expand(p)
	for x:int in range(ceili(box.position.x/3)*3,ceili(box.end.x),3):
		for z:int in range(floori(box.position.y),ceili(box.end.y)):
			var p:=Vector2(x,z);var q:=p+Vector2.DOWN
			if Geometry2D.is_point_in_polygon(p,plaza) and Geometry2D.is_point_in_polygon(q,plaza):
				paint.quad(on(p-Vector2.RIGHT*0.035,plaza_height,0.018),on(q-Vector2.RIGHT*0.035,plaza_height,0.018),on(q+Vector2.RIGHT*0.035,plaza_height,0.018),on(p+Vector2.RIGHT*0.035,plaza_height,0.018),Color("c9c4b1"),U)
	for z:int in range(ceili(box.position.y/3)*3,ceili(box.end.y),3):
		for x:int in range(floori(box.position.x),ceili(box.end.x)):
			var p:=Vector2(x,z);var q:=p+Vector2.RIGHT
			if Geometry2D.is_point_in_polygon(p,plaza) and Geometry2D.is_point_in_polygon(q,plaza):
				paint.quad(on(p-Vector2.DOWN*0.035,plaza_height,0.018),on(q-Vector2.DOWN*0.035,plaza_height,0.018),on(q+Vector2.DOWN*0.035,plaza_height,0.018),on(p+Vector2.DOWN*0.035,plaza_height,0.018),Color("c9c4b1"),U)

func _walls_and_fence()->void:
	for edge:PackedVector2Array in [PackedVector2Array([road[0],road[1],road[2]]),PackedVector2Array([road[-1],road[-2],road[-3]])]:
		for i:int in range(edge.size()-1):
			var a:=edge[i];var b:=edge[i+1]
			var out:=(b-a).normalized().orthogonal()*0.32
			if Geometry2D.is_point_in_polygon((a+b)*0.5+out,road):out=-out
			var n:=maxi(1,ceili(a.distance_to(b)/2.0))
			for j:int in range(n):
				var p:=at(a.lerp(b,float(j)/n)+out)
				var q:=at(a.lerp(b,float(j+1)/n)+out)
				furniture.beam(p+U*0.60,q+U*0.60,0.18,0.27,Color("abb2b2"))
				furniture.beam(p,p+U*0.75,0.09,0.1,Color("7c8b91"))
				solid.beam(p+U*0.4,q+U*0.4,0.18,0.82,Color("abb2b2"))
	var wall:=pts(data.retaining_wall)
	for i:int in range(wall.size()-1):
		var a:=wall[i];var b:=wall[i+1]
		var out:=(b-a).normalized().orthogonal()*0.42
		if Geometry2D.is_point_in_polygon((a+b)*0.5+out,road):out=-out
		var steps:=maxi(1,ceili(a.distance_to(b)/2.0))
		for j:int in range(steps):
			var p:=at(a.lerp(b,float(j)/steps)+out)-U*0.12
			var q:=at(a.lerp(b,float(j+1)/steps)+out)-U*0.12
			masonry.beam(p+U*1.25,q+U*1.25,0.48,2.7,STONE)
			furniture.beam(p+U*2.67,q+U*2.67,0.52,0.09,Color("847767"))
	for part:Array in data.fence_parts:
		var f:=pts(part)
		for i:int in range(f.size()-1):
			var a:=f[i];var b:=f[i+1]
			var n:=maxi(1,ceili(a.distance_to(b)/2.5))
			for j:int in range(n):
				var p:=on(a.lerp(b,float(j)/n),gravel_height);var q:=on(a.lerp(b,float(j+1)/n),gravel_height)
				masonry.beam(p+U*0.17,q+U*0.17,0.28,0.34,STONE)
				furniture.beam(p+U*0.34,p+U*1.95,0.08,0.08,GREEN)
				for k:int in range(5):
					var x:=p.lerp(q,float(k)/5.0)
					furniture.beam(x+U*0.35,x+U*1.85,0.021,0.021,GREEN)
				for y:float in [0.35,0.85,1.35,1.85]:furniture.beam(p+U*y,q+U*y,0.033,0.033,GREEN)
				solid.fence(p+U*0.3,q+U*0.3,1.6,GREEN)
	_stop_sign(Vector2(float(data.lot_stop[0])+2.2,float(data.lot_stop[1])+0.5),Vector2(-0.6,-0.8),"LotStop")
	# Mapped STOP location: post shifted out of the running lane to the island edge.
	_stop_sign(Vector2(float(data.osm_stop[0])+2.1,float(data.osm_stop[1])+3.4),Vector2(-0.72,0.69),"JunctionStop")

func _stop_sign(p:Vector2,face2:Vector2,name:String)->void:
	var base:=at(p)
	var f:=Vector3(face2.x,0,face2.y).normalized()
	var r:=f.cross(U)
	furniture.beam(base,base+U*2.14,0.075,0.075,Color("929c9d"))
	var c:=base+U*2.14+f*0.075
	for i:int in range(8):
		var a:=r*cos((i+0.5)*TAU/8)+U*sin((i+0.5)*TAU/8)
		var b:=r*cos((i+1.5)*TAU/8)+U*sin((i+1.5)*TAU/8)
		furniture.triangle(c,c+a*0.41,c+b*0.41,WHITE,f)
		furniture.triangle(c+f*0.012,c+a*0.37+f*0.012,c+b*0.37+f*0.012,Color("ac201e"),f)
	signs.append({"name":name,"text":"STOP","face":f,"position":c+f*0.025})

func _church()->void:
	var base:=plaza_height((footprint[0]+footprint[2])*0.5)
	var plaster:=Color("f0e9d8")
	var roof:=Color("a75f43")
	var corners:=PackedVector3Array()
	for p:Vector2 in footprint:corners.append(Vector3(p.x,base,p.y))
	var h:=5.6
	for i:int in range(corners.size()):
		var a:=corners[i];var b:=corners[(i+1)%corners.size()]
		church.quad(a-U*0.8,b-U*0.8,b+U*h,a+U*h,plaster,(b-a).cross(U))
		details.beam(a+U*h*0.5,b+U*h*0.5,0.09,0.11,plaster)
		details.box(a+U*h*0.5,Vector3.RIGHT*0.25,U*h*0.5,Vector3.BACK*0.25,STONE)
	var a:=corners[0];var b:=corners[1];var c:=corners[2];var d:=corners[3]
	var ridge_a:=(a+b)*0.5+U*(h+1.85)
	var ridge_b:=(c+d)*0.5+U*(h+1.85)
	church.quad(a+U*h,ridge_a,ridge_b,d+U*h,roof,U)
	church.quad(b+U*h,c+U*h,ridge_b,ridge_a,roof.lightened(0.06),U)
	church.triangle(a+U*h,b+U*h,ridge_a,plaster,ridge_a-ridge_b)
	church.triangle(c+U*h,d+U*h,ridge_b,plaster,ridge_b-ridge_a)
	details.beam(ridge_a,ridge_b,0.19,0.18,roof.darkened(0.08))
	var forward:=(ridge_a-ridge_b).normalized()
	var across:=(b-a).normalized()
	var front:=(a+b)*0.5
	# White façade, dark volcanic voussoirs, timber entrance and hornacinas.
	var door:=front+forward*0.065
	details.box(door+U*1.32,across*0.92,U*1.32,forward*0.07,STONE)
	details.box(door+U*1.25+forward*0.09,across*0.72,U*1.25,forward*0.07,Color("60422e"))
	for k:int in range(8):
		var t:=PI*k/8
		var q:=door+U*2.42+across*cos(t)*0.72+U*sin(t)*0.72
		var r:=door+U*2.42+across*cos(t+PI/8)*0.72+U*sin(t+PI/8)*0.72
		details.beam(q+forward*0.14,r+forward*0.14,0.27,0.24,STONE)
	for j:int in range(3):
		var n:=door+across*(j-1)*0.76+U*(4.05 if j==1 else 3.78)+forward*0.14
		details.box(n,across*0.26,U*0.39,forward*0.075,STONE)
		details.box(n+forward*0.09,across*0.18,U*0.28,forward*0.038,Color("b8a78d"))
	var tower:=a+forward*0.05-across*0.42
	church.box(tower+U*3.7,across*1.43,U*3.7,forward*1.43,plaster)
	for dx:float in [-1,1]:
		for dz:float in [-1,1]:
			details.box(tower+across*dx*1.32+forward*dz*1.32+U*3.7,across*0.18,U*3.7,forward*0.18,STONE)
	var bell:=tower+U*6.45+forward*1.455
	details.box(bell,across*0.58,U*0.65,forward*0.03,Color("343632"))
	details.frustum(bell+forward*0.03-U*0.38,0.22,0.14,0.47,8,Color("8f7750"))
	church.frustum(tower+U*7.4,1.52,0.18,1.8,4,roof,PI/4)
	details.beam(tower+U*9.15,tower+U*9.77,0.07,0.07,STONE)
	details.beam(tower+U*9.55-across*0.24,tower+U*9.55+across*0.24,0.07,0.07,STONE)

func _plants()->void:
	for p:Vector2 in pts(data.palms):
		var base:=on(p,plaza_height if Geometry2D.is_point_in_polygon(p,plaza) else gravel_height)
		furniture.frustum(base,0.28,0.17,2.6,8,Color("967451"))
		solid.beam(base,base+U*2.5,0.36,0.36,STONE)
		for j:int in range(17):
			var d:=Vector3(cos(j*2.4),0,sin(j*2.4))
			var c:=base+U*2.6;var mid:=c+d*1.0+U*0.55;var end:=c+d*1.9-U*0.45
			var side:=U.cross(d)*0.28
			furniture.quad(c,mid-side,end,mid+side,Color("66843e").lightened(float(j%3)*0.05),U)
	for p:Vector2 in pts(data.plaza_trees):
		var base:=on(p,plaza_height)
		furniture.frustum(base,0.35,0.24,3.8,7,Color("796346"))
		solid.beam(base,base+U*3.2,0.65,0.65,STONE)
		for j:int in range(7):
			var a:=j*TAU/7
			var c:=base+U*(3.25+0.3*(j%3))+Vector3(cos(a),0,sin(a))*1.6
			var color:=Color("3c6b41").lightened(float(j%3)*0.07)
			furniture.frustum(c,1.35,2.1,0.8,8,color)
			furniture.frustum(c+U*0.8,2.1,0.25,1.9,8,color.lightened(0.08))
