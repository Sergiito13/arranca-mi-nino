extends RefCounted
## Bake-only LP-120 network. Plan coordinates are (east, -north).
const U := Vector3.UP
const CELL := 32.0
const SEAM_L := Vector2(185.875,137.625)
const SEAM_R := Vector2(185.000,126.625)
const SEAM := (SEAM_L+SEAM_R)*0.5
const DATUM := 259.909
const CurveTools = preload("res://tools/generate_time_map_route.gd")
var data: Dictionary
var grid: Dictionary
var lines: Array[Strip] = []
var buckets := {}
var sections: Array[Strip] = []
var intervals := PackedInt32Array()
var seam_y := 0.0
var seam_station := 0.0
var stop_station := 0.0
var quay_station := 0.0
var bridges: Array[Vector2] = []
var main: Strip
var circle: Strip
var ring_center := Vector2.ZERO
var old_curve: Curve3D
var previous_count := 0

class Strip:
	var label: String
	var points := PackedVector3Array()
	var right := PackedVector3Array()
	var station := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var shift := PackedFloat32Array()
	var parking := PackedFloat32Array()
	var left_apron := PackedFloat32Array()
	var left_y := 0.0
	var right_y := 0.0
	var mode := 0
	var loop := false
	var bounds := Rect2()
	var outline := PackedVector2Array()
	var joins: Array[Vector2] = []

	func index(s: float) -> int:
		var i := clampi(station.bsearch(s),1,station.size()-1)
		return i if station[i]-s < s-station[i-1] else i-1

	func outer(i:int,side:int)->float:
		return widths[i]*0.5 + (parking[i] if side>0 else left_apron[i])

	func edge(i:int,side:int,gap:=0.0,up:=0.0)->Vector3:
		var p := points[i]+right[i]*side*(outer(i,side)+gap)+Vector3.UP*up
		if label=="LP120" and i==0:
			p.y=(left_y if side<0 else right_y)+up
		return p

	func pos(s:float)->Vector3:
		var i:=clampi(station.bsearch(s)-1,0,points.size()-2)
		return points[i].lerp(points[i+1],clampf(inverse_lerp(station[i],station[i+1],s),0,1))

	func is_access(i:int,side:int)->bool:
		for gate:Vector2 in joins:
			if int(gate.y)==side and absf(gate.x-station[i])<5.0:
				return true
		return false

static func plan(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

static func xyz(p:Vector2,y:float)->Vector3:
	return Vector3(p.x,y,p.y)

static func row_plan(p:Array)->Vector2:
	return Vector2(p[0],p[1])

func dem(q:Vector2)->float:
	var x:float=(q.x-grid.east_min_center_m)/grid.step_east_m
	var y:float=(-q.y-grid.north_min_center_m)/grid.step_north_m
	var w:=int(grid.cols)
	var i:=clampi(floori(x),0,w-2)
	var j:=clampi(floori(y),0,int(grid.rows)-2)
	var k:=j*w+i
	var v:Array=grid.elevations_m
	return lerpf(lerpf(v[k],v[k+1],x-i),lerpf(v[k+w],v[k+w+1],x-i),y-j)-DATUM

# Extent of the coastal walk. Offsets read in pn10–12 out to the walls
# (249078175/174/172/168/170). Interpolate the outside edge, not the axis.
func seafront(s:float)->float:
	var marks:=[Vector2(1897,4.6),Vector2(1919,9.5),Vector2(1932,11.8),
		Vector2(1965,10.5),Vector2(1991,5.7),Vector2(2015,6.1),Vector2(2034,5.6),
		Vector2(2080,8.2),Vector2(2101,10.0),Vector2(2119,4.2),Vector2(2125,3.8)]
	var a:Vector2=marks[0]
	for b:Vector2 in marks:
		if s<=a.x:
			return a.y
		if b.x>s and b.x>a.x:
			return lerpf(a.y,b.y,clampf(inverse_lerp(a.x,b.x,s),0,1))
		a=b
	return a.y

func verge(s:float)->float:
	# Hard margin to farm walls, then the gravel flare at the town board.
	if s<843:
		return 0.34+0.48*smoothstep(282,310,s)*(1.0-smoothstep(390,432,s))
	return 0.34+1.35*smoothstep(843,856,s)*(1.0-smoothstep(861,869,s))

func terrace_height(i:int)->float:
	var q:=main.edge(i,1,verge(main.station[i])+4.5)
	var rise:=dem(plan(q))-q.y
	# MDT05 includes both the terrace and the steep slope beyond. The
	# enclosure drops to a low plinth in the final openwork stretch.
	return clampf(rise,0.52,4.1)*lerpf(1.0,0.25,smoothstep(646,700,main.station[i]))

func apron_at(s:float,side:int)->float:
	for band:Array in data.aprons:
		if int(band[0])==side and s>band[1] and s<band[4]:
			return float(band[5])*smoothstep(band[1],band[2],s)*(1.0-smoothstep(band[3],band[4],s))
	return 0.0

func section(s:float,quay:=false)->Vector2:
	var rows:Array=data.quay_widths if quay else data.widths
	var prior:Array=rows[0]
	for row:Array in rows:
		if row[0]>=s:
			var f:=clampf((s-prior[0])/maxf(0.001,row[0]-prior[0]),0,1)
			return Vector2(prior[1],prior[2]).lerp(Vector2(row[1],row[2]),f)
		prior=row
	return Vector2(prior[1],prior[2])

func prepare(atlas:Dictionary,source_grid:Dictionary,map:MapRoot)->void:
	data=atlas
	grid=source_grid
	old_curve=(map.get_node("TrafficRoutes/lp120_angustias") as Path3D).curve
	var v:PackedVector3Array=(map.get_node("Geometry/Roads/AngustiasPavement/Mesh") as MeshInstance3D).mesh.get_faces()
	var yl:=find_seam(v,SEAM_L)
	var yr:=find_seam(v,SEAM_R)
	seam_y=(yl+yr)*0.5
	var a:=row_plan(data.route[18])
	var b:=row_plan(data.route[19])
	seam_station=data.route[18][3]+(SEAM-a).dot((b-a).normalized())
	var trace:Array=[[SEAM.x,SEAM.y,seam_y+DATUM,seam_station]]
	for row:Array in data.profile:
		if row[3]>seam_station:
			trace.append(row.slice(0,4))
	extend_trace(trace,183191639)
	stop_station=trace[-1][3]
	for id:int in [183191637,56347637,985533064,56002880,56002879,-56346204,-997799245,-1231178149]:
		var s:float=trace[-1][3]
		extend_trace(trace,id,1935581147 if id==-1231178149 else -1)
		if abs(id) in [56002880,997799245]:
			bridges.append(Vector2(s,trace[-1][3]))
	quay_station=trace[-1][3]
	extend_trace(trace,35813804)
	main=make_strip("LP120",trace,6.6,1)
	main.left_y=yl
	main.right_y=yr
	register(main)
	var peak:=0.0
	var peak_s:=0.0
	var sum:=0.0
	var count:=0
	for row:Array in data.profile:
		if row[3]<seam_station:
			continue
		var delta:=absf(main.pos(row[3]).y+DATUM-row[2])
		if delta>peak:
			peak=delta
			peak_s=row[3]
		sum+=delta*delta
		count+=1
	print("MDT05 fitted samples ",count," peak |dy| ",peak," m at ",peak_s," m, RMS ",sqrt(sum/count)," m")
	circle=secondary("PortCircle",[895300801],4.9,0,0.0,true)
	for i:int in range(circle.points.size()-1):
		ring_center+=plan(circle.points[i])/(circle.points.size()-1)
	secondary("TaburienteReturn",[26205705,1356167703],5.25,2)
	secondary("YieldLink",[56347636],3.8,0)
	secondary("TownAccess",[26205385],5.8,1)
	secondary("PlazaArrival",[183191638,1597774865,56002882],4.8,2)
	secondary("PlazaReturn",[80194638,1597774862,199372517,1194684331],5.15,2)
	secondary("PlazaTurn",[56002881],4.6,2)
	secondary("PlazaParking",[1597774863,245089452,1597774864],3.85,0)
	secondary("LP2East",[-1231178149],6.6,1,62.0,false,1935581147)
	secondary("PortExit",[895300805],4.4,2)
	secondary("QuayAccess",[895300809,-895300811],6.2,1)
	secondary("QuayReturn",[1009329780],4.2,0)
	secondary("RavineLoop",[670823162],4.4,0)
	for id:int in [-1011315326,-249825756,-996321858,996164231,34857569,-244433153,-183191633,55986054,-967064261,-103362472]:
		var tags:Dictionary=data.roads[str(absi(id))].tags
		var width:=3.3 if tags.highway=="track" else 4.2 if tags.get("oneway")=="yes" else 4.7
		secondary("Access%d"%absi(id),[id],width,0,24.0)
	print("LP120 seam ",seam_station," deck Y ",yl," / ",yr," stop ",stop_station," marina ",quay_station," end ",main.station[-1]," OSM spans ",bridges)

func find_seam(vertices:PackedVector3Array,p:Vector2)->float:
	for v:Vector3 in vertices:
		if plan(v).distance_to(p)<0.005:
			return v.y
	push_error("Missing existing pavement seam "+str(p))
	return NAN

func extend_trace(trace:Array,id:int,last:=-1,first:=-1)->void:
	var way:Dictionary=data.roads[str(absi(id))]
	var take:=first<0
	for j:int in range(way.points.size()):
		var i:int=j if id>0 else way.points.size()-1-j
		var row:Array=way.points[i].duplicate()
		var node:=int(way.nodes[i])
		if node==first:
			take=true
		if not take:
			continue
		var ds:=0.0 if trace.is_empty() else row_plan(row).distance_to(row_plan(trace[-1]))
		if trace.is_empty() or ds>0.015:
			row.append(0.0 if trace.is_empty() else float(trace[-1][3])+ds)
			trace.append(row)
		if node==last:
			break

func secondary(label:String,ids:Array,width:float,mode:int,limit:=0.0,loop:=false,first:=-1)->Strip:
	var trace:Array=[]
	for id:int in ids:
		extend_trace(trace,id,-1,first)
		first=-1
	if limit>0 and trace[-1][3]>limit:
		var at:=sample(trace,limit)
		while trace[-1][3]>=limit:
			trace.pop_back()
		trace.append([at.x,at.z,at.y+DATUM,limit])
	var strip:=make_strip(label,trace,width,mode,loop)
	for end:int in [0,strip.points.size()-1]:
		var h:=nearest(plan(strip.points[end]))
		if h.x>5.0 or h.y<0:
			continue
		var line:=sections[int(h.y)]
		var j:=intervals[int(h.y)]
		var inside:=strip.points[mini(5,strip.points.size()-1) if end==0 else maxi(0,end-5)]
		var side:=1 if (inside-line.points[j]).dot(line.right[j])>0 else -1
		line.joins.append(Vector2(line.station[j],side))
	# Tie all approaches into the higher-priority road without a jump.
	for i:int in range(strip.points.size()):
		var hit:=nearest(plan(strip.points[i]))
		var gap:=margin(hit)
		if gap<8:
			strip.points[i].y=lerpf(deck(hit),strip.points[i].y,smoothstep(0,8,gap))
	register(strip)
	return strip

func sample(trace:Array,s:float)->Vector3:
	var lo:=0
	var hi:=trace.size()-1
	while lo+1<hi:
		var mid:=floori((hi+lo)*0.5)
		if trace[mid][3]<s:
			lo=mid
		else:
			hi=mid
	var a:Array=trace[lo]
	var b:Array=trace[hi]
	var f:=clampf(inverse_lerp(a[3],b[3],s),0,1)
	return xyz(row_plan(a).lerp(row_plan(b),f),lerpf(a[2],b[2],f)-DATUM)

func make_strip(label:String,trace:Array,width:float,mode:int,loop:=false)->Strip:
	var strip:=Strip.new()
	strip.label=label
	strip.mode=mode
	strip.loop=loop
	var is_main:=label=="LP120"
	var start:float=trace[0][3]
	var finish:float=trace[-1][3]
	var anchors:Array[float]=[start,finish]
	if is_main:
		# Keep the original sampling grid for the elevation filter and the
		# road chunks. Survey stations drive interpolation independently.
		for k:int in range(1,20):
			var anchor:=snappedf(float(data.route[-1][3])*k/19.0,0.001)
			if anchor>start:
				anchors.append(anchor)
		anchors.append_array([stop_station,quay_station])
		anchors.sort()
	strip.station.append(start)
	for k:int in range(1,anchors.size()):
		var n:=ceili((anchors[k]-anchors[k-1])/1.45)
		for j:int in range(1,n+1):
			strip.station.append(lerpf(anchors[k-1],anchors[k],float(j)/n))
	var axis:=PackedVector3Array()
	for s:float in strip.station:
		var a:=sample(trace,s)
		var radius:=minf(minf(s-start,finish-s),5.5 if is_main and s>1692 else 3.1 if is_main else 1.35)
		if radius>0.0 and not loop:
			# Ease the near right angle at the LP-2 stop. A sliding mean
			# avoids folding the inside edge into the next road section.
			if is_main and absf(s-stop_station)<16.0:
				var curve:=Vector3.ZERO
				for j:int in range(-8,9):
					curve+=sample(trace,s+j)
				var smooth:=(sample(trace,s-radius)+a*2.0+sample(trace,s+radius))*0.25
				a=(curve/17.0).lerp(smooth,smoothstep(9,16,absf(s-stop_station)))
			else:
				a=(sample(trace,s-radius)+a*2.0+sample(trace,s+radius))*0.25
		axis.append(a)
		var w:=width
		var shift:=0.0
		var extra:=0.0
		if is_main:
			var pair:=section(s)
			var entry:=smoothstep(start,start+13,s)
			# The STOP corner and exits have no single measurable normal.
			# Blend into the existing tight turn and preserve network ties.
			var turn:=absf(s-stop_station)
			var fit:=smoothstep(8.0,18.0,turn)*(1.0-smoothstep(2216.0,finish,s))
			var junction:=lerpf(4.6,6.7,smoothstep(stop_station-9,stop_station+12,s))
			junction=lerpf(junction,4.5,smoothstep(quay_station-5,quay_station+10,s))
			w=lerpf(SEAM_L.distance_to(SEAM_R),lerpf(junction,pair.y-pair.x,fit),entry)
			shift=(pair.y+pair.x)*0.5*entry*fit
			extra=apron_at(s,1)
		elif label=="QuayAccess":
			var pair:=section(s,true)
			var fit:=smoothstep(17.0,29.0,s)
			w=lerpf(width,pair.y-pair.x,fit)
			shift=(pair.y+pair.x)*0.5*fit
		strip.left_apron.append(apron_at(s,-1) if is_main else 0.0)
		strip.widths.append(w)
		strip.shift.append(shift)
		strip.parking.append(extra)
	for i:int in range(axis.size()):
		var point:=axis[i]+CurveTools.right_at(axis,i)*strip.shift[i]
		var sum:=0.0
		var weights:=0.0
		var radius:=12 if is_main else 4
		for k:int in range(maxi(0,i-radius),mini(axis.size(),i+radius+1)):
			var weight:=float(radius+1-absi(k-i))
			sum+=axis[k].y*weight
			weights+=weight
		point.y=sum/weights
		if is_main:
			point.y=lerpf(seam_y,point.y,smoothstep(start,start+20,strip.station[i]))
		strip.points.append(point)
	if loop:
		strip.points[-1]=strip.points[0]
	for pass_index:int in range(3):
		for step:int in [1,-1]:
			var begin:=1 if step==1 else axis.size()-2
			var end:=axis.size() if step==1 else (0 if is_main else -1)
			for i:int in range(begin,end,step):
				var prev:=strip.points[i-step]
				var delta:=plan(prev).distance_to(plan(strip.points[i]))*0.116
				strip.points[i].y=clampf(strip.points[i].y,prev.y-delta,prev.y+delta)
	for i:int in range(strip.points.size()):
		var right:=CurveTools.right_at(strip.points,i)
		# Broaden the tangent stencil across the tight farm spur. Only the
		# section normal changes, so the OSM centre and width remain fixed.
		if label=="Access996164231" and i>=3 and i+3<strip.points.size():
			var chord:=strip.points[i+3]-strip.points[i-3]
			right=Vector3(-chord.z,0,chord.x).normalized()
		if is_main:
			right=xyz((SEAM_R-SEAM_L).normalized(),0).lerp(right,smoothstep(start,start+12,strip.station[i])).normalized()
		if loop and (i==0 or i==strip.points.size()-1):
			var d:=strip.points[1]-strip.points[-2]
			right=Vector3(-d.z,0,d.x).normalized()
		strip.right.append(right)
	return strip

func register(line:Strip)->void:
	lines.append(line)
	line.bounds=Rect2(plan(line.points[0]),Vector2.ZERO)
	for i:int in range(line.points.size()):
		line.bounds=line.bounds.expand(plan(line.points[i]))
		line.outline.append(plan(line.edge(i,-1)))
		if i==line.points.size()-1:
			break
		var idx:=sections.size()
		sections.append(line)
		intervals.append(i)
		var cell:=Vector2i((plan(line.points[i])/CELL).floor())
		for x:int in range(cell.x-1,cell.x+2):
			for z:int in range(cell.y-1,cell.y+2):
				var key:=Vector2i(x,z)
				if not buckets.has(key):
					buckets[key]=[]
				buckets[key].append(idx)
	for i:int in range(line.points.size()-1,-1,-1):
		line.outline.append(plan(line.edge(i,1)))
	line.bounds=line.bounds.grow(8)

## Return [distance, interval identifier, segment fraction, sign of side].
func nearest(q:Vector2,skip:Strip=null)->Vector4:
	var hit:=Vector4(1e8,-1,0,1)
	var key:=Vector2i((q/CELL).floor())
	for idx:int in buckets.get(key,[]):
		var line:=sections[idx]
		if line==skip:
			continue
		var j:=intervals[idx]
		var a:=plan(line.points[j])
		var d:=plan(line.points[j+1])-a
		var dif:=q-a
		var t:=clampf(dif.dot(d)/maxf(0.00001,d.length_squared()),0,1)
		var ds:=(dif-d*t).length_squared()
		if ds<hit.x:
			hit=Vector4(ds,idx,t,1 if d.cross(dif)>=0 else -1)
	hit.x=sqrt(hit.x)
	return hit

func deck(hit:Vector4)->float:
	var line:=sections[int(hit.y)]
	var j:=intervals[int(hit.y)]
	return lerpf(line.points[j].y,line.points[j+1].y,hit.z)

func margin(hit:Vector4)->float:
	if hit.y<0:
		return INF
	var line:=sections[int(hit.y)]
	var j:=intervals[int(hit.y)]
	return hit.x-lerpf(line.outer(j,int(hit.w)),line.outer(j+1,int(hit.w)),hit.z)

func main_s(hit:Vector4)->float:
	if hit.y<0 or sections[int(hit.y)]!=main:
		return -1.0
	var i:=intervals[int(hit.y)]
	return lerpf(main.station[i],main.station[i+1],hit.z)

func path(line:Strip)->Path3D:
	var node:=Path3D.new()
	var curve:=Curve3D.new()
	curve.bake_interval=0.75
	var widths:=PackedFloat32Array()
	var distances:=PackedFloat32Array()
	var offsets:=PackedFloat32Array()
	var apron:=PackedVector2Array()
	if line==main:
		var origin:=row_plan(data.route[0])
		var best:=INF
		var k:=0
		for j:int in range(old_curve.point_count):
			var d:=plan(old_curve.get_point_position(j)).distance_to(origin)
			if d<best:
				best=d
				k=j
		var length:=0.0
		for j:int in range(k,0,-1):
			length+=plan(old_curve.get_point_position(j)).distance_to(plan(old_curve.get_point_position(j-1)))
		length+=plan(old_curve.get_point_position(0)).distance_to(SEAM)
		var travelled:=0.0
		for j:int in range(k,-1,-1):
			var p:=old_curve.get_point_position(j)
			if j<k:
				travelled+=plan(p).distance_to(plan(old_curve.get_point_position(j+1)))
			var s:=seam_station*travelled/length
			var pair:=section(s)
			curve.add_point(p)
			widths.append(pair.y-pair.x)
			distances.append(s)
			offsets.append(0.0)
			apron.append(Vector2.ZERO)
		previous_count=curve.point_count
	for i:int in range(line.points.size()):
		curve.add_point(line.points[i])
		widths.append(line.widths[i])
		distances.append(line.station[i])
		offsets.append(line.shift[i])
		apron.append(Vector2(line.left_apron[i],line.parking[i]))
	node.curve=curve
	node.set_meta("road_widths_m",widths)
	node.set_meta("chainage_m",distances)
	node.set_meta("axis_offsets_m",offsets)
	node.set_meta("extra_pavement_m",apron)
	if line==main:
		node.set_meta("existing_angustias_samples",previous_count)
		node.set_meta("measured_end_m",float(data.widths[-1][0]))
		node.set_meta("width_source","PNOA 2024-05, survey_20261227.json. Approximate, seam and STOP turn constrained")
	elif line.label=="QuayAccess":
		node.set_meta("measured_end_m",float(data.quay_widths[-1][0]))
		node.set_meta("width_source","PNOA 2024-05, pn13. Approximate from 29 m, roundabout connection retained")
	return node
