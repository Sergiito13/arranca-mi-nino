extends RefCounted
## Regrade only touched tiles, reusing the original triangulation and visual
## chunks. The unmodified resources are retained for subsequent offline bakes.
const Network=preload("res://tools/generate_time_port_network.gd")
const PlantPatch=preload("res://game/world/subida_al_time/plant_patch.gd")
var net:Network
var write:Callable
var collision:Callable
var parent:Node
var moved:={}
var count:=0
var triangles:=0
var occupied:={}
var sand:=PackedVector2Array()
var channel:=PackedVector2Array()
var coastal_surfaces: Array[Dictionary] = []
var hatch_outline := PackedVector2Array()
var hatch_bounds := Rect2()

func bake(network:Network,map:MapRoot,save:Callable,add_collision:Callable,group:Node)->void:
	net=network
	write=save
	collision=add_collision
	parent=group
	var surface_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game/world/subida_al_time/port/surface_landcover.json"))
	for row: Dictionary in surface_data.polygons:
		var outline := PackedVector2Array()
		for point: Array in row.points: outline.append(Network.row_plan(point))
		if row.kind=="marina_hatch":
			hatch_outline=outline
			hatch_bounds=Rect2(outline[0],Vector2.ZERO)
			for q:Vector2 in outline: hatch_bounds=hatch_bounds.expand(q)
		else: coastal_surfaces.append({"kind":row.kind,"outline":outline})
	for p:Array in net.data.channel.points:
		channel.append(Network.row_plan(p))
	# In the original database the only closed water in this 420 m
	# grouping is OSM 239193217. Its intermittent tag did not survive
	# the old pond importer. Omit that mesh, never flatten the channel.
	var water:=map.get_node_or_null("Geometry/Props/Ponds_28_32")
	if water is MeshInstance3D and net.data.channel.intermittent and water.mesh.get_aabb().size.x>700:
		water.free()
	for row:Dictionary in net.data.lines:
		if int(row.id)==104068673:
			for p:Array in row.points.slice(0,9):
				sand.append(Network.row_plan(p))
			sand.append_array([Vector2(-843,1362),Vector2(-827,1311),Vector2(-900,1238),Vector2(-994,1145)])
	for tile:Node in map.get_node("Geometry/Terrain").get_children():
		if not tile.name.begins_with("Dem_"):
			continue
		var visuals:Array[MeshInstance3D]=[]
		if tile is MeshInstance3D:
			visuals.append(tile)
		for child:Node in tile.get_children():
			if child is MeshInstance3D:
				visuals.append(child)
		var existing:={}
		var extra:=PackedVector3Array()
		var shape:=tile.get_node_or_null("Collision") as CollisionShape3D
		if shape and overlaps(visuals):
			update_shape(shape,existing,"Puerto_"+str(tile.name)+"_OriginalCollision")
		for visual:MeshInstance3D in visuals:
			if touches(visual):
				update_tile(visual,existing,extra,"Puerto_"+str(tile.name)+"_"+str(visual.name))
		if not extra.is_empty():
			triangles+=extra.size()/3
			collision.call(parent,"PortSoil_"+str(tile.name),WorldLayers.TERRAIN,extra)
	clear_road(map)
	print("Puerto terrain: ",count," visual chunks, ",triangles," new collision triangles")

func overlaps(nodes:Array[MeshInstance3D])->bool:
	for visual:MeshInstance3D in nodes:
		if touches(visual):
			return true
	return false

func touches(visual:MeshInstance3D)->bool:
	var bb:=visual.mesh.get_aabb()
	var plan:=Rect2(Network.plan(bb.position),Network.plan(bb.size))
	return plan.intersects(Rect2(-1050,85,1270,1820))

func grade(q:Vector2,y:float,hit:Vector4)->float:
	var gap:=net.margin(hit)
	if gap>11 or q.x>192:
		return y
	var h:=net.deck(hit)
	var target:=h-0.37-maxf(0.0,gap)*0.115
	var s:=net.main_s(hit)
	for span:Vector2 in net.bridges:
		if s>span.x and s<span.y:
			target=minf(y,h-1.24)
	# Let the ravine fall away from the downstream parapet.
	if hit.w<0 and s>334 and s<985 and gap>1.0:
		target=minf(target,y+maxf(0,6.7-gap)*0.45)
	return lerpf(target,y,smoothstep(6.8,11,gap))

func surface(q:Vector2)->float:
	return grade(q,net.dem(q),net.nearest(q))

func vertex(v:Vector3)->Vector3:
	if not moved.has(v):
		var q:=Network.plan(v)
		moved[v]=Network.xyz(q,grade(q,v.y,net.nearest(q)))
	return moved[v]

func key(a:Vector3,b:Vector3,c:Vector3)->Vector2i:
	return Vector2i((Network.plan(a+b+c)*100.0).round())

func original(node:Node,resource:Resource)->Resource:
	if node.has_meta("port_original"):
		return load(node.get_meta("port_original"))
	return resource

func update_shape(node:CollisionShape3D,existing:Dictionary,label:String)->void:
	var source:=original(node,node.shape) as ConcavePolygonShape3D
	var data:=source.get_faces()
	var changed:=false
	for i:int in range(0,data.size(),3):
		existing[key(data[i],data[i+1],data[i+2])]=true
		for j:int in range(i,i+3):
			var p:=vertex(data[j])
			if p!=data[j]:
				changed=true
				data[j]=p
	if changed:
		var shape:=ConcavePolygonShape3D.new()
		shape.backface_collision=true
		shape.set_faces(data)
		write.call(shape,label)
		node.set_meta("port_original",source.resource_path)
		node.shape=shape
	else:
		node.shape=source

func update_tile(node:MeshInstance3D,existing:Dictionary,extra:PackedVector3Array,label:String)->void:
	var source:=original(node,node.mesh) as ArrayMesh
	var arrays:=source.surface_get_arrays(0)
	var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var changed:=false
	var visual_bounds:=source.get_aabb()
	var has_hatch:=Rect2(Network.plan(visual_bounds.position),Network.plan(visual_bounds.size)).intersects(hatch_bounds)
	changed=changed or has_hatch
	var moved_ids:={}
	for i:int in range(verts.size()):
		var v:=verts[i]
		var q:=Network.plan(v)
		var hit:=net.nearest(q)
		var s:=net.main_s(hit)
		var p:=Network.xyz(q,grade(q,v.y,hit))
		if p!=v:
			verts[i]=p
			moved_ids[i]=Vector3.ZERO
			changed=true
		var coastal := ""
		for area: Dictionary in coastal_surfaces:
			if Geometry2D.is_point_in_polygon(q,area.outline): coastal=area.kind
		var floodplain:=s>334 and s<1660 and hit.w<0 and hit.x>5.4 and hit.x<34.0 and v.y<net.deck(hit)+0.3
		if coastal=="volcanic_sand" and v.y+Network.DATUM<10.0:
			colors[i]=Color("39383b").lerp(Color("56514d"),smoothstep(0.0,5.0,v.y+Network.DATUM))
			changed=true
		elif coastal=="marina_concrete":
			colors[i]=Color("b2aaa0")
			changed=true
		elif coastal=="marina_asphalt":
			colors[i]=Color("535055")
			changed=true
		elif floodplain or (q.y>495 and q.y<1410 and q.x< -120 and Geometry2D.is_point_in_polygon(q,channel)):
			colors[i]=Color("998c7a").lerp(Color("675f57"),0.4+0.23*sin(q.x+q.y))
			changed=true
		elif q.x< -820 and Geometry2D.is_point_in_polygon(q,sand):
			colors[i]=Color("564e49").lerp(Color("78716c"),smoothstep(0.0,4.0,v.y+Network.DATUM))
			changed=true
	for i:int in range(0,idx.size(),3):
		var a:=verts[idx[i]]
		var b:=verts[idx[i+1]]
		var c:=verts[idx[i+2]]
		var mid:=Network.plan((a+b+c)/3.0)
		if net.nearest(mid).x<=23.0 and not existing.has(key(a,b,c)):
			extra.append_array([a,b,c])
		for j:int in range(i,i+3):
			if moved_ids.has(idx[j]):
				moved_ids[idx[j]]+=(c-a).cross(b-a)
	if not changed:
		if node.has_meta("port_original"):
			node.remove_meta("port_original")
		node.mesh=source
		return
	for j:int in moved_ids:
		normals[j]=moved_ids[j].normalized()
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material:=source.surface_get_material(0)
	if has_hatch:
		var local_material:=material.duplicate() as ShaderMaterial
		local_material.set_shader_parameter("hatch_count",hatch_outline.size())
		var padded:=hatch_outline.duplicate();padded.resize(12)
		local_material.set_shader_parameter("hatch_outline",padded)
		material=local_material
	mesh.surface_set_material(0,material)
	write.call(mesh,label)
	node.set_meta("port_original",source.resource_path)
	node.mesh=mesh
	count+=1

func reserve(q:Vector2)->void:
	occupied[Vector2i((q/2.8).floor())]=true

func clear_road(map:MapRoot)->void:
	var dropped:=0
	for group:Node in map.get_node("Geometry/Props").get_children():
		if group.name=="Puerto":
			continue
		for patch:Node in group.get_children():
			if not patch is PlantPatch:
				continue
			var keep:Array[Transform3D]=[]
			for t:Transform3D in patch.placements:
				var q:=Network.plan(t.origin)
				if net.margin(net.nearest(q))<1.8:
					dropped+=1
					continue
				reserve(q)
				keep.append(t)
			if keep.size()!=patch.placements.size():
				patch.placements=keep
	print("Puerto removed intersecting original plant placements: ",dropped)
