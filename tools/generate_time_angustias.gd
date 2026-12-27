extends RefCounted
## Local PNOA-digitised LP-1 / LP-120 intersection and Las Angustias.
## The existing principal route supplies the deck/road heights at both seams.
const Route=preload("res://tools/generate_time_map_route.gd")
const Meshes=preload("res://tools/generate_time_map_mesh.gd")
const Parking=preload("res://tools/generate_time_bridge_parking.gd")
const RoadMarkings=preload("res://tools/generate_angustias_markings.gd")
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
var sign_mesh:=Meshes.new()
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
	_walls_and_fence()
	_church()
	_plants()
	output.call("AngustiasPavement",pavement.mesh(),pavement.vertices,"Roads","angustias",0.0)
	output.call("AngustiasSigns",sign_mesh.mesh(),PackedVector3Array(),"Props","angustias_sign",0.0)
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
		label.shaded=false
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

func road_material()->ShaderMaterial:
	var maker:=RoadMarkings.new()
	maker.prepare(data,road,plaza)
	var mask:=maker.generate(Route.plan(route.centres[start_index]),Route.plan(route.centres[end_index]))
	var material:=ShaderMaterial.new()
	material.shader=preload("res://game/world/subida_al_time/angustias_surface.gdshader")
	material.set_shader_parameter("marking_mask",mask)
	return material

func sign_material()->StandardMaterial3D:
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.disable_fog=true
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	return material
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
	# A319 and B91 show two white route boards at the initial junction.
	_direction_sign(Vector2(398.4,19.5),Vector2(0.52,0.85),"SANTA CRUZ\nDE LA PALMA",false)
	_direction_sign(Vector2(398.8,24.0),Vector2(-0.56,-0.83),"LP-120\nLAS ANGUSTIAS\nPTO. TAZACORTE",true)

func _stop_sign(p:Vector2,face2:Vector2,name:String)->void:
	var base:=at(p)
	var f:=Vector3(face2.x,0,face2.y).normalized()
	var r:=f.cross(U)
	furniture.beam(base,base+U*2.14,0.075,0.075,Color("929c9d"))
	var c:=base+U*2.14+f*0.075
	for i:int in range(8):
		var a:=r*cos((i+0.5)*TAU/8)+U*sin((i+0.5)*TAU/8)
		var b:=r*cos((i+1.5)*TAU/8)+U*sin((i+1.5)*TAU/8)
		sign_mesh.triangle(c,c+a*0.41,c+b*0.41,WHITE,f)
		sign_mesh.triangle(c+f*0.012,c+a*0.37+f*0.012,c+b*0.37+f*0.012,Color("ac201e"),f)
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

func _direction_sign(p:Vector2,face2:Vector2,caption:String,left:bool)->void:
	# Approximate post position from photo/orthophoto, outside running asphalt.
	if Geometry2D.is_point_in_polygon(p,road):return
	var f:=Vector3(face2.x,0,face2.y).normalized()
	var r:=U.cross(f)
	var base:=at(p)
	var c:=base+U*1.72
	for dx:float in [-0.62,0.62]:
		sign_mesh.beam(base+r*dx,base+r*dx+U*1.80,0.065,0.065,Color("858b8e"))
	var direction:float=-1.0 if left else 1.0
	var shape:=[Vector2(-0.91,-0.34),Vector2(0.64,-0.34),Vector2(0.98,0.0),Vector2(0.64,0.34),Vector2(-0.91,0.34)]
	for scale_factor:float in [1.0,0.92]:
		var points:=PackedVector3Array()
		for v:Vector2 in shape:points.append(c+r*v.x*direction*scale_factor+U*v.y*scale_factor+f*(0.012 if scale_factor<1.0 else 0.0))
		for i:int in range(1,points.size()-1):sign_mesh.triangle(points[0],points[i],points[i+1],Color("f1f0e9") if scale_factor<1.0 else Color("262a2c"),f)
	var letters:=TextMesh.new()
	letters.font=ThemeDB.fallback_font
	letters.text=caption
	letters.font_size=42
	letters.pixel_size=0.0030
	letters.depth=0.005
	var arrays:=letters.get_mesh_arrays()
	var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var text_center:=c+f*0.025-r*direction*0.095
	for i:int in range(0,ids.size(),3):
		var tri:=PackedVector3Array()
		for j:int in range(3):
			var v:=positions[ids[i+j]]
			tri.append(text_center+r*v.x+U*v.y+f*v.z)
		sign_mesh.triangle(tri[0],tri[1],tri[2],Color("292c2d"),f)
