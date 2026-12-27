extends RefCounted
## Metric road paint rasterized from the PNOA digitisation. One mipmapped
## linear mask on the actual pavement: no floating paint, overlap, shadows
## or extra geometry. Generation only, never runs during gameplay.
const Parking=preload("res://tools/generate_time_bridge_parking.gd")
const REGION:=Rect2(180,-5,250,155)
const PPM:=24.0
# Local model uses the <=60 km/h templates in 8.2-IC (visual reference,
# not a certified survey or assertion of the actual speed limit).
const CENTRE_WIDTH:=0.10
const CENTRE_DASH:=2.0
const CENTRE_GAP:=5.5
const EDGE_WIDTH:=0.15
const GUIDE_DASH:=1.0
const GUIDE_GAP:=1.0
const STOP_WIDTH:=0.40
const HATCH_WIDTH:=0.40
const HATCH_GAP:=1.0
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

func _segment(a:Vector2,b:Vector2,width:float,value:float,clip:PackedVector2Array,square:=false)->void:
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
			if square:
				var along:float=(v-p).dot(delta.normalized())
				var across:float=absf((v-p).dot(delta.normalized().orthogonal()))
				d=maxf(across,maxf(radius-along,radius+along-delta.length()))
			_put(x,y,value*(1.0-smoothstep(radius-0.65,radius+0.65,d)),clip)

func stroke(a:Vector2,b:Vector2,width:=CENTRE_WIDTH,value:=1.0,clip:=PackedVector2Array(),square:=false)->void:
	var area:=road if clip.is_empty() else clip
	# Split only the raster work bounds, not the paint geometry. A max
	# coverage union creates one continuous stroke across every bend.
	if square: _segment(a,b,width,value,area,true);return
	var n:=maxi(1,ceili(a.distance_to(b)/1.0))
	for i:int in range(n):_segment(a.lerp(b,float(i)/n),a.lerp(b,float(i+1)/n),width,value,area)

func polyline(path:PackedVector2Array,width:=CENTRE_WIDTH,dash:=0.0,gap:=0.0,gate_aware:=false)->void:
	var total:=0.0
	for i:int in range(path.size()-1):
		var a:=path[i];var b:=path[i+1];var l:=a.distance_to(b)
		if l<0.00001:continue
		if gate_aware:
			var n:=maxi(1,ceili(l/0.25))
			for j:int in range(n):
				var p:=a.lerp(b,float(j)/n);var q:=a.lerp(b,float(j+1)/n)
				var in_gate:=Geometry2D.is_point_in_polygon((p+q)*0.5,gate)
				if not in_gate or fmod(total+l*j/n,GUIDE_DASH+GUIDE_GAP)<GUIDE_DASH:stroke(p,q,width,1.0,PackedVector2Array(),in_gate)
		elif dash>0.0:
			var cursor:=0.0;var period:=dash+gap
			while cursor<l-0.00001:
				var phase:=fmod(total+cursor,period)
				var end:=minf(l,cursor+(dash-phase if phase<dash else period-phase))
				if end-cursor<0.00001:end=minf(l,cursor+0.0001)
				if phase<dash:stroke(a.lerp(b,cursor/l),a.lerp(b,end/l),width,1.0,PackedVector2Array(),true)
				cursor=end
		else:stroke(a,b,width)
		total+=l

func outline(poly:PackedVector2Array,width:=0.15)->void:
	var path:=poly.duplicate();path.append(poly[0]);polyline(path,width)

func fill(poly:PackedVector2Array,value:=1.0)->void:
	var lo:=_pixel(poly[0]);var hi:=lo
	for p:Vector2 in poly:
		lo=lo.min(_pixel(p));hi=hi.max(_pixel(p))
	for y:int in range(maxi(0,floori(lo.y)-1),mini(image.get_height(),ceili(hi.y)+2)):
		for x:int in range(maxi(0,floori(lo.x)-1),mini(image.get_width(),ceili(hi.x)+2)):
			var p:=REGION.position+(Vector2(x,y)+Vector2(0.5,0.5))/PPM
			var inside:=Geometry2D.is_point_in_polygon(p,poly)
			var closest:=INF
			for i:int in range(poly.size()):
				closest=minf(closest,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
			var signed_distance:=closest if inside else -closest
			_put(x,y,value*smoothstep(-0.65/PPM,0.65/PPM,signed_distance),road)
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

# Shapes are authored in metric local coordinates: +Y is the direction
# of travel, +X the driver's right. The vertices are not texture assets.
static func straight_arrow()->PackedVector2Array:
	return PackedVector2Array([Vector2(-0.075,-2.5),Vector2(0.075,-2.5),Vector2(0.075,0.5),Vector2(0.375,0.5),Vector2(0,2.5),Vector2(-0.375,0.5),Vector2(-0.075,0.5)])

static func yield_shape()->Array[PackedVector2Array]:
	# M-6.5 1.2 x 3.6 m; 0.6 m wide base, 0.15 m sides.
	# The narrow tip faces the driver (negative travel direction).
	var a:=Vector2(-0.6,1.8);var b:=Vector2(0.6,1.8);var c:=Vector2(0,-1.8)
	var inner_a:=Vector2(-0.348,1.2);var inner_b:=Vector2(0.348,1.2);var inner_c:=Vector2(0,-0.895)
	return [PackedVector2Array([a,b,inner_b,inner_a]),PackedVector2Array([a,inner_a,inner_c,c]),PackedVector2Array([b,c,inner_c,inner_b])]

func orient(shape:PackedVector2Array,center:Vector2,forward:Vector2)->PackedVector2Array:
	var f:=forward.normalized();var r:=Vector2(-f.y,f.x)
	var out:=PackedVector2Array()
	for p:Vector2 in shape:out.append(center+r*p.x+f*p.y)
	return out

func arrow(center:Vector2,forward:Vector2,turn:=0)->void:
	fill(orient(straight_arrow(),center,forward))
	if turn == -1:
		# Combined straight/left marking visible in A315. Original metric geometry.
		var lateral:=PackedVector2Array([Vector2(0,-0.40),Vector2(-0.88,0.65),Vector2(-1.25,0.65),Vector2(-1.25,0.23),Vector2(-2.2,0.80),Vector2(-1.25,1.37),Vector2(-1.25,0.95),Vector2(-0.73,0.95),Vector2(0.08,-0.15)])
		fill(orient(lateral,center,forward))

func yield_mark(center:Vector2,forward:Vector2)->void:
	for part:PackedVector2Array in yield_shape():fill(orient(part,center,forward))

func stop_word(center:Vector2,forward:Vector2)->void:
	# M-6.4 elongated 2.09 by 1.6 m stencil, with curved S/O/P and
	# open counters. Constructed from simple original line/arc geometry.
	var f:=forward.normalized();var r:=Vector2(-f.y,f.x)
	var glyphs:=[PackedVector2Array([Vector2(0.17,0.54),Vector2(0.10,0.72),Vector2(-0.12,0.72),Vector2(-0.2,0.48),Vector2(-0.10,0.15),Vector2(0.12,-0.12),Vector2(0.20,-0.45),Vector2(0.12,-0.72),Vector2(-0.11,-0.72),Vector2(-0.19,-0.53)]),PackedVector2Array([Vector2(-0.20,0.71),Vector2(0.20,0.71)]),PackedVector2Array(),PackedVector2Array([Vector2(-0.2,-0.72),Vector2(-0.2,0.72),Vector2(0.05,0.72),Vector2(0.18,0.48),Vector2(0.17,0.21),Vector2(0.04,0.06),Vector2(-0.2,0.06)])]
	var oval:=PackedVector2Array()
	for i:int in range(25):
		var angle:=TAU*i/24.0
		oval.append(Vector2(cos(angle)*0.20,sin(angle)*0.72))
	glyphs[2]=oval
	for i:int in range(4):
		var origin:=center+r*((i-1.5)*0.53)
		polyline(orient(glyphs[i],origin,f),0.17)
		if i==1:stroke(origin-f*0.72,origin+f*0.71,0.17)

func hatch_island(island:PackedVector2Array,axis:Vector2)->void:
	# M-7.2B divergent channelisation: symmetric 2:1 chevrons,
	# with 40 cm paint and 1 m gaps measured perpendicular to each arm.
	# Evaluate only within the surveyed island; no world mesh is added.
	var f:=axis.normalized();var r:=Vector2(-f.y,f.x)
	var box:=Rect2(island[0],Vector2.ZERO)
	for p:Vector2 in island:box=box.expand(p)
	var lo:=_pixel(box.position).floor();var hi:=_pixel(box.end).ceil()
	var center:=box.get_center();var period:=HATCH_WIDTH+HATCH_GAP
	for y:int in range(int(lo.y),int(hi.y)+1):
		for x:int in range(int(lo.x),int(hi.x)+1):
			var p:=REGION.position+(Vector2(x,y)+Vector2(0.5,0.5))/PPM
			var v:=p-center
			var d:=(v.dot(f)-2.0*absf(v.dot(r)))/sqrt(5.0)
			var distance:=absf(fposmod(d+period*0.5,period)-period*0.5)
			_put(x,y,1.0-smoothstep(HATCH_WIDTH*0.5-0.65/PPM,HATCH_WIDTH*0.5+0.65/PPM,distance),island)
	outline(island,0.10)

func rounded_path(path:PackedVector2Array)->PackedVector2Array:
	if path.size()<3:return path
	var out:=PackedVector2Array([path[0]])
	for i:int in range(1,path.size()-1):
		var corner:=path[i]
		var distance:=minf(1.0,minf(corner.distance_to(path[i-1]),corner.distance_to(path[i+1]))*0.3)
		var a:=corner.move_toward(path[i-1],distance)
		var b:=corner.move_toward(path[i+1],distance)
		for j:int in range(7):
			var t:=float(j)/6.0
			out.append(a.lerp(corner,t).lerp(corner.lerp(b,t),t))
	out.append(path[-1]);return out
func priority_mark(item:Dictionary)->void:
	var f:=points([item.aim])[0]-points([item.centre])[0]
	var center:=points([item.centre])[0]
	var bar:=points(item.bar)
	if item.kind=="stop":
		stop_word(center,f)
		stroke(bar[0],bar[1],STOP_WIDTH,1.0,PackedVector2Array(),true)
	else:
		yield_mark(center,f)
		polyline(bar,STOP_WIDTH,0.8,0.4)
func generate(main_start:Vector2,main_end:Vector2)->ImageTexture:
	var west:=PackedVector2Array([road[0]]);west.append_array(points(data.south_west_edge))
	var north:=points(data.branch_north_edge)
	north.append(road[data.south_west_edge.size()+data.branch_north_edge.size()+1])
	var east:=PackedVector2Array([road[data.south_west_edge.size()+data.branch_north_edge.size()+2]])
	east.append_array(points(data.north_east_edge));east.append(road[-1])
	for edge:PackedVector2Array in [west,north,east]:polyline(rounded_path(inset(edge,0.16)),EDGE_WIDTH,0,0,true)
	polyline(rounded_path(points(data.branch_dashes)),CENTRE_WIDTH,CENTRE_DASH,CENTRE_GAP)
	var main:=points(data.main_center);main[0]=main_start;main[-1]=main_end
	polyline(rounded_path(main),CENTRE_WIDTH)
	polyline(rounded_path(points(data.main_merge)),CENTRE_WIDTH,GUIDE_DASH,GUIDE_GAP)

	if data.has("hatch_traces"):
		var island:=points(data.island)
		for trace:Array in data.hatch_traces:
			var line:=points(trace)
			for i:int in range(line.size()-1):stroke(line[i],line[i+1],0.30,1.0,island)
		outline(island,0.10)
	else:hatch_island(points(data.island),Vector2(0.12,-1.0))
	for approach:Dictionary in data.priority_markings:priority_mark(approach)
	# Positions traced in the junction's channelisation. Directional lane
	# guidance points along the actual road arms.
	for item:Dictionary in data.arrows:
		var p:=points([item.centre])[0]
		var d:=points([item.aim])[0]-p
		arrow(p,d,int(item.get("turn",0)))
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
