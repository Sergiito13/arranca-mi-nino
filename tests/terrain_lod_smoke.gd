extends SceneTree
# Confirm stored LODs are smaller, boundary-safe and use existing vertices.
const Baker = preload("res://tools/bake_terrain_lods.gd")
func _initialize()->void:
	var map: Node=load("res://game/world/subida_al_time/subida_al_time.tscn").instantiate()
	var seen: Dictionary={}
	var checked: int=0
	var levels: int=0
	for node: Node in map.get_node("Geometry/Terrain").find_children("*","MeshInstance3D",true,false):
		var mesh: ArrayMesh=(node as MeshInstance3D).mesh as ArrayMesh
		if mesh==null or mesh.get_surface_count()!=1 or seen.has(mesh.resource_path):
			continue
		seen[mesh.resource_path]=true
		var surfaces: Array=mesh.get("_surfaces")
		if surfaces.is_empty() or not surfaces[0].has("lods"):continue
		var surface: Dictionary=surfaces[0]
		var base: PackedInt32Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var original_boundary: Dictionary=Baker.boundary(base)
		var width: int=surface.index_data.size()/surface.index_count
		var lods: Array=surface.lods
		if lods.size()%2!=0 or not width in [2,4] or base.is_empty():
			push_error("Invalid stored terrain LOD layout");map.free();quit(1);return
		for i: int in range(0,lods.size(),2):
			var error: float=lods[i]
			var bytes: PackedByteArray=lods[i+1]
			var count: int=bytes.size()/width
			var indices:=PackedInt32Array()
			indices.resize(count)
			if error<=0.0 or error>2.0 or count>=base.size() or count%3!=0:
				push_error("LOD is not conservative");map.free();quit(1);return
			for j: int in range(count):
				indices[j]=bytes.decode_u16(j*width) if width==2 else bytes.decode_u32(j*width)
				if indices[j]>=surface.vertex_count:
					push_error("LOD index exceeds vertex count");map.free();quit(1);return
			if Baker.boundary(indices)!=original_boundary:
				push_error("LOD altered terrain boundary: "+mesh.resource_path);map.free();quit(1);return
			levels+=1
		checked+=1
	map.free()
	print("Terrain LOD: ",checked," resources, ",levels," levels, base vertex indices and boundary edges valid.")
	quit(0 if checked>=80 else 1)
