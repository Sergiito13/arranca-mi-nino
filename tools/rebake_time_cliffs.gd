extends SceneTree
## Deterministic selective rebake of the existing cut resources. The scene and
## all other map assets remain byte-for-byte unchanged. If cut labels change,
## stop before writing; use the complete generate_time_map.gd baker instead.
const Route = preload("res://tools/generate_time_map_route.gd")
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Road = preload("res://tools/generate_time_map_road.gd")
const Angustias=preload("res://tools/generate_time_angustias.gd")
const Mirador=preload("res://tools/generate_time_map_mirador.gd")
const Parking=preload("res://tools/generate_time_bridge_parking.gd")
const DIR := "res://game/world/subida_al_time/"
const OUT := DIR+"generated/"
var chunks := {}

func _initialize() -> void:
	call_deferred("_run")

func _read(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR+file+".json"))

func _chunk(label: String, mesh: ArrayMesh, faces: PackedVector3Array) -> void:
	chunks[label.to_snake_case()] = {"mesh":mesh,"faces":faces}

func _run() -> void:
	var route := Route.new()
	var source: Dictionary = _read("manifiesto-mapa")
	route.build(source,_read("road_widths"),_read("survey"),_read("osm_features"))
	var terrain := Ground.new()
	terrain.prepare(route,_read("terrain"),_read("horizon"))
	var road := Road.new()
	var mirador:=Mirador.new()
	var houses:Array=_read("buildings")
	mirador.prepare(route,terrain,_read("mirador_layout"),houses,_read("osm_features"))
	var parking:=Parking.new()
	parking.prepare(route,terrain,_read("bridge_parking_layout"))
	var angustias:=Angustias.new()
	angustias.prepare(route,terrain,_read("angustias_layout"),houses)
	var height_at:=func(p:Vector2,h:float)->float:return angustias.terrain_height(p,parking.terrain_height(p,mirador.terrain_height(p,h)))
	var access_at:=func(p:Vector2)->bool:return angustias.open_access(p) or parking.open_access(p) or mirador.open_access(p)
	terrain.configure_local_surface(Mirador.REGION,height_at,access_at)
	terrain.configure_local_surface(Parking.REGION,height_at,access_at)
	terrain.configure_local_surface(Angustias.REGION,height_at,access_at)
	road.bake_cliffs(route,terrain,_chunk,Vector2i(angustias.start_index,angustias.end_index))
	terrain.local_surface=Callable()
	terrain.local_access=Callable()
	var expected := {}
	for file: String in DirAccess.get_files_at(OUT):
		if file.begins_with("cut_") and file.ends_with(".res") and not file.ends_with("_collision.res"):
			expected[file.trim_suffix(".res")] = true
	if expected.size() != chunks.size():
		push_error("Cut resource labels changed; run full baker instead. Old %d vs new %d" % [expected.size(),chunks.size()]); quit(1); return
	for label: String in chunks:
		if not expected.has(label) or not FileAccess.file_exists(OUT+label+"_collision.res"):
			push_error("New cut label: "+label); quit(1); return
	# Resources retain their paths, material and collision configuration.
	# Check every input before replacing a single asset.
	for label: String in chunks:
		var existing: ArrayMesh = load(OUT+label+".res") as ArrayMesh
		if existing == null or existing.get_surface_count() != 1:
			push_error("Missing existing cut mesh: "+label); quit(1); return
		var mesh: ArrayMesh = chunks[label].mesh
		mesh.surface_set_material(0,existing.surface_get_material(0))
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(chunks[label].faces)
		chunks[label].shape = shape
	for label: String in chunks:
		if ResourceSaver.save(chunks[label].mesh,OUT+label+".res",ResourceSaver.FLAG_COMPRESS) != OK or ResourceSaver.save(chunks[label].shape,OUT+label+"_collision.res",ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("Cut write failed: "+label); quit(1); return
	print("Rebaked %d cut chunks only; unchanged scene and other meshes" % chunks.size())
	quit()
