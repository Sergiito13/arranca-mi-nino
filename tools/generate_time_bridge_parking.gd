extends RefCounted
## Southern LP-1 approach and viewpoint lay-by, traced from licensed PNOA.
## Local projected metres, not a rescaled road or decorative non-colliding slab.
const Route = preload("res://tools/generate_time_map_route.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const U := Vector3.UP
const REGION := Rect2(350,65,112,135)
const ASPHALT := Color("3b4146")
const WHITE := Color("dcd9cf")
const STONE := Color("63594f")
const PAVERS := Color("838989")
const YELLOW := Color("b8963d")
var route: Route
var data: Dictionary
var axis := PackedVector3Array()
var asphalt: PackedVector2Array
var walk: PackedVector2Array
var surface := Meshes.new()
var paint := Meshes.new()
var furniture := Meshes.new()
var solid := Meshes.new()

static func plan_points(rows: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for row: Array in rows: result.append(Vector2(float(row[0]),float(row[1])))
	return result

func prepare(r: Route, dem: RefCounted, layout: Dictionary) -> void:
	route=r
	data=layout
	var trace:=plan_points(data.axis)
	trace[-1]=Route.plan(route.centres[0])
	# Sample the DEM, limit grade and anchor to the exact existing bridge deck.
	for i: int in range(trace.size()-1):
		var a:=trace[i];var b:=trace[i+1]
		var count:=maxi(1,ceili(a.distance_to(b)/1.0))
		for k: int in range(count):
			var q:=a.lerp(b,float(k)/count)
			axis.append(Vector3(q.x,dem.height(q),q.y))
	axis.append(route.centres[0])
	for repeat: int in range(4):
		var prev:=axis.duplicate()
		for i: int in range(1,axis.size()-1):
			axis[i].y=lerpf(prev[i].y,(prev[i-1].y+prev[i+1].y)*0.5,0.65)
	for i: int in range(axis.size()-2,-1,-1):
		var delta:=Route.plan(axis[i]).distance_to(Route.plan(axis[i+1]))*0.095
		axis[i].y=clampf(axis[i].y,axis[i+1].y-delta,axis[i+1].y+delta)
	var left:=plan_points(data.left_edge)
	left.append(Route.plan(route.edge(0,-1)))
	var right:=plan_points(data.right_edge)
	right.append(Route.plan(route.edge(0,1)))
	right.reverse()
	asphalt=left.duplicate()
	asphalt.append_array(right)
	walk=plan_points(data.sidewalk)
	print("Bridge parking: ",axis.size()," height samples, PNOA asphalt and paved promenade")

func exclusions() -> Array[PackedVector2Array]:
	return [asphalt,walk]

func distance_to_poly(p:Vector2,poly:PackedVector2Array)->float:
	if Geometry2D.is_point_in_polygon(p,poly):return 0.0
	var best:=INF
	for i:int in range(poly.size()):
		best=minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return best

func height(p:Vector2)->float:
	var best:=INF
	var y:=axis[-1].y
	for i:int in range(axis.size()-1):
		var a:=Route.plan(axis[i]);var b:=Route.plan(axis[i+1])
		var u:=clampf((p-a).dot(b-a)/a.distance_squared_to(b),0.0,1.0)
		var d:=p.distance_squared_to(a.lerp(b,u))
		if d<best:
			best=d
			y=lerpf(axis[i].y,axis[i+1].y,u)
	return y

func terrain_height(p:Vector2,h:float)->float:
	if not REGION.has_point(p):return h
	# Keep the existing bridge terrain/drop intact past its seam.
	var entry:=Route.plan(route.centres[0])
	var direction:=Route.plan(route.centres[1]-route.centres[0]).normalized()
	if (p-entry).dot(direction)>0.25:return h
	var d:=minf(distance_to_poly(p,asphalt),distance_to_poly(p,walk))
	if d>3.5:return h
	return lerpf(height(p)-0.25,h,smoothstep(0.15,3.5,d))

func open_access(p:Vector2)->bool:
	return REGION.has_point(p) and distance_to_poly(p,asphalt)<0.6

func at(p:Vector2,up:=0.0)->Vector3:
	return Vector3(p.x,height(p)+up,p.y)

func player_pose()->Transform3D:
	var p:=plan_points([data.spawn])[0]
	var aim:=plan_points([data.spawn_aim])[0]
	var d:=(aim-p).normalized()
	return Transform3D(Basis.looking_at(Vector3(d.x,0,d.y)),at(p,0.35))

func bake(output:Callable)->void:
	_tessellate(asphalt,ASPHALT)
	_tessellate(walk,PAVERS,0.09)
	_markings()
	_furniture()
	_priority_warning()
	output.call("BridgeParkingSurface",surface.mesh(),surface.vertices,"Roads","start_parking",0.0)
	output.call("BridgeParkingPaint",paint.mesh(),PackedVector3Array(),"Roads","flat",0.0)
	output.call("BridgeParkingFurniture",furniture.mesh(),solid.vertices,"Props","flat",0.0)

func _tessellate(poly:PackedVector2Array,tint:Color,up:=0.0)->void:
	var bb:=Rect2(poly[0],Vector2.ZERO)
	for p:Vector2 in poly:bb=bb.expand(p)
	for x:int in range(floori(bb.position.x),ceili(bb.end.x)):
		for z:int in range(floori(bb.position.y),ceili(bb.end.y)):
			var cell:=PackedVector2Array([Vector2(x,z),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)])
			for part:PackedVector2Array in Geometry2D.intersect_polygons(poly,cell):
				var ids:=Geometry2D.triangulate_polygon(part)
				for k:int in range(0,ids.size(),3):
					var a:=at(part[ids[k]],up);var b:=at(part[ids[k+1]],up);var c:=at(part[ids[k+2]],up)
					surface.triangle(a,b,c,tint,U)

func _stripe(a:Vector2,b:Vector2,width:=0.12,tint:=WHITE)->void:
	var side:=(b-a).normalized().orthogonal()*width*0.5
	if a.distance_squared_to(b)<0.0001:return
	var n:=maxi(1,ceili(a.distance_to(b)))
	for j:int in range(n):
		var p:=a.lerp(b,float(j)/n);var q:=a.lerp(b,float(j+1)/n)
		paint.quad(at(p-side,0.024),at(q-side,0.024),at(q+side,0.024),at(p+side,0.024),tint,U)

func _line(points:PackedVector2Array,dashed:=false,offset:=0.0,tint:=WHITE)->void:
	var distance:=0.0
	for i:int in range(points.size()-1):
		var side:=(points[i+1]-points[i]).normalized().orthogonal()*offset
		var a:=points[i]+side;var b:=points[i+1]+side
		var count:=maxi(1,ceili(a.distance_to(b)/0.5))
		for j:int in range(count):
			var p:=a.lerp(b,float(j)/count);var q:=a.lerp(b,float(j+1)/count)
			if not dashed or fmod(distance,5.0)<2.1:_stripe(p,q,0.12,tint)
			distance+=p.distance_to(q)

func _markings()->void:
	var centre:=plan_points(data.center_double)
	_line(centre,false,-0.16,WHITE);_line(centre,false,0.16,YELLOW)
	var single:=plan_points(data.center_single)
	single[-1]=Route.plan(route.centres[0])
	_line(single)
	_line(plan_points(data.right_dashes),false,0.0,YELLOW)
	_line(plan_points(data.aisle_dashes),true)
	var edge:=plan_points(data.right_edge)
	var transition:=edge[-2]
	_line(edge.slice(0,edge.size()-1),false,0.14,YELLOW)
	_line(PackedVector2Array([transition,edge[-1],Route.plan(route.edge(0,1))]),false,0.14,WHITE)
	for stall:Array in data.parking_stalls:
		var ends:=plan_points(stall)
		_stripe(ends[0],ends[1],0.13)
	# Straight directional arrows and photographed parking markings.
	for p:Vector2 in plan_points([data.aisle_dashes[3],data.aisle_dashes[4]]):
		var forward:=Vector2(-0.68,0.73)
		var tip:=p+forward*1.1
		_stripe(p-forward*0.8,tip,0.21)
		_stripe(tip,tip-forward*0.5+forward.orthogonal()*0.43,0.18)
		_stripe(tip,tip-forward*0.5-forward.orthogonal()*0.43,0.18)

func _furniture()->void:
	# The basalt pillars and diagonal green rail follow the valley-side
	# promenade edge, away from the manoeuvring area.
	var outer:=PackedVector2Array()
	for i:int in range(walk.size()-1,14,-1):outer.append(walk[i])
	if outer.size()>1:
		for i:int in range(outer.size()-1):
			var a:=outer[i];var b:=outer[i+1]
			var count:=maxi(1,ceili(a.distance_to(b)/3.2))
			for j:int in range(count):
				var p:=at(a.lerp(b,float(j)/count),0.09)
				var q:=at(a.lerp(b,float(j+1)/count),0.09)
				for builder:Meshes in [furniture,solid]:
					builder.box(p+U*0.52,Vector3.RIGHT*0.23,U*0.52,Vector3.BACK*0.23,STONE)
				furniture.beam(p+U*0.22,q+U*0.22,0.27,0.27,STONE)
				furniture.beam(p+U*0.85,q+U*0.85,0.08,0.08,Color("748064"))
				for k:int in range(5):
					var from:=p.lerp(q,float(k)/5.0)+U*0.28
					var to:=p.lerp(q,float(k+1)/5.0)+U*0.81
					furniture.beam(from,to,0.055,0.055,Color("748064"))
				solid.beam(p+U*0.43,q+U*0.43,0.18,0.90,STONE)
	for p:Vector2 in plan_points(data.palms):
		var base:=at(p,0.09)
		furniture.frustum(base,0.25,0.16,2.1,9,Color("947451"))
		for k:int in range(6):
			furniture.frustum(base+U*(0.15+0.29*k),0.25-0.01*k,0.27-0.01*k,0.09,9,Color("766044"))
		solid.beam(base,base+U*2.1,0.38,0.38,STONE)
		var crown:=base+U*2.1
		for j:int in range(19):
			var angle:=j*2.4
			var d:=Vector3(cos(angle),0,sin(angle))
			var lateral:=U.cross(d)
			var mid:=crown+d*(0.65+0.025*j)+U*(0.30+0.022*j)
			var tip:=crown+d*(1.55+0.03*(j%3))+U*(-0.55+0.045*j)
			var tone:=Color("768333").lerp(Color("4c873d"),float(j)/18.0)
			furniture.beam(crown,mid,0.055,0.055,tone)
			furniture.beam(mid,tip,0.035,0.035,tone)
			for k:int in range(7):
				var t:=float(k)/7.0
				var a:=crown.lerp(mid,t)
				var b:=mid.lerp(tip,t)
				var width:=sin(PI*(t+0.10))*0.29
				for sign_dir:float in [-1,1]:
					furniture.triangle(a,a.lerp(mid,0.19)+lateral*sign_dir*width-U*0.13,a.lerp(mid,0.27),tone,U)
					furniture.triangle(b,b.lerp(tip,0.24)+lateral*sign_dir*width*0.78-U*0.16,b.lerp(tip,0.32),tone.lightened(0.06),U)

	for p:Vector2 in plan_points(data.benches):
		var a:=at(p,0.09)
		for side:float in [-0.62,0.62]:
			furniture.box(a+Vector3.RIGHT*side+U*0.25,Vector3.RIGHT*0.05,U*0.25,Vector3.BACK*0.22,STONE)
		for builder:Meshes in [furniture,solid]:
			builder.box(a+U*0.53,Vector3.RIGHT*0.86,U*0.055,Vector3.BACK*0.22,Color("91694b"))
		furniture.box(a+U*0.78+Vector3.BACK*0.19,Vector3.RIGHT*0.86,U*0.19,Vector3.BACK*0.052,Color("91694b"))



func route_path()->Path3D:
	var path:=Path3D.new()
	path.name="lp1_approach"
	var curve:=Curve3D.new()
	curve.bake_interval=1.0
	for point:Vector3 in axis:curve.add_point(point)
	path.curve=curve
	return path

# A301/302: priority over a perpendicular minor road entering from the left.
func _priority_warning()->void:
	var p:=Vector2(440.9,79.8)
	var base:=at(p)
	var face:=Vector3(0.52,0,0.85).normalized()
	var right:=face.cross(U)
	furniture.beam(base,base+U*2.0,0.065,0.065,Color("858b8e"))
	var c:=base+U*2.02+face*0.04
	for radius:float in [0.48,0.382]:
		var z:=face*(0.012 if radius<0.4 else 0.0)
		var col:=WHITE if radius<0.4 else Color("b72325")
		furniture.triangle(c+U*radius+z,c-right*radius*0.93-U*radius*0.60+z,c+right*radius*0.93-U*radius*0.60+z,col,face)
	var front:=c+face*0.025
	var ink:=Color("232728")
	furniture.quad(front-right*0.046-U*0.20,front+right*0.046-U*0.20,front+right*0.046+U*0.16,front-right*0.046+U*0.16,ink,face)
	furniture.triangle(front+U*0.23,front-right*0.105+U*0.09,front+right*0.105+U*0.09,ink,face)
	furniture.quad(front-right*0.17-U*0.025,front-U*0.025,front+U*0.045,front-right*0.17+U*0.045,ink,face)
