extends RefCounted
## Metric road paint rasterized from the PNOA digitisation. One mipmapped
## linear mask on the actual pavement: no floating paint, overlap, shadows
## or extra geometry. Generation only, never runs during gameplay.
const Parking=preload("res://tools/generate_time_bridge_parking.gd")
const REGION:=Rect2(180,-5,250,155)
const PPM:=24.0
const WHITE:=1.0
var image:Image
var road:PackedVector2Array
var plaza:PackedVector2Array
var gate:PackedVector2Array
var data:Dictionary

func prepare(layout:Dictionary, asphalt:PackedVector2Array, square:PackedVector2Array)->void:
	data=layout;road=asphalt;plaza=square;gate=Parking.plan_points(data.gate)
	image=Image.create(int(REGION.size.x*PPM),int(REGION.size.y*PPM),false,Image.FORMAT_R8)
	image.fill(Color.BLACK)

func points(rows:Array)->PackedVector2Array:return Parking.plan_points(rows)

func _pixel(p:Vector2)->Vector2:return (p-REGION.position)*PPM

func _put(x:int,y:int,value:float,clip:PackedVector2Array)->void:
	if value<=0.0:return
	var p:=REGION.position+(Vector2(x,y)+Vector2(0.5,0.5))/PPM
	if not Geometry2D.is_point_in_polygon(p,clip):return
	var old:=image.get_pixel(x,y).r
	if value>old:image.set_pixel(x,y,Color(value,0,0))

func _segment(a:Vector2,b:Vector2,width:float,value:float,clip:PackedVector2Array)->void:
	var p:=_pixel(a);var q:=_pixel(b)
	var delta:=q-p
	if delta.length_squared()<0.000001:return
	var radius:=width*PPM*0.5
	var lo:=(p.min(q)-Vector2.ONE*(radius+1.0)).floor()
	var hi:=(p.max(q)+Vector2.ONE*(radius+1.0)).ceil()
	for y:int in range(maxi(0,int(lo.y)),mini(image.get_height(),int(hi.y)+1)):
		for x:int in range(maxi(0,int(lo.x)),mini(image.get_width(),int(hi.x)+1)):
			var v:=Vector2(x,y)+Vector2(0.5,0.5)
			var u:=clampf((v-p).dot(delta)/delta.length_squared(),0.0,1.0)
			var d:=v.distance_to(p+delta*u)
			_put(x,y,value*(1.0-smoothstep(radius-0.65,radius+0.65,d)),clip)

func stroke(a:Vector2,b:Vector2,width:=0.13,value:=1.0,clip:=PackedVector2Array())->void:
	var area:=road if clip.is_empty() else clip
	# Split only the raster work bounds, not the paint geometry. A max
	# coverage union creates one continuous stroke across every bend.
	var n:=maxi(1,ceili(a.distance_to(b)/1.0))
	for i:int in range(n):_segment(a.lerp(b,float(i)/n),a.lerp(b,float(i+1)/n),width,value,area)

func polyline(path:PackedVector2Array,width:=0.13,dash:=0.0,gap:=0.0,gate_aware:=false)->void:
	var total:=0.0
	for i:int in range(path.size()-1):
		var a:=path[i];var b:=path[i+1];var l:=a.distance_to(b)
		if l<0.00001:continue
		if gate_aware:
			var n:=maxi(1,ceili(l/0.25))
			for j:int in range(n):
				var p:=a.lerp(b,float(j)/n);var q:=a.lerp(b,float(j+1)/n)
				var in_gate:=Geometry2D.is_point_in_polygon((p+q)*0.5,gate)
				if not in_gate or fmod(total+l*j/n,2.0)<0.85:stroke(p,q,width)
		elif dash>0.0:
			var cursor:=0.0;var period:=dash+gap
			while cursor<l-0.00001:
				var phase:=fmod(total+cursor,period)
				var end:=minf(l,cursor+(dash-phase if phase<dash else period-phase))
				if end-cursor<0.00001:end=minf(l,cursor+0.0001)
				if phase<dash:stroke(a.lerp(b,cursor/l),a.lerp(b,end/l),width)
				cursor=end
		else:stroke(a,b,width)
		total+=l

func outline(poly:PackedVector2Array,width:=0.15)->void:
	var path:=poly.duplicate();path.append(poly[0]);polyline(path,width)

func fill(poly:PackedVector2Array,value:=1.0)->void:
	var lo:=_pixel(poly[0]);var hi:=lo
	for p:Vector2 in poly:
		lo=lo.min(_pixel(p));hi=hi.max(_pixel(p))
	for y:int in range(maxi(0,floori(lo.y)),mini(image.get_height(),ceili(hi.y)+1)):
		for x:int in range(maxi(0,floori(lo.x)),mini(image.get_width(),ceili(hi.x)+1)):
			var p:=REGION.position+(Vector2(x,y)+Vector2(0.5,0.5))/PPM
			if Geometry2D.is_point_in_polygon(p,poly):_put(x,y,value,road)
	outline(poly,0.035)

func inset(path:PackedVector2Array,amount:float)->PackedVector2Array:
	var result:=PackedVector2Array()
	var normals:=PackedVector2Array()
	for i:int in range(path.size()-1):
		var a:=path[i];var b:=path[i+1]
		var n:=(b-a).normalized().orthogonal()
		if not Geometry2D.is_point_in_polygon((a+b)*0.5+n*0.22,road):n=-n
		normals.append(n)
	for i:int in range(path.size()):
		var a:=normals[maxi(0,i-1)];var b:=normals[mini(normals.size()-1,i)]
		var bis:=(a+b).normalized()
		if bis.is_zero_approx():bis=b
		result.append(path[i]+bis*amount/maxf(0.55,bis.dot(b)))
	return result

func arrow(center:Vector2,forward:Vector2,turn:=0)->void:
	var f:=forward.normalized();var r:=f.orthogonal()
	# Standard broad shaft and a solid triangular arrowhead; for the
	# observed turning arrows use the branch direction, not a random arrow.
	var stem:=0.21;var start:=center-f*1.35
	var bend:=center+f*0.33
	var end:=center+f*1.65 if turn==0 else bend+(r*float(turn)+f*0.48).normalized()*1.25
	var dir:=(end-bend).normalized();var side:=dir.orthogonal()
	stroke(start,bend,stem)
	stroke(bend,end-dir*0.70,stem)
	fill(PackedVector2Array([end,end-dir*0.83+side*0.47,end-dir*0.83-side*0.47]))

func generate(main_start:Vector2,main_end:Vector2)->ImageTexture:
	var west:=PackedVector2Array([road[0]]);west.append_array(points(data.south_west_edge))
	var north:=points(data.branch_north_edge)
	north.append(road[data.south_west_edge.size()+data.branch_north_edge.size()+1])
	var east:=PackedVector2Array([road[data.south_west_edge.size()+data.branch_north_edge.size()+2]])
	east.append_array(points(data.north_east_edge));east.append(road[-1])
	for edge:PackedVector2Array in [west,north,east]:polyline(inset(edge,0.16),0.14,0,0,true)
	polyline(points(data.branch_dashes),0.13,2.15,3.0)
	var main:=points(data.main_center);main[0]=main_start;main[-1]=main_end
	polyline(main,0.14)
	polyline(points(data.main_merge),0.13,1.85,2.45)
	outline(points(data.island),0.18)
	var island:=points(data.island)
	for row:Array in data.hatch_lines:
		var path:=points(row)
		for i:int in range(path.size()-1):stroke(path[i],path[i+1],0.27,1.0,island)
	for row:Array in data.yield_markings:outline(points(row),0.28)
	var stop:=points(data.stop_line)
	stroke(stop[0],stop[1],0.35)
	# Positions traced in the junction's channelisation. Split-arrow lane
	# guidance points along the actual road arms.
	for item:Dictionary in data.arrows:
		var p:=points([item.centre])[0]
		var d:=points([item.aim])[0]-p
		arrow(p,d,int(item.turn))
	# Existing paved plaza joints stay part of the same surface mask;
	# unlike paint ribbons they cannot flicker or cast shadows.
	var box:=Rect2(plaza[0],Vector2.ZERO)
	for p:Vector2 in plaza:box=box.expand(p)
	for x:int in range(ceili(box.position.x/3)*3,ceili(box.end.x),3):
		stroke(Vector2(x,box.position.y),Vector2(x,box.end.y),0.065,0.28,plaza)
	for z:int in range(ceili(box.position.y/3)*3,ceili(box.end.y),3):
		stroke(Vector2(box.position.x,z),Vector2(box.end.x,z),0.065,0.28,plaza)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
