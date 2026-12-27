extends SceneTree
## Offline Godot 4.7.2 baker for the 1:1 LP-1 scene. See the map README.
const Route = preload("res://tools/generate_time_map_route.gd")
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Road = preload("res://tools/generate_time_map_road.gd")
const Land = preload("res://tools/generate_time_map_land.gd")
const Mirador = preload("res://tools/generate_time_map_mirador.gd")
const BridgeParking = preload("res://tools/generate_time_bridge_parking.gd")
const Angustias=preload("res://tools/generate_time_angustias.gd")
const TerrainChunks=preload("res://tools/terrain_visual_chunks.gd")
const Plants = preload("res://tools/generate_time_map_plants.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const PlantPatch = preload("res://game/world/subida_al_time/plant_patch.gd")
const DIR := "res://game/world/subida_al_time/"
const OUT := DIR+"generated/"
const LAYERS := {"Terrain": WorldLayers.TERRAIN, "Roads": WorldLayers.ROAD,
	"Buildings": WorldLayers.BUILDINGS, "Props": WorldLayers.PROPS}
var map := MapRoot.new()
var groups := {}
var materials := {}
var route := Route.new()
var failed := false
var files := {}
var patches := 0

func _initialize() -> void:
	call_deferred("generate")

func read_data(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR+file+".json"))

func generate() -> void:
	var source: Dictionary = read_data("manifiesto-mapa")
	var profile: Dictionary = source.get("road_widths", {})
	if FileAccess.file_exists(DIR+"road_widths.json"):
		profile = read_data("road_widths")
	# Override only when explicitly requested. Untracked inputs must never
	# silently alter the bake made from the distributed database.
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--widths="):
			var path := arg.trim_prefix("--widths=")
			profile = JSON.parse_string(FileAccess.get_file_as_string(path))
	if profile.get("measurements",[]).is_empty():
		push_warning("No width survey. Using an estimated 6.2 m two-lane road.")
	map.name = "SubidaAlTime"
	map.manifest = load(DIR+"manifest.tres")
	if map.manifest == null or source.get("version") != 2 or not is_equal_approx(map.manifest.scale_factor,1.0) or not is_equal_approx(map.manifest.origin_elevation_m,source.origin.elevation_m):
		push_error("Manifest does not match the normalized v2 source")
		map.free()
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var geometry := folder(map,"Geometry")
	for key: String in LAYERS:
		groups[key] = folder(geometry,key)
	prepare_materials()
	var features: Array = read_data("osm_features")
	route.build(source,profile,read_data("survey"),features)
	if route.notes.max_grade > Route.MAX_GRADE+0.0001:
		push_error("Residual excessive grade after fitting")
		map.free()
		quit(1)
		return
	markers()
	var terrain := Ground.new()
	terrain.prepare(route,read_data("terrain"),read_data("horizon"))
	var houses: Array=read_data("buildings")
	var mirador:=Mirador.new()
	mirador.prepare(route,terrain,read_data("mirador_layout"),houses,features)
	var cement:=mirador.concrete.duplicate()
	var cement_count:=cement.size()
	cement.resize(16)
	materials.asphalt.set_shader_parameter("cement_count",cement_count)
	materials.asphalt.set_shader_parameter("cement_outline",cement)
	var bridge_parking:=BridgeParking.new()
	bridge_parking.prepare(route,terrain,read_data("bridge_parking_layout"))
	var angustias:=Angustias.new()
	angustias.prepare(route,terrain,read_data("angustias_layout"),houses)
	materials.angustias=angustias.road_material()
	# Refresh only the marking mask on the existing pavement after a visual
	# correction; the full bake remains the canonical geometry generator.
	if "--angustias-markings-only" in OS.get_cmdline_user_args():
		var path:=OUT+"angustias_pavement.res"
		var mesh:=load(path) as ArrayMesh
		if mesh==null:
			map.free();quit(1);return
		mesh.surface_set_material(0,materials.angustias)
		var error:=ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)
		var sign_path:=OUT+"angustias_signs.res"
		var sign_mesh:=load(sign_path) as ArrayMesh
		if error==OK and sign_mesh!=null:
			sign_mesh.surface_set_material(0,angustias.sign_material())
			error=ResourceSaver.save(sign_mesh,sign_path,ResourceSaver.FLAG_COMPRESS)
		map.free();quit(0 if error==OK else 1);return
	materials.angustias_sign=angustias.sign_material()
	var height_at:=func(p:Vector2,h:float)->float:return angustias.terrain_height(p,bridge_parking.terrain_height(p,mirador.terrain_height(p,h)))
	var access_at:=func(p:Vector2)->bool:return angustias.open_access(p) or bridge_parking.open_access(p) or mirador.open_access(p)
	terrain.configure_local_surface(Mirador.REGION,height_at,access_at)
	terrain.configure_local_surface(BridgeParking.REGION,height_at,access_at)
	terrain.configure_local_surface(Angustias.REGION,height_at,access_at)
	if "--start-refinement-only" in OS.get_cmdline_user_args():
		refresh_start(bridge_parking,angustias,terrain)
		terrain.local_surface=Callable()
		terrain.local_access=Callable()
		map.free()
		quit(1 if failed else 0)
		return
	map.player_start().transform=bridge_parking.player_pose()
	attach(map.get_node("TrafficRoutes"),bridge_parking.route_path(),"lp1_approach")
	attach(map.get_node("TrafficRoutes"),angustias.path(),"lp120_angustias")
	var land := Land.new()
	land.custom_mirador=true
	land.custom_angustias=true
	for poly: PackedVector2Array in mirador.exclusions(): land.exclude(poly)
	for poly: PackedVector2Array in bridge_parking.exclusions(): land.exclude(poly)
	for poly: PackedVector2Array in angustias.exclusions(): land.exclude(poly)
	land.bake(terrain,houses,features,read_data("cultivos"),add_mesh)
	mirador.bake(add_mesh,groups.Buildings)
	bridge_parking.bake(add_mesh)
	angustias.bake(add_mesh,groups.Props)
	var plants := Plants.new()
	plants.bake(land,add_plants)
	if not plants.stems.vertices.is_empty():
		add_collision(groups.Props,"TreeTrunks",WorldLayers.PROPS,plants.stems.vertices)
	var road := Road.new()
	road.bake(route,terrain,add_mesh,Vector2i(angustias.start_index,angustias.end_index))
	terrain.bake(terrain_tile)
	terrain.local_surface=Callable()
	terrain.local_access=Callable()
	ocean()
	var errors := map.validation_errors()
	if failed or not errors.is_empty():
		push_error("Aborting scene publication. Map validation: "+str(errors))
		map.free()
		quit(1)
		return
	var scene := PackedScene.new()
	var result := scene.pack(map)
	if result == OK:
		result = ResourceSaver.save(scene,DIR+"subida_al_time.tscn")
	if result == OK:
		print("Baked %d compressed resources, %d plant cells; MapRoot validation OK" % [files.size(), patches])
	else:
		push_error("Cannot save map: "+error_string(result))
	map.free()
	quit(0 if result == OK else 1)

func attach(parent: Node, child: Node, label: String) -> void:
	child.name = label
	parent.add_child(child)
	child.owner = map

func folder(parent: Node, label: String) -> Node3D:
	var group := Node3D.new()
	attach(parent,group,label)
	return group

func prepare_materials() -> void:
	var base := StandardMaterial3D.new()
	base.vertex_color_use_as_albedo = true
	base.vertex_color_is_srgb = true
	base.roughness = 0.94
	base.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials.flat = base
	var paths := {"asphalt":DIR+"lp1.gdshader","masonry":DIR+"masonry.gdshader",
		"start_parking":DIR+"start_parking_surface.gdshader","terrain":"res://game/world/diorama_terrain.gdshader","ocean":"res://game/world/diorama_ocean.gdshader"}
	for key: String in paths:
		var material := ShaderMaterial.new()
		material.shader = load(paths[key])
		if material.shader == null:
			failed = true
		materials[key] = material

func save(resource: Resource, label: String) -> void:
	var path := OUT+label.to_snake_case()+".res"
	if files.has(path) or ResourceSaver.save(resource,path,ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("Cannot write unique resource "+path)
		failed = true
		return
	resource.take_over_path(path)
	files[path] = true

func add_collision(parent: Node, label: String, layer: int, faces: PackedVector3Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	attach(parent,body,label)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	save(shape,label+"_collision")
	var collider := CollisionShape3D.new()
	collider.shape = shape
	attach(body,collider,"Collision")
	return body

func add_mesh(label: String, mesh: ArrayMesh, faces: PackedVector3Array, category: String, material: String, far_m: float) -> void:
	if mesh.get_surface_count() == 0:
		return
	var parent: Node = groups[category]
	if not faces.is_empty():
		parent = add_collision(parent,label,LAYERS[category],faces)
	mesh.surface_set_material(0,materials[material])
	save(mesh,label)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	if far_m > 0.0:
		instance.visibility_range_end = far_m
		instance.visibility_range_end_margin = 24
	if label.begins_with("Horizon") or material in ["ocean","angustias","angustias_sign"]:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attach(parent,instance,label if faces.is_empty() else "Mesh")

func terrain_tile(label: String, mesh: ArrayMesh, faces: PackedVector3Array) -> void:
	if label not in TerrainChunks.TARGETS:
		add_mesh(label,mesh,faces,"Terrain","terrain",0.0)
		return
	var parent:Node=groups.Terrain
	if not faces.is_empty():parent=add_collision(parent,label,WorldLayers.TERRAIN,faces)
	else:parent=folder(parent,label)
	var chunks:=TerrainChunks.split(mesh)
	for name:String in chunks:
		var part:ArrayMesh=chunks[name]
		part.surface_set_material(0,materials.terrain)
		save(part,label+"_"+name)
		var instance:=MeshInstance3D.new()
		instance.mesh=part
		attach(parent,instance,name)

func add_plants(label: String, mesh: ArrayMesh, cells: Dictionary, far_m: float) -> void:
	mesh.surface_set_material(0,materials.flat)
	save(mesh,label)
	var group := folder(groups.Props,label)
	for cell: Vector2i in cells:
		var poses: Array[Transform3D] = cells[cell]
		var patch := PlantPatch.new()
		patch.placements = poses
		patch.prototype = mesh
		patch.visibility_range_end = far_m
		patch.visibility_range_end_margin = 16.0
		var bounds := AABB(poses[0].origin,Vector3.ZERO)
		var template := mesh.get_aabb()
		for pose: Transform3D in poses:
			bounds = bounds.merge(pose*template)
		patch.custom_aabb = bounds.grow(0.5)
		if label in ["DryGrass","Shrubs","Bananas","Orchards"]:
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach(group,patch,"Cell_%d_%d" % [cell.x+100,cell.y+100])
		patches += 1

func ocean() -> void:
	var sea := Meshes.new()
	var y := 0.14 - route.origin
	for x: int in range(-15000,15000,500):
		for z: int in range(-15000,15000,500):
			var a := Vector3(x,y,z)
			var b := a+Vector3.RIGHT*500
			sea.quad(a,b,b+Vector3.BACK*500,a+Vector3.BACK*500,Color("247ba1"),Vector3.UP)
	add_mesh("Atlantic",sea.mesh(),PackedVector3Array(),"Terrain","ocean",0.0)

func marker(parent: Node, label: String, p: Vector3, direction: Vector3) -> void:
	var node := Marker3D.new()
	node.position = p
	node.basis = Basis.looking_at(direction,Vector3.UP)
	attach(parent,node,label)

func markers() -> void:
	var i := route.index(7.5)
	var p := route.centres[i]+route.rights[i]*route.widths[i]*0.25+Vector3.UP*0.21
	var direction := Vector3.UP.cross(route.rights[i])
	marker(map,"PlayerStart",p,direction)
	marker(folder(map,"PickupMarkers"),"finca_platanos",p,direction)
	marker(folder(map,"DeliveryMarkers"),"mirador_del_time",route.centres[-1]+Vector3.UP*0.2,Vector3.UP.cross(route.rights[-1]))
	var path := Path3D.new()
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	for v: Vector3 in route.centres:
		curve.add_point(v)
	path.curve = curve
	path.set_meta("road_widths_m",route.widths)
	path.set_meta("chainage_m",route.stations)
	path.set_meta("axis_offsets_m",route.offsets)
	path.set_meta("extra_pavement_m",route.extra)
	path.set_meta("width_source","PNOA approximate / interpolated" if not route.survey.is_empty() else "Estimated 6.2 m")
	path.set_meta("source_length_m",route.stations[-1])
	attach(folder(map,"TrafficRoutes"),path,"lp1_principal")
	print("PlayerStart s=",route.stations[i]," position=",p," right lane width=",route.widths[i]/2.0)

# Refresh only local visual resources; none of the scene, collision, terrain or route
# resources are saved. Generators stay canonical for later full rebuilds.
func refresh_start(parking:BridgeParking,angustias:Angustias,terrain:Ground)->void:
	var replace:=func(label:String,mesh:ArrayMesh,_faces:PackedVector3Array,_category:String,material:String,_far:float)->void:
		var path:=OUT+label.to_snake_case()+".res"
		var old:=load(path) as ArrayMesh
		if old==null or mesh==null:failed=true;return
		mesh.surface_set_material(0,materials[material])
		var error:=ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)
		if error!=OK:failed=true
		print("Start visual: ",label," ",error_string(error))
	parking.bake(replace)
	var pave:=load(OUT+"angustias_pavement.res") as ArrayMesh
	pave.surface_set_material(0,materials.angustias)
	if ResourceSaver.save(pave,OUT+"angustias_pavement.res",ResourceSaver.FLAG_COMPRESS)!=OK:failed=true
	angustias._walls_and_fence()
	replace.call("AngustiasSigns",angustias.sign_mesh.mesh(),PackedVector3Array(),"Props","angustias_sign",0.0)
	var road:=Road.new()
	road.route=route;road.dem=terrain
	for i:int in range(route.centres.size()-1):
		var span:=route.bridge_at((route.stations[i]+route.stations[i+1])*0.5)
		if span>=0:road.deck(i,span)
	for span:Dictionary in route.spans:road.supports(span)
	var old_decks:=load(OUT+"decks.res") as ArrayMesh
	var fresh:=road.bridges.mesh()
	# Retain original positions, normals and colours outside the first span.
	var old:=old_decks.surface_get_arrays(0)
	var new:=fresh.surface_get_arrays(0)
	var merged:=Meshes.new()
	var region:=Rect2(375,35,90,75)
	for pair:Array in [[old,false],[new,true]]:
		var arrays:Array=pair[0]
		var local:bool=pair[1]
		var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var c:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		for i:int in range(0,v.size(),3):
			var center:Vector3=(v[i]+v[i+1]+v[i+2])/3.0
			if region.has_point(Vector2(center.x,center.z))!=local:continue
			for j:int in range(3):
				merged.vertices.append(v[i+j]);merged.normals.append(n[i+j]);merged.colors.append(c[i+j])
	replace.call("Decks",merged.mesh(),PackedVector3Array(),"Props","flat",0.0)
