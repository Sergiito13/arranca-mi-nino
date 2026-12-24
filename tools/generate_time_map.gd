extends SceneTree
## Deterministic, offline reconstruction from the approved geographic manifest.
## Run with Godot --headless --path . --script res://tools/generate_time_map.gd
const MeshBuilder = preload("res://tools/diorama_mesh_builder.gd")
const PlantPatch = preload("res://game/world/subida_al_time/plant_patch.gd")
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
var _road_distances := PackedFloat32Array()
var _rail_centres: Dictionary[Vector2i,Vector3] = {}
var _wall_uv: Dictionary[Vector3,Vector2] = {}
var _yards: Dictionary[Vector2i,bool] = {}
var _source_bounds := Rect2()
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _material := StandardMaterial3D.new()
var _foliage_material: StandardMaterial3D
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
	_foliage_material = _material.duplicate() as StandardMaterial3D
	_foliage_material.resource_name = "Diorama two-sided leaves"
	_foliage_material.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	_build_curve_signs()
	_build_vegetation()
	_build_undergrowth()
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

func _grade_height(x: float,z: float,distance_to_road: float) -> float:
	var raw: float = _raw_height(x,z)
	if distance_to_road >= BLEND_DISTANCE:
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
	_road_distances.resize(_heights.size())
	for z: int in range(_grid_depth):
		for x: int in range(_grid_width):
			var i: int = z*_grid_width+x
			var px: float = _grid_min.x+x*GRID_STEP
			var pz: float = _grid_min.y+z*GRID_STEP
			_road_distances[i] = _nearest(px,pz).x
			_heights[i] = _grade_height(px,pz,_road_distances[i])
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
			var distance: float=_road_distances[i]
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
	var material: Material = _foliage_material if label.begins_with("Vegetation_") else _material
	var shader_path: String = ""
	match label:
		"TerrainSurface": shader_path = "res://game/world/diorama_terrain.gdshader"
		"LP1", "ParapetBases": shader_path = "res://game/world/diorama_asphalt.gdshader"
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

func _terrain_color(height: float,slope: float,x: float,z: float,distance_to_road: float) -> Color:
	var elevation: float = height/_manifest.scale_factor+_manifest.origin_elevation_m
	var variation: float = _noise.get_noise_2d(x*0.7+100,z*0.7)
	var low: Color = Color("#6f9638").lerp(Color("#3c6b31"),clampf(0.5+variation*0.45,0,1))
	var mid: Color = Color("#5c7935").lerp(Color("#335d40"),clampf(0.4+variation*0.45,0,1))
	var high: Color = Color("#345b41").lerp(Color("#69814b"),clampf(0.5+variation*0.45,0,1))
	var land: Color = low.lerp(mid,smoothstep(170,340,elevation)).lerp(high,smoothstep(370,570,elevation))
	# Dry verge and patches of exposed volcanic soil fade into cultivation.
	var verge: float = 1.0-smoothstep(ROAD_HALF+SHOULDER,15.0+variation*5.0,distance_to_road)
	land = land.lerp(Color("#bb914d").lerp(Color("#996644"),0.5+variation*0.45),verge*0.86)
	var rock: Color = Color("#393743").lerp(Color("#98745b"),clampf(0.46+variation*0.78,0,1))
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
			colors[i] = _terrain_color(h,Vector2(dx,dz).length(),px,pz,_road_distances[i])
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
	var bases = MeshBuilder.new()
	var reflectors = MeshBuilder.new()
	# Assign UVs through the sampled edge positions, independent of the
	# triangle winding chosen by MeshBuilder on steep roadside cuts.
	var road_uv: Dictionary[Vector3,Vector2] = {}
	for i: int in range(_points.size()):
		for side: float in [-1.0,1.0]:
			road_uv[_edge(i,side*ROAD_HALF)] = Vector2(_distances[i],side*ROAD_HALF)
			road_uv[_shoulder_point(i,side)] = Vector2(_distances[i],side*(ROAD_HALF+SHOULDER))
	for i: int in [0,_points.size()-1]:
		var neighbor: int = 1 if i==0 else i-1
		var forward: Vector3 = (_points[i]-_points[neighbor]).normalized()*5.0
		forward.y=0.0
		var a: Vector3 = _edge(i,-ROAD_HALF)
		var b: Vector3 = _edge(i,ROAD_HALF)
		road.quad(a,b,b+forward,a+forward,ROAD_COLOR,Vector3.UP)
		var end_distance: float = _distances[i]+(-5.0 if i==0 else 5.0)
		road_uv[a+forward] = Vector2(end_distance,-ROAD_HALF)
		road_uv[b+forward] = Vector2(end_distance,ROAD_HALF)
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
					var striped: bool = bend < 0.965 and i % 4 == 0
					_parapet(rails,p,q,_rights[i]*side,striped)
					_parapet_base(bases,reflectors,p,q,i,side)
					for k: int in range(3):
						_rail_centres[Vector2i(i+k,int(side))] = p.lerp(q,float(k)*0.5)
		if fposmod(_distances[i],8.0)<4.0 or _rights[i].dot(_rights[mini(i+5,_rights.size()-1)])<0.90:
			_strip(markings,i,-0.085,0.085,0.029,ROAD_MARK)
	_add_mesh(_road_group,"LP1",road.mesh(road_uv),WorldLayers.ROAD)
	_add_mesh(_road_group,"RoadMarkings",markings.mesh())
	_add_mesh(_prop_group,"Guardrails",rails.mesh(),WorldLayers.PROPS)
	_add_mesh(_prop_group,"ParapetBases",bases.mesh(_wall_uv))
	_add_mesh(_prop_group,"Reflectors",reflectors.mesh())

func _parapet_base(builder: RefCounted,reflectors: RefCounted,p: Vector3,q: Vector3,i: int,lateral: float) -> void:
	# Continue the concrete down into the sloping shoulder. Only the original
	# upper section engages the chassis, so no additional snag points appear.
	var side: Vector3 = _rights[i]*lateral
	var offset: Vector3 = side*0.24
	var a: Vector3 = p-offset
	var b: Vector3 = q-offset
	var c: Vector3 = q+offset
	var d: Vector3 = p+offset
	# Lower only to the outer edge of the base on the shoulder plane.
	var fraction: float = (0.72+0.24)/SHOULDER
	var down_p: Vector3 = Vector3.DOWN*((p.y-_shoulder_point(i,lateral).y)*fraction+0.12)
	var down_q: Vector3 = Vector3.DOWN*((q.y-_shoulder_point(i+2,lateral).y)*fraction+0.12)
	# Project the stone courses continuously down from the asphalt edge.
	for point: Vector3 in [a,d,a+down_p,d+down_p]:
		_wall_uv[point] = Vector2(_distances[i],ROAD_HALF+0.72)
	for point: Vector3 in [b,c,b+down_q,c+down_q]:
		_wall_uv[point] = Vector2(_distances[i+2],ROAD_HALF+0.72)
	var stone := Color("#645852")
	builder.quad(a,b,b+down_q,a+down_p,stone,-side)
	builder.quad(c,d,d+down_p,c+down_q,stone,side)
	builder.quad(d,a,a+down_p,d+down_p,stone,p-q)
	builder.quad(b,c,c+down_q,b+down_q,stone,q-p)
	if i%6==0:
		var center: Vector3 = (a+b)*0.5+Vector3.UP*0.46-side*0.018
		var along: Vector3 = (b-a).normalized()
		_panel(reflectors,center,along*0.16,0.12,Color("#28323b"),-side)
		_panel(reflectors,center-side*0.013,along*0.115,0.078,Color("#ff9924"),-side)

func _panel(builder: RefCounted,center: Vector3,half_width: Vector3,half_height: float,color: Color,normal: Vector3) -> void:
	var up: Vector3 = Vector3.UP*half_height
	builder.quad(center-half_width-up,center+half_width-up,center+half_width+up,center-half_width+up,color,normal)

func _build_curve_signs() -> void:
	var signs = MeshBuilder.new()
	var previous: float = -INF
	var count: int = 0
	for i: int in range(5,_points.size()-5):
		if _distances[i]-previous<10.0: continue
		# Compare the two ten-metre chords in plan. Uphill crests are not bends.
		var incoming: Vector3 = _points[i]-_points[i-5]
		var outgoing: Vector3 = _points[i+5]-_points[i]
		incoming.y = 0.0
		outgoing.y = 0.0
		var turn: float = incoming.normalized().cross(outgoing.normalized()).y
		if absf(turn)<0.28: continue
		var outside: float = signf(turn)
		var post: Vector3 = _edge(i,outside*(ROAD_HALF+SHOULDER+1.12))
		if _yards.has(Vector2i(floori(post.x/GRID_STEP),floori(post.z/GRID_STEP))): continue
		var grade: float = _height(post.x,post.z)
		var support := Vector2i(i,int(outside))
		var half_width: float = 0.88
		var center: Vector3 = post+Vector3.UP*maxf(1.55,grade-post.y+1.03)
		if _rail_centres.has(support):
			# Narrow panels fit entirely over the shoulder even on high fills.
			post = _rail_centres[support]
			center = post+Vector3.UP*1.67
			post.y += 0.62
			half_width = 0.66
		else:
			if _nearest(post.x,post.z).x<ROAD_HALF+SHOULDER+0.97 or absf(post.y-grade)>2.0: continue
			post.y = grade-0.12
		signs.frustum(post,0.075,0.065,center.y-post.y,5,Color("#64747c"))
		# Both faces point to the inside of the curve in world space.
		var inward: Vector3 = -_rights[i]*outside
		var panel_axis: Vector3 = inward*(half_width/0.88)
		for side: float in [-1.0,1.0]:
			var normal: Vector3 = Vector3.UP.cross(_rights[i])*side
			var face: Vector3 = center+normal*0.082
			_panel(signs,face,panel_axis*0.88,0.46,Color("#fff6da"),normal)
			_panel(signs,face+normal*0.012,panel_axis*0.83,0.41,Color("#124581"),normal)
			for shift: float in [-0.31,0.31]:
				var tip: Vector3 = face+panel_axis*(shift+0.29)+normal*0.024
				for dy: float in [-0.35,0.35]:
					var end: Vector3 = tip-panel_axis*0.34+Vector3.UP*dy
					signs.quad(tip,end,end-panel_axis*0.23,tip-panel_axis*0.23,Color("#fff7db"),normal)
		previous = _distances[i]
		count += 1
	_add_mesh(_prop_group,"CurveSigns",signs.mesh())
	print("Road and shoulders generated, %d two-way bend boards" % count)

func _parapet(builder: RefCounted,p: Vector3,q: Vector3,side: Vector3,striped: bool = false) -> void:
	var offset: Vector3 = side*0.24
	var up := Vector3(0,0.68,0)
	var a: Vector3 = p-offset
	var b: Vector3 = q-offset
	var c: Vector3 = q+offset
	var d: Vector3 = p+offset
	var stone := Color("#39363c") if striped else Color("#aea99e")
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
		# Reserve a conservative footprint for the decorative roadside props.
		var bounds := Rect2(polygon[0],Vector2.ZERO)
		for point: Vector2 in polygon: bounds = bounds.expand(point)
		bounds = bounds.grow(0.9)
		for z: int in range(floori(bounds.position.y/GRID_STEP),floori(bounds.end.y/GRID_STEP)+1):
			for x: int in range(floori(bounds.position.x/GRID_STEP),floori(bounds.end.x/GRID_STEP)+1):
				_yards[Vector2i(x,z)] = true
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
		# Put one front door on a wide, accessible wall near the uphill
		# ground level. Preserve the actual footprint and its collision mesh.
		var entrance: int = -1
		var best_access: float = -INF
		for i: int in range(polygon.size()):
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i+1)%polygon.size()]
			if a.distance_to(b)<1.5: continue
			var middle: Vector2 = (a+b)*0.5
			var drop: float = absf(ground_max-_height(middle.x,middle.y))
			var access: float = minf(a.distance_to(b),6.0)-drop*5.0
			if access>best_access:
				best_access = access
				entrance = i
		var shutters: Color = [Color("#316c78"),Color("#3a7250"),Color("#87452b"),Color("#2b5173")][count%4]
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
			var eave: Vector3 = normal*0.14
			var lip: Vector3 = Vector3.UP*0.065
			accents.quad(high_a+lip,high_b+lip,high_b+eave,high_a+eave,roof.lightened(0.10),Vector3.UP)
			accents.quad(high_a+eave,high_b+eave,high_b+eave-lip,high_a+eave-lip,roof.darkened(0.32),normal)
			if edge.length()<1.5: continue
			var bays: int = maxi(1,floori(edge.length()/1.85))
			var along: Vector3 = (high_b-high_a).normalized()
			for bay: int in range(bays):
				var foot: Vector3 = low_a.lerp(low_b,(float(bay)+0.5)/float(bays))+normal*0.022
				if i==entrance and bay==floori(float(bays)*0.5):
					_house_door(accents,foot,along,normal,shutters)
				else:
					_house_window(accents,foot+Vector3.UP*1.41,along,normal,shutters)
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

func _house_door(builder: RefCounted,foot: Vector3,along: Vector3,normal: Vector3,wood: Color) -> void:
	var center: Vector3 = foot+Vector3.UP*0.97
	_panel(builder,center,along*0.56,0.98,Color("#b9a17c"),normal)
	_panel(builder,center+normal*0.017,along*0.48,0.90,wood.darkened(0.25),normal)
	for y: float in [-0.38,0.36]:
		_panel(builder,center+normal*0.034+Vector3.UP*y,along*0.37,0.28,wood,normal)
	_panel(builder,center+along*0.36+normal*0.051,along*0.047,0.052,Color("#efaf42"),normal)
	# A raised stone threshold meets the sloping terrain at both ends.
	var a: Vector3 = foot-along*0.61+Vector3.UP*0.17
	var b: Vector3 = foot+along*0.61+Vector3.UP*0.17
	var c: Vector3 = b+normal*0.35
	var d: Vector3 = a+normal*0.35
	var drop: Vector3 = Vector3.DOWN*maxf(0.18,a.y-minf(_height(c.x,c.z),_height(d.x,d.z))+0.08)
	var stone := Color("#88756a")
	builder.quad(a,b,c,d,stone.lightened(0.18),Vector3.UP)
	builder.quad(d,c,c+drop,d+drop,stone,normal)
	builder.quad(a,d,d+drop,a+drop,stone,-along)
	builder.quad(c,b,b+drop,c+drop,stone,along)

func _house_window(builder: RefCounted,center: Vector3,along: Vector3,normal: Vector3,wood: Color) -> void:
	_panel(builder,center,along*0.57,0.48,wood,normal)
	_panel(builder,center+normal*0.015,along*0.35,0.42,Color("#274554"),normal)
	_panel(builder,center+normal*0.026,along*0.025,0.41,Color("#dcc69d"),normal)
	_panel(builder,center+normal*0.041-Vector3.UP*0.48,along*0.62,0.053,Color("#bdab8b"),normal)

func _banana(builder: RefCounted,p: Vector3,scale: float,rotation: float) -> void:
	var height: float = 1.31*scale
	builder.frustum(p-Vector3.UP*0.14,0.145*scale,0.085*scale,height+0.14,6,Color("#8e8339"),rotation)
	# A young upright spear, mature spreading blades and drooping old leaves.
	# Spiral phyllotaxis breaks the identical umbrella silhouette in each row.
	for i: int in range(9):
		var angle: float = rotation+float(i)*2.399963
		var age: float = float(i)/8.0
		var direction := Vector3(cos(angle),0,sin(angle))
		var across := Vector3(-direction.z,0,direction.x)
		var origin: Vector3 = p+Vector3.UP*(height-0.29*scale*age)
		var length: float = (0.53+smoothstep(0.0,0.6,age)*1.23+float(i%3)*0.073)*scale
		var green: Color = Color("#aacb35").lerp(Color("#216234"),age*0.87)
		var rise: float = lerpf(1.48,-0.52,smoothstep(0.0,0.94,age))
		var previous_left:=origin;var previous_right:=origin;var previous_ridge:=origin
		for j: int in range(1,5):
			var t: float = float(j)*0.25
			var arch: float = (sin(PI*t)*(0.35+age*0.35)+t*rise)*scale
			var center: Vector3 = origin+direction*(length*t)+Vector3.UP*arch
			var width: float = sin(PI*t)*(0.24+age*0.26)*scale
			var ridge: Vector3 = center+Vector3.UP*(width*0.21)
			var left: Vector3 = center+across*width-Vector3.UP*(width*0.17)
			var right: Vector3 = center-across*width-Vector3.UP*(width*0.33)
			if i>3 and j==2: left -= across*width*0.25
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
	builder.frustum(p-Vector3.UP*0.18,0.205*scale,0.105*scale,3.55*scale,6,Color("#74452d"),rotation)
	for i: int in range(4):
		var base: Vector3 = p+Vector3.UP*((2.1+0.73*i)*scale)
		var crown: Vector3 = base+Vector3.UP*1.72*scale
		var radius: float = (1.54-0.24*i)*scale
		var shade: Color = Color("#15563e").lerp(Color("#548735"),float(i)*0.27)
		var rim: PackedVector3Array = builder.ring(base,radius,10,rotation+float(i)*0.63)
		for j: int in range(rim.size()):
			var branch: Vector3 = rim[j]-base
			rim[j] = base+branch*(1.0 if j%2==0 else 0.63)+Vector3.UP*(sin(float(j)*1.7+rotation)*0.31*scale)
		for j: int in range(rim.size()):
			var a: Vector3 = rim[j]
			var b: Vector3 = rim[(j+1)%rim.size()]
			builder.triangle(a,b,crown,shade.lightened(float(j%3)*0.034),Vector3.UP)
			builder.triangle(a,b,base-Vector3.UP*0.4*scale,shade.darkened(0.22),Vector3.DOWN)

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
		var color: Color=Color("#3b3541").lerp(Color("#9b8872"),_rng.randf_range(0.15,0.55))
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
			var road_distance: float = _road_distances[z*_grid_width+x]
			var h: float = _height(px,pz)
			var elevation: float = h/_manifest.scale_factor+_manifest.origin_elevation_m
			if elevation<12 or road_distance<ROAD_HALF+SHOULDER+2.6: continue
			var slope: float = Vector2(_height(px+3,pz)-_height(px-3,pz),_height(px,pz+3)-_height(px,pz-3)).length()/6
			var field: float = _noise.get_noise_2d(px*0.25+200,pz*0.25)
			var cell:=Vector2i(floori(px/150.0),floori(pz/150.0))
			if not plant_chunks.has(cell): plant_chunks[cell]=MeshBuilder.new()
			var plants: RefCounted=plant_chunks[cell]
			if slope>0.62 and road_distance<32 and road_distance>8.9 and field>-0.44:
				var p:=Vector3(px,h-0.18,pz)
				var size: float = _rng.randf_range(0.55,1.45)
				if road_distance>ROAD_HALF+SHOULDER+size+1.5:
					var hue: Color = Color("#272433").lerp(Color("#735049"),_rng.randf_range(0.0,0.75))
					_rock(rocks,p,size,_rng.randf_range(0,TAU),hue)
					rock_count+=1
			if elevation<275 and road_distance<36 and slope<0.58 and field>-0.24:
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
				if road_distance<72 or (x%6==0 and z%6==0):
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

func _shrub_mesh() -> ArrayMesh:
	# Three overlapping, faceted cushions with patches of golden blooms.
	var shrub = MeshBuilder.new()
	for i: int in range(3):
		var angle: float = float(i)*TAU/3.0
		var p := Vector3(cos(angle)*0.32,0.28,sin(angle)*0.32)
		var center: Vector3 = p+Vector3.UP*(0.12*float(i))
		var rim: PackedVector3Array = shrub.ring(center,0.49,6,angle)
		var top: Vector3 = center+Vector3.UP*0.43
		var color: Color = Color("#477c2b").lerp(Color("#9dac27"),float(i)*0.35)
		for j: int in range(6):
			var a: Vector3 = rim[j]
			var b: Vector3 = rim[(j+1)%6]
			shrub.triangle(a,b,top,color.lightened(float(j%2)*0.07),Vector3.UP)
			shrub.triangle(a,b,Vector3.DOWN*0.18,color.darkened(0.25),Vector3.DOWN)
		if i!=0:
			shrub.frustum(top-Vector3.UP*0.08,0.145,0.073,0.12,5,Color("#ffc533"),angle)
	return shrub.mesh()

func _strelitzia_mesh() -> ArrayMesh:
	var flower = MeshBuilder.new()
	# Folded, upright paddle leaves around orange sepals and a violet beak.
	for i: int in range(8):
		var angle: float = float(i)*2.399963
		var out := Vector3(cos(angle),0,sin(angle))
		var edge: Vector3 = out.cross(Vector3.UP)*0.19
		var base: Vector3 = Vector3.DOWN*0.10
		var tip: Vector3 = out*(0.68+float(i%2)*0.18)+Vector3.UP*(0.8+float(i%3)*0.32)
		var middle: Vector3 = tip*0.63+Vector3.UP*0.18
		var vein: Vector3 = middle+Vector3.UP*0.12
		var green: Color = Color("#207350").lerp(Color("#7ab03d"),float(i%3)*0.4)
		flower.quad(base,middle-edge,tip,vein,green,out)
		flower.quad(base,vein,tip,middle+edge,green.darkened(0.18),out)
	for side: float in [-1.0,1.0]:
		var stem := Vector3(side*0.15,-0.09,0)
		var height: float = 1.77+side*0.16
		flower.frustum(stem,0.046,0.033,height,5,Color("#88ab3c"))
		var head: Vector3 = stem+Vector3.UP*height
		var beak := Vector3(side*0.49,0.135,0)
		var wing := Vector3(0,0.075,0.085)
		flower.triangle(head-wing,head+beak,head+wing,Color("#633c92"),Vector3.UP)
		flower.triangle(head+Vector3.DOWN*0.10,head+beak,head+Vector3.UP*0.07,Color("#b72e32"),Vector3.BACK)
		for j: int in range(-1,2):
			var root_pos: Vector3 = head+beak*0.18
			var apex := Vector3(float(j)*0.30,0.54-0.09*absf(float(j)),float(j)*0.095)
			var width := Vector3(0.086,0,0.066)
			var mid: Vector3 = root_pos+apex*0.43
			flower.triangle(root_pos,mid-width,mid+width,Color("#ff620b"),Vector3.BACK)
			flower.triangle(mid-width,root_pos+apex,mid+width,Color("#ff9a17"),Vector3.BACK)
	return flower.mesh()

func _build_undergrowth() -> void:
	# Separate seed keeps dressing changes independent of collision placement.
	var rng := RandomNumberGenerator.new()
	rng.seed = 42028
	var shrubs: Dictionary = {}
	var flowers: Dictionary = {}
	for z: int in range(1,_grid_depth-1):
		for x: int in range(1,_grid_width-1):
			var i: int = z*_grid_width+x
			var distance: float = _road_distances[i]
			if distance<7.65 or distance>42.0: continue
			var elevation: float = _heights[i]/_manifest.scale_factor+_manifest.origin_elevation_m
			if elevation<7.0: continue
			var px: float = _grid_min.x+x*GRID_STEP+rng.randf_range(-0.88,0.88)
			var pz: float = _grid_min.y+z*GRID_STEP+rng.randf_range(-0.88,0.88)
			if _yards.has(Vector2i(floori(px/GRID_STEP),floori(pz/GRID_STEP))): continue
			var slope: float = Vector2(_heights[i+1]-_heights[i-1],_heights[i+_grid_width]-_heights[i-_grid_width]).length()/(2.0*GRID_STEP)
			var patch: float = _noise.get_noise_2d(px*1.65,pz*1.65)
			var chance: float = 0.32 if distance<13.0 else (0.18 if slope>0.6 else 0.068)
			if rng.randf()>chance*(1.0+patch*1.4): continue
			var flowering: bool = distance<14.0 and slope<0.6 and elevation<330.0 and rng.randf()<0.27
			var size: float = rng.randf_range(0.87,1.32) if flowering else rng.randf_range(0.58,1.58)
			var pose := Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*size),Vector3(px,_height(px,pz),pz))
			var cell := Vector2i(floori(px/150.0),floori(pz/150.0))
			var batches: Dictionary = flowers if flowering else shrubs
			if not batches.has(cell): batches[cell] = []
			batches[cell].append(pose)
	_add_plant_batches("Shrubs",_shrub_mesh(),shrubs)
	_add_plant_batches("Strelitzia",_strelitzia_mesh(),flowers)

func _add_plant_batches(label: String,mesh: ArrayMesh,batches: Dictionary) -> void:
	mesh.surface_set_material(0,_foliage_material)
	_save_resource(mesh,label.to_snake_case())
	var group: Node3D = _group(_prop_group,label)
	var count: int = 0
	for cell: Vector2i in batches:
		var poses: Array = batches[cell]
		var patch := PlantPatch.new()
		patch.name = "%s_%d_%d" % [label,cell.x+1000,cell.y+1000]
		patch.prototype = mesh
		patch.placements.assign(poses)
		# Explicit bounds keep culling centred on each patch on every backend.
		var bounds: AABB = poses[0] * mesh.get_aabb()
		for pose: Transform3D in poses:
			bounds = bounds.merge(pose * mesh.get_aabb())
		patch.custom_aabb = bounds
		patch.visibility_range_end = 260.0
		patch.visibility_range_end_margin = 25.0
		group.add_child(patch)
		patch.owner = _root
		count += poses.size()
	print("%s: %d instances in %d cells" % [label,count,batches.size()])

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
