extends SceneTree
## Deterministic, offline reconstruction from the approved geographic manifest.
## Run with Godot --headless --path . --script res://tools/generate_time_map.gd
const MeshBuilder = preload("res://tools/diorama_mesh_builder.gd")
const MAP_DIR: String = "res://game/world/subida_al_time/"
const DATA: String = MAP_DIR + "manifiesto-mapa.json"
const ROAD_HALF: float = 4.1
const SHOULDER: float = 1.65
const STEP: float = 2.0
const GRID_STEP: float = 3.0
const BUCKET: float = 48.0
const ROAD_MARGIN: float = 12.0
const BLEND_DISTANCE: float = 40.0
const MAX_GRADE: float = 0.18
const SOURCE_SPAWN_INDEX: int = 234
const SEA_COLOR := Color("#176b99")
const ROAD_COLOR := Color("#45505a")
const SHOULDER_COLOR := Color("#75695b")
const ROAD_MARK := Color("#dfb545")
const ROAD_EDGE := Color("#e9e3ce")
var _root: MapRoot
var _manifest: MapManifest
var _data: Dictionary
var _points := PackedVector3Array()
var _distances := PackedFloat32Array()
var _source := PackedVector3Array()
var _rights := PackedVector3Array()
var _buckets: Dictionary = {}
var _grid_min := Vector2.ZERO
var _grid_max := Vector2.ZERO
var _grid_width: int
var _grid_depth: int
var _heights := PackedFloat32Array()
var _source_bounds := Rect2()
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _material := StandardMaterial3D.new()
var _mesh_dir: String = MAP_DIR + "generated/"
var _terrain_group: Node3D
var _road_group: Node3D
var _build_group: Node3D
var _prop_group: Node3D

func _initialize() -> void:
	call_deferred("_generate")

func _generate() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not parsed is Dictionary:
		push_error("Missing or invalid map manifest"); quit(1); return
	_data = parsed
	_manifest = load(MAP_DIR + "manifest.tres") as MapManifest
	if _manifest == null or _data["road_points"].size() < 2:
		push_error("Invalid geographic source"); quit(1); return
	_rng.seed = 42027
	_noise.seed = 42027
	_noise.frequency = 0.022
	_noise.fractal_octaves = 3
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.94
	_material.resource_name = "Diorama vertex colours"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_mesh_dir))
	_prepare_road()
	_prepare_bounds()
	_build_height_grid()
	_root = MapRoot.new()
	_root.name = "SubidaAlTime"
	_root.manifest = _manifest
	var geometry: Node3D = _group(_root,"Geometry")
	_terrain_group = _group(geometry,"Terrain")
	_road_group = _group(geometry,"Roads")
	_build_group = _group(geometry,"Buildings")
	_prop_group = _group(geometry,"Props")
	_build_terrain()
	_build_road()
	_build_houses()
	_build_vegetation()
	_build_ocean()
	_build_markers()
	var errors: PackedStringArray = _root.validation_errors()
	if not errors.is_empty():
		push_error(str(errors)); _root.free(); quit(1); return
	var scene := PackedScene.new()
	var result: Error = scene.pack(_root)
	if result == OK:
		result = ResourceSaver.save(scene,MAP_DIR+"subida_al_time.tscn")
	print("Generated geographic scene: %d route samples, %.1f game metres, %dx%d terrain grid" % [_points.size(),_distances[-1],_grid_width,_grid_depth])
	_root.free()
	quit(0 if result == OK else 1)

func _scaled(x: float, north: float, elevation: float) -> Vector3:
	return Vector3(x,elevation-_manifest.origin_elevation_m,-north)*_manifest.scale_factor

func _prepare_road() -> void:
	for row: Array in _data["road_points"]:
		_source.append(_scaled(float(row[0]),float(row[1]),float(row[2])))
	# Round corners by at most 1.1 game metres; preserve all source segments,
	# never replace the real alignment with a fictional route.
	var rounded := PackedVector3Array()
	rounded.append(_source[0])
	for i: int in range(1,_source.size()-1):
		var center: Vector3 = _source[i]
		var before: Vector3 = _source[i-1]
		var after: Vector3 = _source[i+1]
		var incoming: float = Vector2(center.x-before.x,center.z-before.z).length()
		var outgoing: float = Vector2(after.x-center.x,after.z-center.z).length()
		var trim: float = minf(1.1,minf(incoming,outgoing)*0.28)
		if trim < 0.01:
			rounded.append(center); continue
		var a: Vector3 = center.lerp(before,trim/incoming)
		var b: Vector3 = center.lerp(after,trim/outgoing)
		rounded.append(a)
		rounded.append(a.lerp(center,0.5).lerp(center.lerp(b,0.5),0.5))
		rounded.append(b)
	rounded.append(_source[-1])
	# Uniform sampling, followed by height-only smoothing of the noisy DEM
	# (many neighbouring source elevations jump tens of metres).
	_points.append(rounded[0])
	var carried: float = 0.0
	for i: int in range(rounded.size()-1):
		var a: Vector3 = rounded[i]
		var b: Vector3 = rounded[i+1]
		var length: float = Vector2(b.x-a.x,b.z-a.z).length()
		if length < 0.001: continue
		var at: float = STEP-carried
		while at < length:
			_points.append(a.lerp(b,at/length))
			at += STEP
		carried = length-(at-STEP)
	if Vector2(_points[-1].x-rounded[-1].x,_points[-1].z-rounded[-1].z).length() > 0.2:
		_points.append(rounded[-1])
	var raw: PackedVector3Array = _points.duplicate()
	for i: int in range(_points.size()):
		var h: float = 0.0
		var weight: float = 0.0
		for j: int in range(maxi(0,i-18),mini(_points.size(),i+19)):
			var w: float = float(19-absi(i-j))
			h += raw[j].y*w; weight += w
		_points[i].y = h/weight
	# Forward/backward grade limits, then a short moving average. This
	# generalises noisy vertical sampling, not the geographic XY alignment.
	for iteration: int in range(3):
		for i: int in range(1,_points.size()):
			var spacing: float = Vector2(_points[i].x-_points[i-1].x,_points[i].z-_points[i-1].z).length()
			_points[i].y = clampf(_points[i].y,_points[i-1].y-MAX_GRADE*spacing,_points[i-1].y+MAX_GRADE*spacing)
		for i: int in range(_points.size()-2,-1,-1):
			var spacing: float = Vector2(_points[i].x-_points[i+1].x,_points[i].z-_points[i+1].z).length()
			_points[i].y = clampf(_points[i].y,_points[i+1].y-MAX_GRADE*spacing,_points[i+1].y+MAX_GRADE*spacing)
	for i: int in range(_points.size()):
		var a: Vector3 = _points[maxi(i-1,0)]
		var b: Vector3 = _points[mini(i+1,_points.size()-1)]
		var tangent: Vector3 = Vector3(b.x-a.x,0,b.z-a.z).normalized()
		_rights.append(Vector3(-tangent.z,0,tangent.x))
		_distances.append(0.0 if i==0 else _distances[-1]+Vector2(_points[i].x-a.x,_points[i].z-a.z).length())
		if i == _points.size()-1: continue
		var cell: Vector2i = _bucket(_points[i])
		if not _buckets.has(cell): _buckets[cell] = []
		_buckets[cell].append(i)

func _bucket(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x/BUCKET),floori(p.z/BUCKET))

func _nearest(x: float,z: float) -> Vector3:
	# Return distance, interpolated road surface elevation, segment index.
	var cell: Vector2i = Vector2i(floori(x/BUCKET),floori(z/BUCKET))
	var best: float = INF
	var height: float = 0.0
	var segment: int = -1
	var p := Vector2(x,z)
	for dz: int in range(-1,2):
		for dx: int in range(-1,2):
			for i: int in _buckets.get(cell+Vector2i(dx,dz),[]):
				var a := Vector2(_points[i].x,_points[i].z)
				var b := Vector2(_points[i+1].x,_points[i+1].z)
				var ab: Vector2 = b-a
				var t: float = clampf((p-a).dot(ab)/maxf(0.0001,ab.length_squared()),0.0,1.0)
				var distance: float = p.distance_squared_to(a+ab*t)
				if distance < best:
					best = distance; height = lerpf(_points[i].y,_points[i+1].y,t); segment = i
	return Vector3(sqrt(best),height,float(segment))

func _prepare_bounds() -> void:
	var bounds: Array = _data["bounds_latlon"]
	var factor: float = _manifest.scale_factor
	var lon_m: float = 111320.0*cos(deg_to_rad(_manifest.origin_latitude_deg))*factor
	var lat_m: float = 110540.0*factor
	var x_min: float = (float(bounds[1])-_manifest.origin_longitude_deg)*lon_m
	var x_max: float = (float(bounds[3])-_manifest.origin_longitude_deg)*lon_m
	var z_min: float = -(float(bounds[2])-_manifest.origin_latitude_deg)*lat_m
	var z_max: float = -(float(bounds[0])-_manifest.origin_latitude_deg)*lat_m
	_source_bounds = Rect2(x_min,z_min,x_max-x_min,z_max-z_min)
	_grid_min = _source_bounds.position
	_grid_max = _source_bounds.end
	for p: Vector3 in _points:
		_grid_min = _grid_min.min(Vector2(p.x-100,p.z-100))
		_grid_max = _grid_max.max(Vector2(p.x+100,p.z+100))
	for building: Dictionary in _data["buildings"]:
		for v: Array in building["footprint_m"]:
			var p: Vector3 = _scaled(v[0],v[1],0)
			_grid_min = _grid_min.min(Vector2(p.x-8,p.z-8)); _grid_max = _grid_max.max(Vector2(p.x+8,p.z+8))
	_grid_min = (_grid_min/GRID_STEP).floor()*GRID_STEP
	_grid_max = (_grid_max/GRID_STEP).ceil()*GRID_STEP
	_grid_width = roundi((_grid_max.x-_grid_min.x)/GRID_STEP)+1
	_grid_depth = roundi((_grid_max.y-_grid_min.y)/GRID_STEP)+1

func _raw_height(x: float,z: float) -> float:
	var grid: int = int(_data["terrain"]["grid"])
	var source: Array = _data["terrain"]["elevations_m"]
	var uv: Vector2 = (Vector2(x,z)-_source_bounds.position)/_source_bounds.size
	# Original grid rows are south to north; clamp outside surveyed data.
	var u: float = clampf(uv.x,0,1)*float(grid-1)
	var v: float = clampf(1.0-uv.y,0,1)*float(grid-1)
	var ix: int = mini(floori(u),grid-2)
	var iz: int = mini(floori(v),grid-2)
	var elevation: float = lerpf(lerpf(float(source[iz*grid+ix]),float(source[iz*grid+ix+1]),u-ix),
		lerpf(float(source[(iz+1)*grid+ix]),float(source[(iz+1)*grid+ix+1]),u-ix),v-iz)
	# Beyond the surveyed DEM bounds the supplied geographic road continues
	# north. Blend into an explicitly artistic mountain backdrop instead of
	# stretching one row of the sampled elevations.
	var outside: float = maxf(0.0,_source_bounds.position.y-z)
	if outside>0.0:
		var blend: float = smoothstep(0.0,230.0,outside)
		var artistic: float = 460.0+_noise.get_noise_2d(x*0.16,z*0.16)*120.0
		elevation=lerpf(elevation,artistic,blend)
	var height: float = (elevation-_manifest.origin_elevation_m)*_manifest.scale_factor
	if elevation > 2.0:
		height += _noise.get_noise_2d(x,z)*minf(4.0,elevation*0.05)
	return height

func _grade_height(x: float,z: float) -> float:
	var raw: float = _raw_height(x,z)
	var nearest: Vector3 = _nearest(x,z)
	if nearest.x >= BLEND_DISTANCE:
		return raw
	# A continuous height envelope, not discontinuous nearest-road bands.
	# Each road contributes a smooth fill and an independent upper bound;
	# neighbouring hairpins can be at very different elevations.
	var cell: Vector2i = Vector2i(floori(x/BUCKET),floori(z/BUCKET))
	var point := Vector2(x,z)
	var fill: float = raw
	var cuts := PackedVector2Array()
	for dz: int in range(-1,2):
		for dx: int in range(-1,2):
			for i: int in _buckets.get(cell+Vector2i(dx,dz),[]):
				var a := Vector2(_points[i].x,_points[i].z)
				var b := Vector2(_points[i+1].x,_points[i+1].z)
				var ab: Vector2 = b-a
				var t: float = clampf((point-a).dot(ab)/maxf(0.0001,ab.length_squared()),0,1)
				var distance: float = point.distance_to(a+ab*t)
				if distance >= BLEND_DISTANCE: continue
				var bed: float = lerpf(_points[i].y,_points[i+1].y,t)-0.85
				var blend: float = smoothstep(ROAD_MARGIN,BLEND_DISTANCE,distance)
				fill=maxf(fill,lerpf(bed,raw,blend))
				cuts.append(Vector2(bed,blend))
	var target: float = fill
	for item: Vector2 in cuts:
		target=minf(target,lerpf(item.x,fill,item.y))
	return target

func _build_height_grid() -> void:
	_heights.resize(_grid_width*_grid_depth)
	for z: int in range(_grid_depth):
		for x: int in range(_grid_width):
			_heights[z*_grid_width+x] = _grade_height(_grid_min.x+x*GRID_STEP,_grid_min.y+z*GRID_STEP)
	# Stylised cultivation steps outside the cleared roadway corridor.
	var original: PackedFloat32Array=_heights.duplicate()
	for z: int in range(1,_grid_depth-1):
		for x: int in range(1,_grid_width-1):
			var i: int=z*_grid_width+x
			var height: float=original[i]
			var elevation: float=height/_manifest.scale_factor+_manifest.origin_elevation_m
			if elevation<18 or elevation>275:continue
			var slope: float=Vector2(original[i+1]-original[i-1],original[i+_grid_width]-original[i-_grid_width]).length()/(2.0*GRID_STEP)
			if slope<0.12 or slope>0.53:continue
			var px: float=_grid_min.x+x*GRID_STEP
			var pz: float=_grid_min.y+z*GRID_STEP
			var distance: float=_nearest(px,pz).x
			if distance<16 or distance>44:continue
			var field: float=_noise.get_noise_2d(px*0.25+200,pz*0.25)
			var strength: float=smoothstep(16,21,distance)*(1.0-smoothstep(35,44,distance))*smoothstep(-0.15,0.15,field)
			_heights[i]=lerpf(height,roundf(height/1.15)*1.15,strength*0.75)
	print("Terrain heightfield ready: %d samples" % _heights.size())

func _height(x: float,z: float) -> float:
	var u: float = clampf((x-_grid_min.x)/GRID_STEP,0,_grid_width-1)
	var v: float = clampf((z-_grid_min.y)/GRID_STEP,0,_grid_depth-1)
	var i: int = mini(floori(u),_grid_width-2)
	var j: int = mini(floori(v),_grid_depth-2)
	# Match the diagonal of the actual indexed mesh, not a separately
	# interpolated surface that can leave props floating.
	var a: float = _heights[j*_grid_width+i]
	var b: float = _heights[j*_grid_width+i+1]
	var c: float = _heights[(j+1)*_grid_width+i+1]
	var d: float = _heights[(j+1)*_grid_width+i]
	var fx: float = u-i
	var fz: float = v-j
	return a+(b-a)*fx+(c-b)*fz if fx>=fz else a+(c-d)*fx+(d-a)*fz

func _group(parent: Node3D,node_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	parent.add_child(node)
	node.owner = _root
	return node

func _save_resource(resource: Resource, file: String) -> void:
	var path: String = _mesh_dir+file+".res"
	if ResourceSaver.save(resource,path,ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Cannot save "+path)
	resource.take_over_path(path)

func _add_mesh(parent: Node3D,label: String,mesh: ArrayMesh,layer: int = 0) -> void:
	if mesh.get_surface_count()==0: return
	var material: Material = _material
	var shader_path: String = ""
	match label:
		"TerrainSurface": shader_path = "res://game/world/diorama_terrain.gdshader"
		"LP1": shader_path = "res://game/world/diorama_asphalt.gdshader"
		"Atlantic": shader_path = "res://game/world/diorama_ocean.gdshader"
	if not shader_path.is_empty():
		var shaded := ShaderMaterial.new()
		shaded.shader = load(shader_path) as Shader
		material = shaded
	mesh.surface_set_material(0,material)
	_save_resource(mesh,label.to_snake_case())
	var group: Node3D = parent
	if layer != 0:
		var body := StaticBody3D.new()
		body.name = label
		body.collision_layer = layer; body.collision_mask = 0
		parent.add_child(body); body.owner = _root
		var collision := CollisionShape3D.new()
		collision.name = "Collision"
		var shape: ConcavePolygonShape3D = mesh.create_trimesh_shape()
		shape.backface_collision = true
		_save_resource(shape,label.to_snake_case()+"_collision")
		collision.shape = shape
		body.add_child(collision); collision.owner = _root
		group = body
	var instance := MeshInstance3D.new()
	instance.name = "Mesh" if layer != 0 else label
	instance.mesh = mesh
	group.add_child(instance); instance.owner = _root

func _terrain_color(height: float,slope: float,x: float,z: float) -> Color:
	var elevation: float = height/_manifest.scale_factor+_manifest.origin_elevation_m
	var variation: float = _noise.get_noise_2d(x*0.7+100,z*0.7)
	var low: Color = Color("#6f9638").lerp(Color("#3c6b31"),clampf(0.5+variation*0.45,0,1))
	var mid: Color = Color("#5c7935").lerp(Color("#335d40"),clampf(0.4+variation*0.45,0,1))
	var high: Color = Color("#345b41").lerp(Color("#69814b"),clampf(0.5+variation*0.45,0,1))
	var land: Color = low.lerp(mid,smoothstep(170,340,elevation)).lerp(high,smoothstep(370,570,elevation))
	var rock: Color = Color("#665b54").lerp(Color("#a18a70"),clampf(0.5+variation*0.45,0,1))
	land = land.lerp(rock,smoothstep(0.40,1.05,slope))
	if elevation < 4.0: land = Color("#4c5456").lerp(land,smoothstep(0.0,4.0,elevation))
	return land

func _build_terrain() -> void:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(_heights.size()); colors.resize(_heights.size()); normals.resize(_heights.size())
	for z: int in range(_grid_depth):
		for x: int in range(_grid_width):
			var i: int = z*_grid_width+x
			var h: float = _heights[i]
			var px: float = _grid_min.x+x*GRID_STEP
			var pz: float = _grid_min.y+z*GRID_STEP
			var dx: float = (_heights[z*_grid_width+mini(x+1,_grid_width-1)]-_heights[z*_grid_width+maxi(x-1,0)])/(2*GRID_STEP)
			var dz: float = (_heights[mini(z+1,_grid_depth-1)*_grid_width+x]-_heights[maxi(z-1,0)*_grid_width+x])/(2*GRID_STEP)
			vertices[i] = Vector3(px,h,pz)
			normals[i] = Vector3(-dx,1,-dz).normalized()
			colors[i] = _terrain_color(h,Vector2(dx,dz).length(),px,pz)
	for z: int in range(_grid_depth-1):
		for x: int in range(_grid_width-1):
			var a: int = z*_grid_width+x
			var b: int = a+1
			var c: int = a+_grid_width+1
			var d: int = a+_grid_width
			indices.append_array([a,b,c,a,c,d])
	var arrays: Array = []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices; arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors; arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_add_mesh(_terrain_group,"TerrainSurface",mesh,WorldLayers.TERRAIN)
	print("Terrain mesh: %d triangles" % (indices.size()/3))

func _edge(i: int,lateral: float,offset: float = 0.0) -> Vector3:
	return _points[i]+_rights[i]*lateral+Vector3.UP*offset

func _strip_normal(i: int) -> Vector3:
	var a: Vector3=_points[maxi(i-1,0)]
	var b: Vector3=_points[mini(i+1,_points.size()-1)]
	var delta: Vector3=b-a
	var horizontal: float=Vector2(delta.x,delta.z).length()
	if horizontal<0.0001:return Vector3.UP
	var slope: float=delta.y/horizontal
	return Vector3(-delta.x/horizontal*slope,1.0,-delta.z/horizontal*slope).normalized()

func _strip(builder: RefCounted,i: int,l: float,r: float,height: float,color: Color) -> void:
	builder.smooth_quad(_edge(i,l,height),_edge(i,r,height),_edge(i+1,r,height),_edge(i+1,l,height),_strip_normal(i),_strip_normal(i+1),color)

func _shoulder_point(i: int, side: float) -> Vector3:
	var p: Vector3 = _edge(i,side*(ROAD_HALF+SHOULDER))
	p.y = minf(p.y-0.18,_height(p.x,p.z)+0.06)
	return p

func _build_road() -> void:
	var road = MeshBuilder.new()
	var markings = MeshBuilder.new()
	var rails = MeshBuilder.new()
	for i: int in [0,_points.size()-1]:
		var neighbor: int = 1 if i==0 else i-1
		var forward: Vector3 = (_points[i]-_points[neighbor]).normalized()*5.0
		forward.y=0.0
		var a: Vector3 = _edge(i,-ROAD_HALF)
		var b: Vector3 = _edge(i,ROAD_HALF)
		road.quad(a,b,b+forward,a+forward,ROAD_COLOR,Vector3.UP)
		# A physical end stop prevents accidentally leaving the mapped route.
		_parapet(rails,a+forward,b+forward,forward.normalized())
	for i: int in range(_points.size()-1):
		var variation: float = _noise.get_noise_2d(_points[i].x*0.8,_points[i].z*0.8)
		_strip(road,i,-ROAD_HALF,ROAD_HALF,0.0,ROAD_COLOR.lightened(variation*0.04))
		for side: float in [-1.0,1.0]:
			road.quad(_edge(i,side*ROAD_HALF),_shoulder_point(i,side),_shoulder_point(i+1,side),_edge(i+1,side*ROAD_HALF),SHOULDER_COLOR,Vector3.UP)
			_strip(markings,i,side*(ROAD_HALF-0.24)-0.07,side*(ROAD_HALF-0.24)+0.07,0.026,ROAD_EDGE)
			# Continuous low parapet on outer bends and drop-offs. Do not
			# put a guardrail across a nearby separate road segment.
			if i%2==0 and i+2<_points.size():
				var p: Vector3 = _edge(i,side*(ROAD_HALF+0.72))
				var q: Vector3 = _edge(i+2,side*(ROAD_HALF+0.72))
				var far: Vector3 = _edge(i,side*12.0)
				var drop: float = p.y-_raw_height(far.x,far.z)
				var bend: float = _rights[i].dot(_rights[mini(i+6,_rights.size()-1)])
				var near: Vector3 = _nearest(p.x,p.z)
				if (drop>1.8 or (bend<0.92 and drop>0.0)) and (near.x>ROAD_HALF+0.32 or absi(int(near.z)-i)<5):
					_parapet(rails,p,q,_rights[i]*side)
		if fposmod(_distances[i],8.0)<4.0 or _rights[i].dot(_rights[mini(i+5,_rights.size()-1)])<0.90:
			_strip(markings,i,-0.085,0.085,0.029,ROAD_MARK)
	_add_mesh(_road_group,"LP1",road.mesh(),WorldLayers.ROAD)
	_add_mesh(_road_group,"RoadMarkings",markings.mesh())
	_add_mesh(_prop_group,"Guardrails",rails.mesh(),WorldLayers.PROPS)
	print("Road and shoulders generated")

func _parapet(builder: RefCounted,p: Vector3,q: Vector3,side: Vector3) -> void:
	var offset: Vector3 = side*0.24
	var up := Vector3(0,0.68,0)
	var a: Vector3 = p-offset
	var b: Vector3 = q-offset
	var c: Vector3 = q+offset
	var d: Vector3 = p+offset
	var stone := Color("#a39b8e")
	builder.quad(a,b,b+up,a+up,stone,-side)
	builder.quad(c,d,d+up,c+up,stone.darkened(0.08),side)
	builder.quad(a+up,b+up,c+up,d+up,stone.lightened(0.13),Vector3.UP)
	builder.quad(d,a,a+up,d+up,stone,(p-q).normalized())
	builder.quad(b,c,c+up,b+up,stone,(q-p).normalized())

func _build_houses() -> void:
	var house = MeshBuilder.new()
	var accents = MeshBuilder.new()
	var count: int = 0
	var skipped: int = 0
	for building: Dictionary in _data["buildings"]:
		var polygon := PackedVector2Array()
		for row: Array in building["footprint_m"]:
			var v: Vector3 = _scaled(row[0],row[1],0)
			var p := Vector2(v.x,v.z)
			if polygon.is_empty() or p.distance_to(polygon[-1])>0.02: polygon.append(p)
		if polygon.size()>2 and polygon[0].distance_to(polygon[-1])<0.02: polygon.resize(polygon.size()-1)
		if polygon.size()<3: continue
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		if triangles.is_empty(): continue
		var center := Vector2.ZERO
		var base: float = INF
		var ground_max: float = -INF
		var conflict: bool = false
		for p: Vector2 in polygon:
			center += p
			var h: float = _height(p.x,p.y)
			base = minf(base,h)
			ground_max = maxf(ground_max,h)
			var near: Vector3 = _nearest(p.x,p.y)
			if near.x < ROAD_HALF+0.22 and absf(near.y-h)<3.0: conflict=true
		center /= float(polygon.size())
		var near_center: Vector3 = _nearest(center.x,center.y)
		conflict = conflict or (near_center.x<ROAD_HALF+0.2 and absf(near_center.y-ground_max)<3)
		# Width is exaggerated for playability; do not obstruct it with a
		# source footprint that conflicts with the widened road. Report count.
		# Check the complete footprint edge, not just vertices and centroid:
		# an elongated building may intersect the truck's swept clearance.
		if not conflict:
			for i: int in range(polygon.size()):
				var a: Vector2=polygon[i]
				var b: Vector2=polygon[(i+1)%polygon.size()]
				var samples: int=maxi(1,ceili(a.distance_to(b)/0.7))
				for j: int in range(samples+1):
					var p: Vector2=a.lerp(b,float(j)/float(samples))
					var n: Vector3=_nearest(p.x,p.y)
					if n.x<ROAD_HALF+0.65 and n.y>=base-1 and n.y<ground_max+4.0:
						conflict=true;break
				if conflict:break
		if conflict: skipped+=1; continue
		var top: float = ground_max+_rng.randf_range(2.2,3.8)
		var plaster: Color = Color("#e8dfc9").lerp(Color("#e1dac6"),_rng.randf_range(0,0.4))
		var roof: Color = Color("#b55b38").lerp(Color("#cc744a"),_rng.randf_range(0,0.55))
		var direction := Vector2.RIGHT
		var longest: float = 0
		for i: int in range(polygon.size()):
			var edge: Vector2 = polygon[(i+1)%polygon.size()]-polygon[i]
			if edge.length_squared()>longest:
				longest=edge.length_squared(); direction=edge.normalized()
		var cross: Vector2 = Vector2(-direction.y,direction.x)
		var span: float = 0.1
		for p: Vector2 in polygon: span=maxf(span,absf((p-center).dot(cross)))
		var ridge_height: float = clampf(span*0.42,0.5,1.9)
		var clockwise: bool = Geometry2D.is_polygon_clockwise(polygon)
		for i: int in range(polygon.size()):
			var a: Vector2=polygon[i]; var b: Vector2=polygon[(i+1)%polygon.size()]
			var edge: Vector2=b-a
			var normal2: Vector2=Vector2(-edge.y,edge.x).normalized() * (1.0 if clockwise else -1.0)
			var normal := Vector3(normal2.x,0,normal2.y)
			var low_a := Vector3(a.x,ground_max-0.12,a.y); var low_b:=Vector3(b.x,ground_max-0.12,b.y)
			var foundation_a:=Vector3(a.x,_height(a.x,a.y)-0.25,a.y)
			var foundation_b:=Vector3(b.x,_height(b.x,b.y)-0.25,b.y)
			house.quad(foundation_a,foundation_b,low_b,low_a,Color("#756e61"),normal)
			var high_a := Vector3(a.x,top,a.y); var high_b:=Vector3(b.x,top,b.y)
			house.quad(low_a,low_b,high_b,high_a,plaster,normal)
			if edge.length()>1.9:
				var count_windows: int = maxi(1,floori(edge.length()/2.8))
				for w: int in range(count_windows):
					var middle: Vector3 = high_a.lerp(high_b,float(w+1)/float(count_windows+1))-Vector3.UP*0.95+normal*0.022
					var along := Vector3(edge.x,0,edge.y).normalized()*0.32
					accents.quad(middle-along-Vector3.UP*0.37,middle+along-Vector3.UP*0.37,middle+along+Vector3.UP*0.37,middle-along+Vector3.UP*0.37,Color("#597572"),normal)
		# Roof follows the exact polygon triangulation; split each face at
		# its centroid to form tiled-looking pitched facets, even for irregular plans.
		for i: int in range(0,triangles.size(),3):
			var a: Vector2=polygon[triangles[i]]; var b: Vector2=polygon[triangles[i+1]]; var c: Vector2=polygon[triangles[i+2]]
			var middle: Vector2=(a+b+c)/3.0
			var peak: float = top+0.18+ridge_height*(1.0-clampf(absf((middle-center).dot(cross))/span,0,1))
			var va:=Vector3(a.x,top+0.06,a.y);var vb:=Vector3(b.x,top+0.06,b.y);var vc:=Vector3(c.x,top+0.06,c.y)
			var r:=Vector3(middle.x,peak,middle.y)
			house.triangle(va,vb,r,roof,Vector3.UP);house.triangle(vb,vc,r,roof.lightened(0.06),Vector3.UP);house.triangle(vc,va,r,roof.darkened(0.10),Vector3.UP)
		count+=1
	_add_mesh(_build_group,"CanarianHouses",house.mesh(),WorldLayers.BUILDINGS)
	_add_mesh(_build_group,"HouseDetails",accents.mesh())
	print("Houses: %d real footprints, %d omitted due to widened road overlap" % [count,skipped])

func _banana(builder: RefCounted,p: Vector3,scale: float,rotation: float) -> void:
	var height: float = 1.07*scale
	builder.frustum(p,0.11*scale,0.07*scale,height,6,Color("#68783b"),rotation)
	for i: int in range(8):
		var angle: float = rotation+TAU*float(i)/8.0
		var direction := Vector3(cos(angle),0,sin(angle))
		var across := Vector3(-direction.z,0,direction.x)
		var origin: Vector3 = p+Vector3.UP*(height-0.11*scale*float(i%2))
		var length: float = (1.33+float(i%3)*0.13)*scale
		var green: Color = Color("#82a83b").lerp(Color("#386b34"),float(i%4)*0.19)
		var previous_left:=origin;var previous_right:=origin;var previous_ridge:=origin
		for j: int in range(1,6):
			var t: float=float(j)/5.0
			var arch: float=sin(PI*t)*(0.47+0.10*float(i%2))*scale-t*t*0.24*scale
			var center: Vector3=origin+direction*(length*t)+Vector3.UP*arch
			var width: float=sin(PI*t)*0.39*scale
			var ridge: Vector3=center+Vector3.UP*(width*0.17)
			var left: Vector3=center+across*width-Vector3.UP*(width*0.14)
			var right: Vector3=center-across*width-Vector3.UP*(width*0.14)
			builder.quad(previous_left,left,ridge,previous_ridge,green.lightened(float(j%2)*0.025),Vector3.UP)
			builder.quad(previous_ridge,ridge,right,previous_right,green.darkened(0.12),Vector3.UP)
			previous_left=left;previous_right=right;previous_ridge=ridge

func _rock(builder: RefCounted,p: Vector3,size: float,rotation: float,color: Color) -> void:
	# Irregular, grounded volcanic blocks, not uniform cones.
	var lower:=PackedVector3Array()
	var upper:=PackedVector3Array()
	var tip: Vector3=p+Vector3(0.22*size,size*0.97,-0.13*size)
	for i: int in range(6):
		var angle: float=rotation+TAU*float(i)/6.0
		var radius: float=size*_rng.randf_range(0.65,1.02)
		var v:=Vector3(cos(angle)*radius,0,sin(angle)*radius)
		var at: Vector3=p+v
		at.y=_height(at.x,at.z)-size*0.18
		lower.append(at)
		upper.append(p+v*_rng.randf_range(0.42,0.76)+Vector3.UP*_rng.randf_range(0.22,0.77)*size)
	for i: int in range(6):
		var k: int=(i+1)%6
		var normal: Vector3=(lower[i]+lower[k])*0.5-p
		var shade: Color=color.lerp(Color("#a18a77"),_rng.randf_range(0,0.21))
		builder.quad(lower[i],lower[k],upper[k],upper[i],shade,normal)
		builder.triangle(upper[i],upper[k],tip,shade.lightened(0.09),Vector3.UP)


func _pine(builder: RefCounted,p: Vector3,scale: float,rotation: float) -> void:
	builder.frustum(p,0.18*scale,0.10*scale,2.7*scale,6,Color("#795d42"),rotation)
	for i: int in range(3):
		var radius: float = (1.22-0.24*i)*scale
		builder.frustum(p+Vector3.UP*((1.5+0.72*i)*scale),radius,0.12*scale,1.75*scale,7,Color("#285e42").lightened(float(i)*0.05),rotation+float(i)*0.23)

func _terrace_wall(builder: RefCounted,p: Vector3,gradient: Vector2) -> void:
	if gradient.length_squared()<0.001:return
	var up_slope: Vector2=gradient.normalized()
	var along:=Vector2(-up_slope.y,up_slope.x)
	var outward:=Vector3(-up_slope.x,0,-up_slope.y)
	for i: int in range(-3,4):
		var a2:=Vector2(p.x,p.z)+along*(float(i)*0.96)-up_slope*2.9
		var b2: Vector2=a2+along*0.94
		if _nearest(a2.x,a2.y).x<10 or _nearest(b2.x,b2.y).x<10:continue
		var a:=Vector3(a2.x,_height(a2.x,a2.y)-0.07,a2.y)
		var b:=Vector3(b2.x,_height(b2.x,b2.y)-0.07,b2.y)
		var h: float=maxf(a.y,b.y)+0.48
		var c:=Vector3(b.x,h,b.z)
		var d:=Vector3(a.x,h,a.z)
		var inset: Vector3=-outward*0.34
		var color: Color=Color("#696163").lerp(Color("#9b8872"),_rng.randf_range(0.15,0.55))
		builder.quad(a,b,c,d,color,outward)
		builder.quad(d,c,c+inset,d+inset,color.lightened(0.10),Vector3.UP)
		builder.quad(c+inset,d+inset,a+inset,b+inset,color.darkened(0.08),-outward)
		builder.quad(a,d,d+inset,a+inset,color.darkened(0.09),Vector3(-along.x,0,-along.y))
		builder.quad(b,b+inset,c+inset,c,color,Vector3(along.x,0,along.y))
		var mid_y: float=(a.y+d.y)*0.5
		var joint_a:=Vector3(a.x,mid_y,a.z)+outward*0.012
		var joint_b:=Vector3(b.x,mid_y,b.z)+outward*0.012
		builder.quad(joint_a,joint_b,joint_b+Vector3.UP*0.023,joint_a+Vector3.UP*0.023,color.darkened(0.30),outward)


func _build_vegetation() -> void:
	var plant_chunks: Dictionary = {}
	var stone = MeshBuilder.new()
	var solid_vegetation = MeshBuilder.new()
	var rocks = MeshBuilder.new()
	var rock_count: int = 0
	var bananas: int = 0
	var pines: int = 0
	for z: int in range(0,_grid_depth,2):
		for x: int in range(0,_grid_width,2):
			var px: float = _grid_min.x+x*GRID_STEP
			var pz: float = _grid_min.y+z*GRID_STEP
			var nearest: Vector3 = _nearest(px,pz)
			var h: float = _height(px,pz)
			var elevation: float = h/_manifest.scale_factor+_manifest.origin_elevation_m
			if elevation<12 or nearest.x<ROAD_HALF+SHOULDER+2.6: continue
			var slope: float = Vector2(_height(px+3,pz)-_height(px-3,pz),_height(px,pz+3)-_height(px,pz-3)).length()/6
			var field: float = _noise.get_noise_2d(px*0.25+200,pz*0.25)
			var cell:=Vector2i(floori(px/150.0),floori(pz/150.0))
			if not plant_chunks.has(cell): plant_chunks[cell]=MeshBuilder.new()
			var plants: RefCounted=plant_chunks[cell]
			if slope>0.62 and nearest.x<32 and nearest.x>8.9 and field>-0.44:
				var p:=Vector3(px,h-0.18,pz)
				var size: float = _rng.randf_range(0.55,1.45)
				if nearest.x>ROAD_HALF+SHOULDER+size+1.5:
					var hue: Color = Color("#74635b").lerp(Color("#4e4a4b"),_rng.randf_range(0.0,0.75))
					_rock(rocks,p,size,_rng.randf_range(0,TAU),hue)
					rock_count+=1
			if elevation<275 and nearest.x<36 and slope<0.58 and field>-0.24:
				# Small inferred terraces: ordered groves on valley slopes.
				for dz: float in [-2.0,1.7]:
					for dx: float in [-2.0,1.7]:
						var u: float=px+dx;var v: float=pz+dz
						if _nearest(u,v).x<ROAD_HALF+SHOULDER+2.1: continue
						_banana(plants,Vector3(u,_height(u,v),v),_rng.randf_range(0.75,1.1),_rng.randf_range(0,TAU))
						solid_vegetation.frustum(Vector3(u,_height(u,v),v),0.10,0.07,1.35,5,Color("#697a38"))
						bananas+=1
				# Stone blocks follow the local contour and ground at each end.
				if slope>0.17 and (x+z)%6==0:
					var gradient:=Vector2(_height(px+3,pz)-_height(px-3,pz),_height(px,pz+3)-_height(px,pz-3))
					_terrace_wall(stone,Vector3(px,h,pz),gradient)
			elif elevation>235 and slope<0.75 and field>0.02 and _rng.randf()<0.45:
				if nearest.x<72 or (x%6==0 and z%6==0):
					var u: float=px+_rng.randf_range(-1.6,1.6);var v: float=pz+_rng.randf_range(-1.6,1.6)
					if _nearest(u,v).x<9:continue
					_pine(plants,Vector3(u,_height(u,v),v),_rng.randf_range(0.85,1.55),_rng.randf_range(0,TAU))
					solid_vegetation.frustum(Vector3(u,_height(u,v),v),0.22,0.14,2.4,6,Color("#795d42"))
					pines+=1
	for cell: Vector2i in plant_chunks:
		var plants: RefCounted=plant_chunks[cell]
		_add_mesh(_prop_group,"Vegetation_%d_%d" % [cell.x+1000,cell.y+1000],plants.mesh())
	_add_mesh(_prop_group,"TerraceWalls",stone.mesh(),WorldLayers.PROPS)
	_add_mesh(_prop_group,"BasaltOutcrops",rocks.mesh(),WorldLayers.PROPS)
	# Invisible trunk-only collision keeps foliage decorative.
	var trunk_mesh: ArrayMesh = solid_vegetation.mesh()
	if trunk_mesh.get_surface_count()>0:
		var trunk_body := StaticBody3D.new()
		trunk_body.name="TreeTrunks"; trunk_body.collision_layer=WorldLayers.PROPS; trunk_body.collision_mask=0
		_prop_group.add_child(trunk_body); trunk_body.owner=_root
		var trunk_shape := CollisionShape3D.new(); trunk_shape.name="Collision"
		var concave: ConcavePolygonShape3D = trunk_mesh.create_trimesh_shape()
		concave.backface_collision=true
		_save_resource(concave,"tree_trunks_collision")
		trunk_shape.shape=concave;trunk_body.add_child(trunk_shape);trunk_shape.owner=_root
	print("Volcanic outcrops: %d" % rock_count)
	print("Vegetation: %d banana plants, %d pines (artistic placement)" % [bananas,pines])

func _build_ocean() -> void:
	var y: float = -_manifest.origin_elevation_m*_manifest.scale_factor+0.12
	var stride: float = 65.0
	var count: int = 117
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for z: int in range(count):
		for x: int in range(count):
			var px: float = (x-count/2.0)*stride
			var pz: float = (z-count/2.0)*stride
			vertices.append(Vector3(px,y,pz))
			normals.append(Vector3.UP)
			var variation: float = 0.5+_noise.get_noise_2d(px*0.05,pz*0.05)*0.45
			var color: Color = Color("#23658d").lerp(Color("#248ca6"),variation)
			if _source_bounds.grow(180).has_point(Vector2(px,pz)):
				var coastal: float = maxf(_raw_height(px+70,pz),_raw_height(px,pz+70))-y
				color=color.lerp(Color("#39b0bc"),smoothstep(0.0,25.0,coastal)*0.75)
			colors.append(color)
	for z: int in range(count-1):
		for x: int in range(count-1):
			var a: int=z*count+x
			indices.append_array([a,a+1,a+count+1,a,a+count+1,a+count])
	var arrays: Array=[]; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices; arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors; arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_add_mesh(_terrain_group,"Atlantic",mesh)


func _marker(parent: Node3D,label: String,position: Vector3,direction: Vector3 = Vector3.FORWARD) -> Marker3D:
	var marker := Marker3D.new(); marker.name=label
	marker.position=position
	marker.basis=Basis.looking_at(Vector3(direction.x,0,direction.z).normalized(),Vector3.UP)
	parent.add_child(marker);marker.owner=_root
	return marker

func _build_markers() -> void:
	var index: int = 0
	var best: float = INF
	var wanted: Vector3 = _source[SOURCE_SPAWN_INDEX]
	for i: int in range(_points.size()):
		var d: float = Vector2(_points[i].x-wanted.x,_points[i].z-wanted.z).length_squared()
		if d<best: best=d;index=i
	var direction: Vector3 = _points[mini(index+4,_points.size()-1)]-_points[index]
	var spawn: Vector3 = _edge(index,1.9,0.21)
	_marker(_root,"PlayerStart",spawn,direction)
	var pickup: Node3D = _group(_root,"PickupMarkers")
	_marker(pickup,"finca_platanos",spawn,direction)
	var delivery: Node3D = _group(_root,"DeliveryMarkers")
	_marker(delivery,"mirador_del_time",_points[-1]+Vector3.UP*0.2)
	var group: Node3D = _group(_root,"TrafficRoutes")
	var path := Path3D.new();path.name="lp1_principal"
	var curve := Curve3D.new();curve.bake_interval=2.0
	for p: Vector3 in _points:curve.add_point(p)
	path.curve=curve
	group.add_child(path);path.owner=_root
	print("Spawn source point %d, route sample %d, XYZ %s" % [SOURCE_SPAWN_INDEX,index,spawn])
