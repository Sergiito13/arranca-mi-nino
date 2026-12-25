extends RefCounted
## Swept road surfaces clipped to already emitted roads. Paint is evaluated
## in local metres on the asphalt, including the transition to parking bays.
const Network=preload("res://tools/generate_time_port_network.gd")
const Builder=preload("res://tools/generate_time_map_mesh.gd")
const U:=Vector3.UP
const CREAM:=Color("e6ddc9")
const METAL:=Color("7e9a9d")
const BLUE:=Color("2879a0")
var net:Network
var emit:Callable
var built:Array[Network.Strip]=[]
var surfaces:=Builder.new()
var fixtures:=Builder.new()
var solids:=Builder.new()
var walls:=Builder.new()
var curb:=Builder.new()
var supports:=Builder.new()
var uv:=PackedVector2Array()
var uv2:=PackedVector2Array()
var street_id:=0
var faces:=0

func bake(network:Network,output:Callable)->void:
	net=network
	emit=output
	# The roundabout has a genuine hole. Clip approaching arms to its
	# outside ring to leave the central refuge free of asphalt.
	street(net.circle)
	for line:Network.Strip in net.lines:
		if line!=net.circle:
			street(line)
	for span:Vector2 in net.bridges:
		bridge(span)
	furniture()
	flush_props(9999)
	print("Puerto roads: ",net.lines.size()," ribbons, ",faces," triangles, ",street_id," visual sections")

func street(line:Network.Strip)->void:
	var cuts:Array[Dictionary]=[]
	for other:Network.Strip in built:
		if not line.bounds.intersects(other.bounds):
			continue
		var outline:=other.outline
		if other.loop:
			# Circle is counter-clockwise on the physical XZ plane.
			var hull:=Geometry2D.convex_hull(outline)
			hull.resize(hull.size()-1)
			outline=hull
		cuts.append({"line":other,"poly":outline})
	for i:int in range(line.points.size()-1):
		var a:=line.edge(i,-1)
		var b:=line.edge(i,1)
		var c:=line.edge(i+1,1)
		var d:=line.edge(i+1,-1)
		var p:=PackedVector2Array([Network.plan(a),Network.plan(b),Network.plan(c),Network.plan(d)])
		var parts:Array[PackedVector2Array]=[p]
		var candidates:Array[Network.Strip]=[]
		var bb:=Rect2(p[0],Vector2.ZERO).expand(p[1]).expand(p[2]).expand(p[3])
		for cut:Dictionary in cuts:
			var previous:Network.Strip=cut.line
			if not previous.bounds.intersects(bb):
				continue
			# Most secondary ribbons meet a major road only at an endpoint.
			var distance:=line.station[i]-line.station[0]
			if distance>23.0 and line.station[-1]-line.station[i]>23.0 and not previous.loop:
				continue
			candidates.append(previous)
			var next:Array[PackedVector2Array]=[]
			for part:PackedVector2Array in parts:
				next.append_array(Geometry2D.clip_polygons(part,cut.poly))
			parts=next
		var s:float=(line.station[i]+line.station[i+1])*0.5
		var mode:=line.mode
		if line==net.main:
			mode=3
			if (s>=1692 and s<=net.stop_station+1.0) or s>net.quay_station+3.0:
				mode=4
		if line.label=="YieldLink":
			mode=5
		if line.label=="TaburienteReturn":
			mode=6
		for polygon:PackedVector2Array in parts:
			var idx:=Geometry2D.triangulate_polygon(polygon)
			for k:int in range(0,idx.size(),3):
				var start:=surfaces.vertices.size()
				var q0:=polygon[idx[k]]
				var q1:=polygon[idx[k+1]]
				var q2:=polygon[idx[k+2]]
				if absf((q1-q0).cross(q2-q0))<0.00001:
					continue
				if (q1-q0).cross(q2-q0)<0:
					var swap:=q1
					q1=q2
					q2=swap
				for q:Vector2 in [q0,q1,q2]:
					var f:=fraction(q,p)
					var start_lateral:=-line.widths[i]*0.5
					var lateral:=lerpf(start_lateral,line.outer(i,1),f.x)
					lateral=lerpf(lateral,lerpf(-line.widths[i+1]*0.5,line.outer(i+1,1),f.x),f.y)
					var y:=lerpf(lerpf(a.y,b.y,f.x),lerpf(d.y,c.y,f.x),f.y)
					# Clip intersections sample the already built road height.
					for previous:Network.Strip in candidates:
						y=tie_height(previous,q,y)
					surfaces.vertices.append(Network.xyz(q,y))
					uv.append(Vector2(lerpf(line.station[i],line.station[i+1],f.y),lateral))
					uv2.append(Vector2(lerpf(line.widths[i],line.widths[i+1],f.y)*0.5,mode))
					var access:=line.is_access(i,-1 if lateral<0 else 1)
					var seam:=line==net.main and i<5
					surfaces.colors.append(Color(1.0 if access else 0.0,1.0 if seam else 0.0,0.0))
				var points:=surfaces.vertices
				var normal:=(points[start+2]-points[start]).cross(points[start+1]-points[start]).normalized()
				surfaces.normals.append_array([normal,normal,normal])
		if line==net.main:
			roadside(i,s)
		if i%116==115 or i==line.points.size()-2:
			flush_surface()
			if line==net.main:
				flush_props(i)
	built.append(line)

## Invert the local bilinear strip so both clipped and unclipped corners
## retain their exact station and lateral coordinates in the shader.
func fraction(q:Vector2,p:PackedVector2Array)->Vector2:
	var v:=Vector2(0.5,0.5)
	for n:int in range(4):
		var x:=(p[1]-p[0]).lerp(p[2]-p[3],v.y)
		var y:=(p[3]-p[0]).lerp(p[2]-p[1],v.x)
		var gap:=q-p[0].lerp(p[1],v.x).lerp(p[3].lerp(p[2],v.x),v.y)
		var det:=x.cross(y)
		if absf(det)<0.00001:
			break
		v+=Vector2(gap.cross(y),x.cross(gap))/det
	return v.clamp(Vector2.ZERO,Vector2.ONE)

func tie_height(line:Network.Strip,p:Vector2,h:float)->float:
	var best:=INF
	var final:=h
	var gap:=INF
	for j:int in range(line.points.size()-1):
		var a:=Network.plan(line.points[j])
		var d:=Network.plan(line.points[j+1])-a
		var t:=clampf((p-a).dot(d)/maxf(0.0001,d.length_squared()),0,1)
		var dist:=p.distance_to(a+t*d)
		if dist<best:
			best=dist
			var side:=1 if d.cross(p-a)>0 else -1
			gap=dist-lerpf(line.outer(j,side),line.outer(j+1,side),t)
			final=lerpf(line.points[j].y,line.points[j+1].y,t)
	return lerpf(final,h,smoothstep(0.08,4.0,gap))

func flush_surface()->void:
	if surfaces.vertices.is_empty():
		return
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=surfaces.vertices
	arrays[Mesh.ARRAY_NORMAL]=surfaces.normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_COLOR]=surfaces.colors
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	faces+=surfaces.vertices.size()/3
	emit.call("PortRoad_%03d"%street_id,mesh,surfaces.vertices,"Roads","port_asphalt",0.0)
	street_id+=1
	surfaces=Builder.new()
	uv=PackedVector2Array()
	uv2=PackedVector2Array()

func flush_props(i:int)->void:
	emit.call("PortRails_%d"%i,fixtures.mesh(),solids.vertices,"Props","flat",0.0)
	emit.call("PortBasalt_%d"%i,walls.mesh(),walls.vertices,"Props","masonry",0.0)
	emit.call("PortSidewalks_%d"%i,curb.mesh(),curb.vertices,"Props","flat",0.0)
	emit.call("PortDecks_%d"%i,supports.mesh(),supports.vertices,"Props","flat",0.0)
	fixtures=Builder.new()
	solids=Builder.new()
	walls=Builder.new()
	curb=Builder.new()
	supports=Builder.new()

func roadside(i:int,s:float)->void:
	var road:=net.main
	for span:Vector2 in net.bridges:
		if s>=span.x and s<=span.y:
			return
	for side:int in [-1,1]:
		if road.is_access(i,side) or s<net.seam_station+4:
			continue
		if s>1683 and s<net.stop_station+27 or s>net.quay_station-7:
			continue
		var a:=road.edge(i,side)
		var b:=road.edge(i+1,side)
		var out:=road.right[i]*side
		var out2:=road.right[i+1]*side
		var pavement:=0.0
		if s>985 and s<1685:
			pavement=1.32 if side<0 else 1.83
		elif s>net.stop_station+27 and s<net.quay_station-10:
			pavement=1.55 if side<0 else 2.15
		if pavement>0:
			var edge:=U*0.135
			var p:=a+out*pavement+edge
			var q:=b+out2*pavement+edge
			curb.quad(a+edge,b+edge,q,p,Color("cdad8c") if s<1160 else Color("d4c5aa"),U)
			curb.quad(a,b,b+edge,a+edge,CREAM,-out)
			curb.fence(p,q,-1.1,Color("967f69"))
			fixtures.beam(a+edge+out*0.11,b+edge+out2*0.11,0.21,0.025,CREAM)
		else:
			curb.quad(a,b,b+out2*0.34-U*0.05,a+out*0.34-U*0.05,Color("91826d"),U)
			curb.fence(a+out*0.34-U*0.05,b+out2*0.34-U*0.05,-1.17,Color("80705e"))
		# Ravine is on the left looking downstream. Low open parapets
		# upstream and a blue and cream rail beside the pedestrian pavement.
		if side<0 and s<334:
			var p:=a+out*0.55
			var q:=b+out2*0.55
			fixtures.beam(p+U*0.31,q+U*0.31,0.31,0.74,CREAM)
			solids.fence(p,q,0.72,CREAM)
		if side<0 and ((s>=334 and s<985) or (s>1183 and s<1682)):
			var off:=0.30+pavement
			var p:=a+out*off
			var q:=b+out2*off
			var h:=clampf(p.y-net.dem(Network.plan(p+out*3.5))+0.84,1.2,7.0)
			walls.quad(p-U*h,q-U*h,q+U*0.13,p+U*0.13,CREAM,out)
			fixtures.beam(p+U*0.18,q+U*0.18,0.34,0.27,CREAM)
			fixtures.beam(p+U*0.88,q+U*0.88,0.16,0.15,CREAM)
			if s>1183:
				fixtures.beam(p+U*0.57,q+U*0.57,0.08,0.065,BLUE)
				fixtures.beam(p+U*0.36,q+U*0.36,0.065,0.065,Color("c26145"))
			if i%2==0:
				fixtures.beam(p,p+U*0.96,0.16,0.16,CREAM)
			solids.beam(p+U*0.46,q+U*0.46,0.26,1.0,CREAM)
		if side>0 and s>net.stop_station+40 and s<net.quay_station-18:
			var p:=a+out*(pavement+0.06)
			var q:=b+out2*(pavement+0.06)
			for h:float in [0.58,1.1]:
				fixtures.beam(p+U*h,q+U*h,0.085,0.085,BLUE)
			if i%2==0:
				fixtures.beam(p,p+U*1.13,0.11,0.11,CREAM)
			solids.fence(p,q,1.08,CREAM)

func bridge(span:Vector2)->void:
	var road:=net.main
	for i:int in range(road.index(span.x),road.index(span.y)):
		for side:int in [-1,1]:
			var a:=road.edge(i,side)
			var b:=road.edge(i+1,side)
			var p:=road.edge(i,side,1.28)
			var q:=road.edge(i+1,side,1.28)
			supports.quad(a+U*0.1,b+U*0.1,q+U*0.1,p+U*0.1,CREAM,U)
			supports.fence(p+U*0.1,q+U*0.1,-0.95,Color("978f85"))
			supports.fence(a,b,0.1,CREAM)
			fixtures.beam(p+U*1.12,q+U*1.12,0.11,0.1,BLUE)
			fixtures.beam(p+U*0.6,q+U*0.6,0.085,0.07,BLUE)
			fixtures.beam(p,p+U*1.16,0.13,0.13,CREAM)
			solids.fence(p,q,1.14,CREAM)
		supports.quad(road.edge(i,-1,1.28,-0.85),road.edge(i,1,1.28,-0.85),
			road.edge(i+1,1,1.28,-0.85),road.edge(i+1,-1,1.28,-0.85),Color("998d7d"),-U)
	for s:float in [span.x,span.y]:
		var i:=road.index(s)
		var h:=maxf(1.45,road.points[i].y-net.dem(Network.plan(road.points[i]))+0.9)
		supports.box(road.points[i]-U*(h*0.5+0.27),road.right[i]*4.55,U*h*0.5,U.cross(road.right[i])*0.48,Color("a89787"))

func furniture()->void:
	# Place only signs evidenced by mapped traffic_sign nodes. Offset
	# centreline stop/yield nodes onto the approach-side verge.
	for sign_row:Dictionary in net.data.signs:
		var q:=Network.row_plan(sign_row.point)
		var hit:=net.nearest(q)
		if hit.x>2.2:
			continue
		var line:=net.sections[int(hit.y)]
		var i:=net.intervals[int(hit.y)]
		var base:=line.edge(i,1,0.82,-0.15)
		var check:=net.nearest(Network.plan(base))
		if net.margin(check)<0.55:
			base=line.edge(i,-1,0.88,-0.15)
		if net.margin(net.nearest(Network.plan(base)))<0.46:
			continue
		var x:=line.right[i]
		var face:=x.cross(U)
		var center:=base+U*2.3
		fixtures.beam(base,center,0.073,0.073,METAL)
		solids.beam(base,center,0.09,0.09,METAL)
		var red:=Color("c6382f")
		if sign_row.type=="ES:R2":
			for j:int in range(8):
				var t:=TAU*(j+0.5)/8.0
				var a:=x*cos(t)+U*sin(t)
				var b:=x*cos(t+PI/4)+U*sin(t+PI/4)
				fixtures.triangle(center,center+a*0.40,center+b*0.40,red,face)
				fixtures.quad(center+a*0.4,center+b*0.4,center+b*0.44,center+a*0.44,Color.WHITE,face)
			emit.call("StopText%d"%int(sign_row.id),center+face*0.022,face,"Label","",0.0)
		elif sign_row.type=="ES:R1":
			fixtures.triangle(center-x*0.49+U*0.3,center+x*0.49+U*0.3,center-U*0.54,red,face)
			center+=face*0.012
			fixtures.triangle(center-x*0.34+U*0.22,center+x*0.34+U*0.22,center-U*0.36,Color.WHITE,face)
	# A mapped lit corridor. Mast spacing and geometry are illustrative.
	for s:int in range(1010,1680,38):
		var i:=net.main.index(s)
		if net.main.is_access(i,-1):
			continue
		var p:=net.main.edge(i,-1,1.09)
		var top:=p+U*6.8
		var arm:=net.main.right[i]
		fixtures.beam(p,top,0.125,0.125,METAL)
		fixtures.beam(top,top+arm*1.13,0.12,0.1,METAL)
		fixtures.box(top+arm*1.13,arm*0.44,U*0.084,U.cross(arm)*0.18,CREAM)
		solids.beam(p,top,0.11,0.11,METAL)
	var hub:=Network.xyz(net.ring_center,net.circle.points[0].y)
	fixtures.frustum(hub-U*0.42,4.28,4.16,0.60,24,Color("56565a"))
	fixtures.frustum(hub+U*0.18,4.05,3.76,0.13,24,Color("33363c"))
	# PNOA station 2190: the small port circle has a dark paved refuge
	# with a white perimeter and repeated swept triangular paint, not grass.
	# Paint is visual only, a single batch just above its existing cap.
	var paint_y:=hub.y+0.314
	var white:=Color("f1eee4")
	for k:int in range(48):
		var a:=TAU*float(k)/48.0
		var b:=TAU*float(k+1)/48.0
		var inner_a:=Vector3(hub.x+cos(a)*3.49,paint_y,hub.z+sin(a)*3.49)
		var outer_a:=Vector3(hub.x+cos(a)*3.67,paint_y,hub.z+sin(a)*3.67)
		var inner_b:=Vector3(hub.x+cos(b)*3.49,paint_y,hub.z+sin(b)*3.49)
		var outer_b:=Vector3(hub.x+cos(b)*3.67,paint_y,hub.z+sin(b)*3.67)
		fixtures.quad(inner_a,outer_a,outer_b,inner_b,white,U)
	for k:int in range(12):
		var a:=TAU*float(k)/12.0
		var b:=a+0.19
		var c:=a+0.10
		var p:=Vector3(hub.x+cos(a)*3.48,paint_y,hub.z+sin(a)*3.48)
		var q:=Vector3(hub.x+cos(b)*3.48,paint_y,hub.z+sin(b)*3.48)
		var tip:=Vector3(hub.x+cos(c-0.18)*2.52,paint_y,hub.z+sin(c-0.18)*2.52)
		fixtures.triangle(p,q,tip,white,U)
	solids.frustum(hub-U*0.42,4.27,4.16,0.72,24,CREAM)
