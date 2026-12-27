extends SceneTree
const DIR:="res://game/world/subida_al_time/"
const Chunks=preload("res://tools/terrain_visual_chunks.gd")
const Markings=preload("res://tools/generate_angustias_markings.gd")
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
func polygon_area(poly:PackedVector2Array)->float:
	var sum:=0.0
	for i:int in range(poly.size()):sum+=poly[i].cross(poly[(i+1)%poly.size()])
	return absf(sum)*0.5
func ink(maker:RefCounted,p:Vector2)->float:
	var pixel:=Vector2i(((p-Markings.REGION.position)*Markings.PPM).floor())
	return maker.image.get_pixel(pixel.x,pixel.y).r
func check_templates()->void:
	var arrow:=Markings.straight_arrow()
	check(is_equal_approx(polygon_area(arrow),1.2),"M-5.2 arrow area must be 1.20 m2")
	var yield_area:=0.0
	for part:PackedVector2Array in Markings.yield_shape():yield_area+=polygon_area(part)
	check(absf(yield_area-1.434)<0.01,"M-6.5 yield area must approximate 1.434 m2")
	var maker:=Markings.new()
	var road:=PackedVector2Array([Vector2(190,5),Vector2(245,5),Vector2(245,45),Vector2(190,45)])
	maker.prepare({"gate":[]},road,road)
	maker.arrow(Vector2(205,20),Vector2(0,-1))
	check(ink(maker,Vector2(205,18.3))>0.8 and ink(maker,Vector2(205,22.0))>0.8,"Arrow direction or shaft missing")
	check(ink(maker,Vector2(205.6,20))<0.1,"Arrow extends outside its stencil")
	maker.arrow(Vector2(205,32),Vector2(0,-1),-1)
	check(ink(maker,Vector2(203.5,31.2))>0.8,"A315 combined arrow needs left branch")
	maker.yield_mark(Vector2(215,20),Vector2(0,-1))
	check(ink(maker,Vector2(215,18.45))>0.8 and ink(maker,Vector2(215,20))<0.1,"Yield needs wide base and hollow centre")
	check(ink(maker,Vector2(215,21.3))>0.8 and ink(maker,Vector2(215,22.0))<0.1,"Yield tip must face approaching driver")
	maker.polyline(PackedVector2Array([Vector2(225,10),Vector2(225,30)]),Markings.CENTRE_WIDTH,Markings.CENTRE_DASH,Markings.CENTRE_GAP)
	check(ink(maker,Vector2(225,11))>0.8 and ink(maker,Vector2(225,15))<0.1 and ink(maker,Vector2(225,18))>0.8,"M-1.3 phase (2 m paint / 5.5 m gap)")
	var island:=PackedVector2Array([Vector2(232,20),Vector2(238,20),Vector2(238,30),Vector2(232,30)])
	maker.hatch_island(island,Vector2(0,-1))
	check(ink(maker,Vector2(235,25))>0.8 and ink(maker,Vector2(235,26.56))<0.1,"M-7.2 chevron band and gap")
	check(ink(maker,Vector2(231.5,25))<0.1,"Chevron spilled beyond island")
func check_start_details(map:MapRoot)->void:
	var parking:=map.get_node("Geometry/Roads/BridgeParkingSurface/Mesh") as MeshInstance3D
	var material:=parking.mesh.surface_get_material(0) as ShaderMaterial
	check(material!=null and material.shader.resource_path.ends_with("start_parking_surface.gdshader"),"Parking and pavers need separate local material")
	var paint:=map.get_node("Geometry/Roads/BridgeParkingPaint") as MeshInstance3D
	var paint_colors:PackedColorArray=paint.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var yellow:=0;var white:=0
	for c:Color in paint_colors:
		if c.r>0.64 and c.g>0.50 and c.b<0.35:yellow+=1
		if c.r>0.80 and c.g>0.80 and c.b>0.65:white+=1
	check(yellow>0 and white>0,"A282-A299: yellow roadway and white parking paint")
	var deck:=map.get_node("Geometry/Props/Decks/Mesh") as MeshInstance3D
	var arrays:=deck.mesh.surface_get_arrays(0)
	var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var blue:=0;var amber:=0
	for i:int in range(positions.size()):
		var p:=positions[i]
		if not Rect2(375,35,90,75).has_point(Vector2(p.x,p.z)):continue
		var c:=colors[i]
		if c.b>0.55 and c.r<0.25:blue+=1
		if c.r>0.65 and c.g>0.5 and c.b<0.3:amber+=1
	check(blue>0 and amber>0,"A302-A308: blue rails and amber reflectors")
	print("Start visual: yellow paint=",yellow," white=",white," blue rail=",blue," amber=",amber)
func _initialize()->void:call_deferred("_run")
func _run()->void:
	check_templates()
	var map:=load(DIR+"subida_al_time.tscn").instantiate() as MapRoot
	root.add_child(map)
	check_start_details(map)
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
