extends SceneTree
const DIR:="res://game/world/subida_al_time/"
const Chunks=preload("res://tools/terrain_visual_chunks.gd")
const EXPECTED_TRIANGLES:={"Dem_336_336":107897,"Dem_420_336":68575,"Dem_336_420":65989,"Dem_420_420":14558}
var failures:=0
func check(ok:bool,message:String)->void:
	if not ok:failures+=1;push_error(message)
func count_faces(mesh:ArrayMesh,counts:Dictionary,delta:int)->int:
	var arrays:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	for i:int in range(0,ids.size(),3):
		var key:=[v[ids[i]],v[ids[i+1]],v[ids[i+2]]]
		var remaining:int=counts.get(key,0)+delta
		if remaining==0:counts.erase(key)
		else:counts[key]=remaining
	return ids.size()/3
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var map:=load(DIR+"subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	var roads:=map.get_node("Geometry/Roads")
	check(roads.get_node_or_null("AngustiasPaint")==null,"Separate paint must not exist")
	var pavement:=roads.get_node("AngustiasPavement/Mesh") as MeshInstance3D
	var material:=pavement.mesh.surface_get_material(0) as ShaderMaterial
	if material==null:material=pavement.material_override as ShaderMaterial
	check(material!=null,"Missing road marking material")
	if material!=null:
		var mask:=material.get_shader_parameter("marking_mask") as Texture2D
		check(mask!=null and mask.get_width()==6000 and mask.get_height()==3720,"Missing metric mask")
	check(pavement.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Road must not cast shadow")
	var signs:=map.get_node("Geometry/Props/AngustiasSigns") as MeshInstance3D
	check(signs!=null and signs.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Sign faces must not cast shadows")
	if signs!=null:
		var sign_material:=signs.mesh.surface_get_material(0) as StandardMaterial3D
		check(sign_material!=null and sign_material.disable_fog and sign_material.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED,"Sign must stay readable")
	for name:String in Chunks.TARGETS:
		var tile:=map.get_node("Geometry/Terrain/"+name)
		check(tile.get_node_or_null("Collision")!=null,"Missing unchanged terrain collision: "+name)
		var counts:={};var total:=0;var parts:=0
		for child:Node in tile.get_children():
			if child is MeshInstance3D and child.name.begins_with("Visual_"):
				parts+=1;total+=count_faces(child.mesh,counts,1)
		check(parts>1 and total==EXPECTED_TRIANGLES[name],"Terrain triangle count changed: "+name)
		var source:=DIR+"generated/"+name.to_lower()+".res"
		if ResourceLoader.exists(source):
			var before:=count_faces(load(source),counts,-1)
			check(before==total and counts.is_empty(),"Geometry changed: "+name)
		print(name,": ",parts," parts; ",total," triangles")
	print("Angustias visual validation: ",failures," failures")
	quit(0 if failures==0 else 1)
