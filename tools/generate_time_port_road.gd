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
var fine:=Builder.new()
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
	landmarks()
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
		if i==0 and line.label=="TownAccess":
			# The smoothed STOP turn leaves one corner of the mouth short.
			# Extend only the clipping polygon into the main road, preserving
			# the original route points, stations and height tie.
			var overlap:=(line.points[0]-line.points[1]).normalized()*4.0
			a+=overlap
			b+=overlap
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
		# Suppress parking stripes where the surveyed band tapers out.
		var bay:=maxf(line.parking[i],line.left_apron[i])>0.5
		if line==net.main:
			mode=3
			if (s>=1692 and s<=net.stop_station+1.0) or s>net.quay_station+3.0:
				mode=4
		if line.label=="QuayAccess":
			mode=7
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
					var start_lateral:=-line.outer(i,-1)
					var lateral:=lerpf(start_lateral,line.outer(i,1),f.x)
					lateral=lerpf(lateral,lerpf(-line.outer(i+1,-1),line.outer(i+1,1),f.x),f.y)
					var y:=lerpf(lerpf(a.y,b.y,f.x),lerpf(d.y,c.y,f.x),f.y)
					# Clip intersections sample the already built road height.
					for previous:Network.Strip in candidates:
						y=tie_height(previous,q,y)
					surfaces.vertices.append(Network.xyz(q,y))
					uv.append(Vector2(lerpf(line.station[i],line.station[i+1],f.y),lateral))
					uv2.append(Vector2(lerpf(line.widths[i],line.widths[i+1],f.y)*0.5,mode))
					var access:=line.is_access(i,-1 if lateral<0 else 1)
					var seam:=line==net.main and i<5
					surfaces.colors.append(Color(1.0 if access else 0.0,1.0 if seam else 0.0,1.0 if bay else 0.0))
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
	emit.call("PortTrim_%d"%i,fine.mesh(),PackedVector3Array(),"Props","flat",126.0)
	fine=Builder.new()
	emit.call("PortRails_%d"%i,fixtures.mesh(),solids.vertices,"Props","flat",0.0)
	emit.call("PortBasalt_%d"%i,walls.mesh(),walls.vertices,"Props","masonry",0.0)
	emit.call("PortSidewalks_%d"%i,curb.mesh(),curb.vertices,"Props","flat",0.0)
	emit.call("PortDecks_%d"%i,supports.mesh(),supports.vertices,"Props","flat",0.0)
	fixtures=Builder.new()
	solids=Builder.new()
	walls=Builder.new()
	curb=Builder.new()
	supports=Builder.new()

# Cross sections are relative to the measured edge, outside any parking bay.
# Keep the longitudinal collision faces continuous under the cap stones.
func roadside(i:int,s:float)->void:
	var road:=net.main
	for span:Vector2 in net.bridges:
		if i>=road.index(span.x) and i<road.index(span.y):
			return
	for side:int in [-1,1]:
		if road.is_access(i,side) or s<net.seam_station+4:
			continue
		if (s>1683 and s<net.stop_station+27) or (s>net.quay_station-7 and s<2175) or s>2219:
			continue
		var a:=road.edge(i,side)
		var b:=road.edge(i+1,side)
		var out:=road.right[i]*side
		var out2:=road.right[i+1]*side
		var pavement:=0.0
		if s>=985 and s<1685:
			pavement=1.5 if side<0 else 1.8
		elif s>net.stop_station+27 and s<net.quay_station-10:
			pavement=1.55 if side<0 else 2.15
			if side>0 and s>1897:
				pavement=net.seafront(s)
		elif s>=2175 and side>0:
			pavement=2.2
		if pavement>0:
			var edge:=U*0.135
			var p:=a+out*pavement+edge
			var q:=b+out2*pavement+edge
			if side>0 and s>1897 and s<net.quay_station-10:
				p=a+out*net.seafront(road.station[i])+edge
				q=b+out2*net.seafront(road.station[i+1])+edge
			var tile:=Color("c68e79") if s<1160 or s>=2175 else Color("d4c5aa")
			curb.quad(a+edge,b+edge,q,p,tile,U)
			curb.quad(a,b,b+edge,a+edge,CREAM,-out)
			curb.fence(p,q,-1.1,Color("967f69"))
			fixtures.beam(a+edge+out*0.11,b+edge+out2*0.11,0.21,0.025,CREAM)
			# The seaward wall is placed on its own OSM polyline by PortLand.
			if side>0 and s>992 and s<1084 and absf(s-1035)>5:
				fixtures.beam(p+U*0.93,q+U*0.93,0.21,2.04,Color("cd8976"))
				solids.fence(p,q,1.95,CREAM)
		elif s<985:
			var shoulder:=0.34
			var next_shoulder:=shoulder
			if side>0:
				shoulder=net.verge(road.station[i])
				next_shoulder=net.verge(road.station[i+1])
			var p:=a+out*shoulder-U*0.05
			var q:=b+out2*next_shoulder-U*0.05
			curb.quad(a,b,q,p,Color("948773") if s<850 else Color("867b6c"),U)
			curb.fence(p,q,-1.17,Color("80705e"))
			if side>0 and s>223 and s<844:
				terrace(i,s,p,q,out,out2)
		if side<0 and s<985:
			ravine_edge(i,s,a+out*0.34,b+out2*0.34,out)
		if side<0 and s>1100 and s<1680 and absf(s-1174)>4 and absf(s-1530)>4:
			var p:=a+out*pavement
			var q:=b+out2*pavement
			retaining(p,q,out)
			fixtures.beam(p+U*0.36,q+U*0.36,0.26,0.55,Color("bf7565"))
			fixtures.beam(p+U*1.14,q+U*1.14,0.065,0.065,CREAM)
			fine.beam(p+U*0.9,q+U*0.9,0.044,0.044,METAL)
			if i%2==0:
				fixtures.beam(p+U*0.56,p+U*1.17,0.09,0.09,CREAM)
				for k:Vector3 in [p.lerp(q,0.14),p.lerp(q,0.86)]:
					fine.beam(k+U*0.61,k+U*0.92,0.045,0.045,METAL)
			solids.fence(p,q,1.14,CREAM)

func retaining(p:Vector3,q:Vector3,out:Vector3)->void:
	var h:=clampf(p.y-net.dem(Network.plan(p+out*3.5))+0.84,1.2,7.0)
	walls.quad(p-U*h,q-U*h,q+U*0.12,p+U*0.12,CREAM,out)

func ravine_edge(i:int,s:float,p:Vector3,q:Vector3,out:Vector3)->void:
	if s<265:
		fixtures.beam(p+U*0.31,q+U*0.31,0.31,0.74,CREAM)
		solids.fence(p,q,0.72,CREAM)
		if i%4==0:
			fixtures.beam(p,p+U*1.07,0.44,0.44,Color("f6f1e7"))
			fixtures.frustum(p+U*1.07,0.34,0.01,0.22,4,CREAM,atan2(out.z,out.x)+PI/4)
	elif s<275 or s>=968:
		# A143/144 and A237. No repeated reflectors visible in those views.
		var steel:=Color("376387") if s<275 else METAL
		fixtures.beam(p+U*0.62,q+U*0.62,0.085,0.27,steel.darkened(0.18))
		for y:float in [0.53,0.71]:
			fixtures.beam(p+U*y-out*0.04,q+U*y-out*0.04,0.1,0.075,steel)
		if i%2==0:
			fixtures.beam(p-U*0.26,p+U*0.77,0.11,0.1,METAL)
		solids.fence(p,q,0.78,CREAM)
	else:
		retaining(p,q,out)
		# Open joints between squat, individually capped concrete modules.
		var a:=p.lerp(q,0.045)
		var b:=p.lerp(q,0.955)
		fixtures.beam(a+U*0.26,b+U*0.26,0.32,0.59,Color("a59684"))
		fixtures.beam(a+U*0.59,b+U*0.59,0.38,0.10,Color("beb5a4"))
		solids.fence(p,q,0.64,CREAM)

func terrace(i:int,s:float,p:Vector3,q:Vector3,out:Vector3,out2:Vector3)->void:
	# Follow the downhill face of the agricultural terrace. Clip the
	# decorative screen to the local crop front, leaving open gates.
	if absf(s-277.99)<5 or absf(s-709.87)<5 or absf(s-749)<3:
		return
	var a:=p+U*net.terrace_height(i)
	var b:=q+U*net.terrace_height(i+1)
	walls.quad(p-U*0.28,q-U*0.28,b,a,Color("cacaca"),-out)
	if s<241:
		return
	var block:=Color("928978")
	var height:=1.4
	var wind:=s>285 and s<657
	var shade:=Color("52624d") if wind else Color("574e44")
	fixtures.quad(a,b,b+U*height,a+U*height,shade,-out)
	# A few openwork courses and uprights on the road-facing side.
	var v:=a-out*0.022
	var w:=b-out2*0.022
	for k:int in range(6):
		var h:=height*k/5.0
		fine.beam(v+U*h,w+U*h,0.057,0.082,block)
	for k:int in range(5):
		var at:=v.lerp(w,k/5.0)
		fine.beam(at,at+U*height,0.064,0.057,block)
	if wind:
		var low:=a+U*height
		var end:=b+U*height
		fixtures.quad(low,end,end+U*height,low+U*height,Color("557765"),-out)
		if i%3==0:
			fixtures.beam(low,low+U*height,0.084,0.084,METAL)
			fine.beam(low+out*0.5,low+U*1.35,0.044,0.044,METAL)

func bridge(span:Vector2)->void:
	var road:=net.main
	var coast:=span==net.bridges[0]
	var right_width:=4.5 if coast else 1.28
	for i:int in range(road.index(span.x),road.index(span.y)):
		for side:int in [-1,1]:
			var a:=road.edge(i,side)
			var b:=road.edge(i+1,side)
			var width:=right_width if side>0 else 1.28
			var p:=road.edge(i,side,width)
			var q:=road.edge(i+1,side,width)
			supports.quad(a+U*0.1,b+U*0.1,q+U*0.1,p+U*0.1,CREAM,U)
			supports.fence(p+U*0.1,q+U*0.1,-0.95,Color("978f85"))
			supports.fence(a,b,0.1,CREAM)
			if coast:
				var height:=1.14 if side>0 else 0.68
				fixtures.beam(p+U*height*0.5,q+U*height*0.5,0.27,height,CREAM)
				fixtures.beam(p+U*height,q+U*height,0.32,0.086,Color("9b897c"))
				if side<0:
					fixtures.beam(p+U*1.12,q+U*1.12,0.08,0.07,METAL)
					fixtures.beam(p+U*0.68,p+U*1.15,0.07,0.07,METAL)
			else:
				fixtures.beam(p+U*1.12,q+U*1.12,0.11,0.1,BLUE)
				fixtures.beam(p+U*0.6,q+U*0.6,0.085,0.07,BLUE)
				fixtures.beam(p,p+U*1.16,0.13,0.13,CREAM)
			solids.fence(p,q,1.14,CREAM)
		supports.quad(road.edge(i,-1,1.28,-0.85),road.edge(i,1,right_width,-0.85),
			road.edge(i+1,1,right_width,-0.85),road.edge(i+1,-1,1.28,-0.85),Color("998d7d"),-U)
	for s:float in [span.x,span.y]:
		var i:=road.index(s)
		# Close the differing walk widths at the abutments.
		for side:int in [-1,1]:
			var width:=right_width if side>0 else 1.28
			var approach:=1.55 if side<0 else 2.15
			if side>0 and ((coast and s==span.y) or (not coast and s==span.x)):
				approach=net.seafront(road.station[i])
			var p:=road.edge(i,side,minf(width,approach),0.1)
			var q:=road.edge(i,side,maxf(width,approach),0.1)
			supports.fence(p,q,-0.95,Color("978f85"))
		var h:=maxf(1.45,road.points[i].y-net.dem(Network.plan(road.points[i]))+0.9)
		supports.box(road.points[i]-U*(h*0.5+0.27),road.right[i]*4.55,U*h*0.5,U.cross(road.right[i])*0.48,Color("a89787"))

# Photo landmarks face the driver travelling towards the harbour. The
# road sign inventory has older chainage and is not placed automatically.
func panel(center:Vector3,x:Vector3,face:Vector3,w:float,h:float,tint:Color)->void:
	var r:=x*w*0.5
	var y:=U*h*0.5
	fixtures.quad(center-r-y,center+r-y,center+r+y,center-r+y,tint,face)

func disc(center:Vector3,x:Vector3,face:Vector3,r:float,tint:Color)->void:
	for j:int in range(24):
		var a:=TAU*j/24.0
		var b:=a+TAU/24.0
		fixtures.triangle(center,center+(x*cos(a)+U*sin(a))*r,center+(x*cos(b)+U*sin(b))*r,tint,face)

func landmarks()->void:
	var road:=net.main
	var ink:=Color("242934")
	var white:=Color("f7f5e8")
	for s:int in [283,858,970,1351]:
		var i:=road.index(s)
		var x:=road.right[i]
		var face:=x.cross(U)
		var p:=road.edge(i,1,0.65)
		if s==283:
			p=road.edge(i,1,0.18)
		if s==858:
			p=road.edge(i,1,net.verge(road.station[i])+2.0)
		var center:=p+U*2.3
		if s==858:
			# Panoramax A220. No crest or third-party image is reproduced.
			for side:int in [-1,1]:
				var foot:=p+x*1.14*side
				fixtures.beam(foot-U*1.8,foot+U*2.55,0.095,0.095,METAL)
			panel(center,x,face,3.8,1.3,white)
			panel(center+face*0.012,x,face,3.72,1.22,Color("206150"))
			emit.call("Municipio",center+U*0.24+face*0.03,face,"Label","MUNICIPIO DE",0.0031)
			emit.call("VillaPuerto",center+face*0.03,face,"Label","VILLA Y PUERTO DE TAZACORTE",0.0044)
			emit.call("Cabildo",center-U*0.31+face*0.03,face,"Label","Cabildo Insular de La Palma",0.0025)
			continue
		fixtures.beam(p-U*0.87,center,0.07,0.07,METAL)
		if s==1351:
			# S-13. White warning triangle and a walking figure.
			panel(center,x,face,0.9,0.9,white)
			center+=face*0.008
			panel(center,x,face,0.85,0.85,Color("1a509b"))
			center+=face*0.009
			fixtures.triangle(center-x*0.38-U*0.32,center+x*0.38-U*0.32,center+U*0.37,white,face)
			center+=face*0.014
			for j:int in range(-2,3):
				panel(center+x*0.12*j-U*0.26,x,face,0.066,0.07,ink)
			var hip:=center-U*0.05+face*0.024
			var neck:=hip-x*0.035+U*0.17
			disc(neck+U*0.044,x,face,0.046,ink)
			fixtures.beam(hip,neck,0.06,0.06,ink)
			for side:int in [-1,1]:
				fixtures.beam(hip,hip+x*0.12*side-U*0.17,0.043,0.043,ink)
				fixtures.beam(neck-U*0.044,neck+x*0.125*side-U*0.116,0.037,0.037,ink)
		else:
			var end_limit:=s==283
			disc(center,x,face,0.30,Color("8b8b83") if end_limit else Color("bd322d"))
			disc(center+face*0.012,x,face,0.285 if end_limit else 0.235,white)
			emit.call("End50" if end_limit else "Limit40",center+face*0.024,face,"Label","50" if end_limit else "40",0.0058)
			if end_limit:
				for j:int in range(-2,3):
					var c:=center+face*0.054+(U-x)*0.022*j
					fixtures.beam(c-(x+U)*0.196,c+(x+U)*0.196,0.014,0.014,ink)
	# A237, A260 and A310. The exact mast pitch is illustrative.
	for s:int in range(994,1080,38):
		var i:=road.index(s)
		if road.is_access(i,1):
			continue
		var p:=road.edge(i,1,1.1)
		var top:=p+U*6.8
		var arm:=road.right[i]
		fixtures.beam(p,top,0.125,0.125,METAL)
		fixtures.beam(top-arm,top+arm,0.12,0.1,METAL)
		for side:int in [-1,1]:
			fixtures.box(top+arm*side,arm*0.44,U*0.084,U.cross(arm)*0.18,CREAM)
		solids.beam(p,top,0.11,0.11,METAL)
	# Overhead crossing at s=333 in pn01 / A150. Keep the span visual.
	var overhead:=road.index(333)
	var bracing:=Color("795440")
	var left:=road.edge(overhead,-1,1.3)
	var top_left:=left+U*5.7
	var top_right:=road.edge(overhead,1,2.1,7.0)
	fixtures.beam(top_left,top_right,0.24,0.24,bracing)
	for side:int in [-1,1]:
		var strut:=U.cross(road.right[overhead])*side
		fixtures.beam(left+strut*0.48-U*3.0,top_left+strut*0.12,0.085,0.085,bracing)
		for k:int in range(5):
			var a:=left+strut*(0.39-k*0.05)+U*k
			fine.beam(a,a-strut*(0.73-k*0.1)+U,0.036,0.036,bracing)
	# Seafront lanterns and the blue planters at the entrance. Positions
	# interpolate the observed row, not individual surveyed post locations.
	for s:int in range(1862,2124,19):
		var i:=road.index(s)
		var gap:=3.7 if s<1897 else net.seafront(s)-0.58
		var foot:=road.edge(i,1,gap)
		var top:=foot+U*4.85
		fixtures.beam(foot,top,0.097,0.097,ink)
		fixtures.frustum(foot,0.19,0.115,0.65,7,ink)
		fixtures.frustum(top,0.16,0.255,0.47,6,Color("f6dcab"))
		fixtures.frustum(top+U*0.47,0.34,0.03,0.25,6,ink)
		for k:int in range(6):
			var spoke:=Vector3(cos(k*TAU/6),0,sin(k*TAU/6))
			fine.beam(top+spoke*0.16,top+spoke*0.26+U*0.47,0.032,0.032,ink)
	for s:int in range(2182,2209,5):
		var i:=road.index(s)
		var x:=road.right[i]
		var p:=road.edge(i,1,0.47,0.33)
		fixtures.box(p,x*0.25,U*0.22,x.cross(U)*0.76,BLUE)
		for k:int in [-1,0,1]:
			fixtures.frustum(p+U*0.21+x.cross(U)*k*0.46,0.24,0.11,0.28,5,Color("648151"))
		var bollard:=road.edge(i,1,0.18,0.13)
		fixtures.frustum(bollard,0.08,0.067,0.78,7,Color("297b65"))
		for y:float in [0.46,0.61]:
			fixtures.frustum(bollard+U*y,0.077,0.076,0.065,7,white)

func furniture()->void:
	# Place only signs evidenced by mapped traffic_sign nodes. Offset
	# centreline stop/yield nodes onto the approach-side verge.
	for sign_row:Dictionary in net.data.signs:
		# A nearby sign on a footway or an adjacent arm must not turn
		# into a stop on the through road.
		var represented:=false
		for way_id:Variant in sign_row.ways:
			if net.data.roads.has(str(int(way_id))):
				represented=true
				break
		if not represented:
			continue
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
	for s:int in range(1112,1680,38):
		var i:=net.main.index(s)
		if net.main.is_access(i,-1) or absf(s-1174)<5 or absf(s-1530)<5:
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
