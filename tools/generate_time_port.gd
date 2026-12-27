extends "res://tools/generate_time_map.gd"
## Incremental offline pass. The published Time scene (including Angustias)
## supplies the original junction, terrain tiles and vegetation prototypes.
const Network=preload("res://tools/generate_time_port_network.gd")
const PortTerrain=preload("res://tools/generate_time_port_terrain.gd")
const PortRoad=preload("res://tools/generate_time_port_road.gd")
const PortLand=preload("res://tools/generate_time_port_land.gd")
const PORT_OUT:=DIR+"port/generated/"
const PATHS:={"LP120":"lp120_puerto","PortCircle":"puerto_glorieta","TaburienteReturn":"lp120_retorno",
	"QuayAccess":"puerto_muelle","PortExit":"puerto_salida","QuayReturn":"puerto_retorno",
	"TownAccess":"plaza_acceso","PlazaArrival":"plaza_entrada","PlazaReturn":"plaza_salida",
	"PlazaTurn":"plaza_giro","PlazaParking":"plaza_aparcamiento"}

func generate()->void:
	var scene:=load(DIR+"subida_al_time.tscn") as PackedScene
	map.free()
	map=scene.instantiate() as MapRoot
	if not map or not is_equal_approx(map.manifest.scale_factor,1.0) or not is_equal_approx(map.manifest.origin_elevation_m,Network.DATUM):
		push_error("Expected the 1:1 Time base scene")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PORT_OUT))
	for key:String in LAYERS:
		var parent:=map.get_node("Geometry/"+key)
		var old:=parent.get_node_or_null("Puerto")
		if old:
			old.free()
		groups[key]=folder(parent,"Puerto")
	var routes:=map.get_node("TrafficRoutes")
	for label:String in PATHS.values():
		var previous:=routes.get_node_or_null(label)
		if previous:
			previous.free()
	var net:=Network.new()
	net.prepare(read_data("port/atlas"),read_data("terrain"),map)
	if not is_finite(net.seam_y):
		map.free()
		quit(1)
		return
	for line:Network.Strip in net.lines:
		if PATHS.has(line.label):
			attach(routes,net.path(line),PATHS[line.label])
	prepare_materials()
	var asphalt:=ShaderMaterial.new()
	asphalt.shader=load(DIR+"port/pavement.gdshader")
	asphalt.set_shader_parameter("stop_m",net.stop_station)
	asphalt.set_shader_parameter("quay_m",net.quay_station)
	materials.port_asphalt=asphalt
	var soil:=PortTerrain.new()
	soil.bake(net,map,save,add_collision,groups.Terrain)
	var road:=PortRoad.new()
	road.bake(net,output)
	var landscape:=PortLand.new()
	landscape.bake(net,soil,read_data("cultivos"),read_data("buildings"),read_data("osm_features"),output,vegetation)
	var errors:=map.validation_errors()
	if failed or not errors.is_empty():
		push_error("Aborting publication. MapRoot: "+str(errors))
		map.free()
		quit(1)
		return
	var result:=scene.pack(map)
	if result==OK:
		result=ResourceSaver.save(scene,DIR+"subida_al_time.tscn")
	if result!=OK:
		push_error("Cannot save map: "+error_string(result))
	else:
		print("Puerto: ",files.size()," resources, ",patches," plant cells. MapRoot validation OK")
	map.free()
	quit(0 if result==OK else 1)

func save(resource:Resource,label:String)->void:
	var path:=PORT_OUT+label.to_snake_case()+".res"
	if files.has(path) or ResourceSaver.save(resource,path,ResourceSaver.FLAG_COMPRESS)!=OK:
		push_error("Cannot write unique port resource "+path)
		failed=true
		return
	resource.take_over_path(path)
	files[path]=true

func output(label:String,mesh:Variant,faces:Variant,category:String,material:String,far_m:float)->void:
	if category=="Label":
		var sign:=Label3D.new()
		sign.text=material if not material.is_empty() else "STOP"
		sign.position=mesh
		sign.basis=Basis.looking_at(-faces,Vector3.UP)
		sign.pixel_size=far_m if far_m>0.0 else 0.005
		if material in ["40","50"]:
			sign.modulate=Color("34373a") if material=="40" else Color("767877")
		sign.font_size=42
		sign.outline_size=0
		sign.double_sided=false
		sign.visibility_range_end=110
		attach(groups.Props,sign,label)
		return
	if mesh.get_surface_count()==0:
		return
	add_mesh(label,mesh,faces,category,material,far_m)
	if category=="Roads":
		var visual:=groups.Roads.get_node(label+"/Mesh") as MeshInstance3D
		visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func vegetation(label:String,cells:Dictionary,distance:float)->void:
	var prototype:=load(OUT+label.to_snake_case()+".res") as ArrayMesh
	var parent:=folder(groups.Props,label)
	for key:Vector2i in cells:
		var batch:=PlantPatch.new()
		batch.placements=cells[key]
		batch.prototype=prototype
		batch.visibility_range_end=distance
		batch.visibility_range_end_margin=18.0
		var bounds:=AABB(batch.placements[0].origin,Vector3.ZERO)
		for pose:Transform3D in batch.placements:
			bounds=bounds.merge(pose*prototype.get_aabb())
		batch.custom_aabb=bounds.grow(0.5)
		if label!="Palms":
			batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach(parent,batch,"Cell_%d_%d"%[key.x+100,key.y+100])
		patches+=1
