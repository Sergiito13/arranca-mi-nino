extends SceneTree
## Add conservative index-only LODs to the heaviest terrain visual resources.
## Does not rebake the road, alter any original vertex, or touch collisions.
## Usage: godot --headless --path . --script res://tools/bake_terrain_lods.gd -- --apply
## Optional --port-only after the incremental Puerto map generator.
const MAP: String = "res://game/world/subida_al_time/subida_al_time.tscn"
const MIN_TRIANGLES: int = 8000
const MAX_ERROR: float = 2.0

func _initialize() -> void:
	var apply: bool = "--apply" in OS.get_cmdline_user_args()
	var port_only: bool = "--port-only" in OS.get_cmdline_user_args()
	var map: Node = load(MAP).instantiate()
	var visited: Dictionary = {}
	var changed: int = 0
	var total: int = 0
	var low: int = 0
	var failures: int = 0
	for child: Node in map.get_node("Geometry/Terrain").find_children("*", "MeshInstance3D", true, false):
		var source := (child as MeshInstance3D).mesh as ArrayMesh
		if source == null or source.get_surface_count() != 1 or visited.has(source.resource_path):
			continue
		var path: String = source.resource_path
		if not path.begins_with("res://game/world/subida_al_time/") or not path.ends_with(".res"):
			continue
		if port_only and not path.begins_with("res://game/world/subida_al_time/port/generated/"):
			continue
		visited[path] = true
		var old_surfaces: Array = source.get("_surfaces")
		if port_only and not old_surfaces.is_empty() and old_surfaces[0].has("lods"):
			continue
		var arrays: Array = source.surface_get_arrays(0)
		if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_INDEX] == null:
			continue
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.size() < MIN_TRIANGLES * 3:
			continue
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, source.surface_get_material(0))
		importer.generate_lods(25.0, 60.0, [])
		if importer.get_surface_arrays(0)[Mesh.ARRAY_VERTEX] != arrays[Mesh.ARRAY_VERTEX]:
			continue
		var original_boundary: Dictionary = boundary(indices)
		var lods: Dictionary = {}
		for level: int in range(importer.get_surface_lod_count(0)):
			var error: float = importer.get_surface_lod_size(0, level)
			var reduced: PackedInt32Array = importer.get_surface_lod_indices(0, level)
			if error <= 0.0 or error > MAX_ERROR or reduced.is_empty() or boundary(reduced) != original_boundary:
				continue
			lods[error] = reduced
		if lods.is_empty():
			continue
		# Use Godot to encode only the new LOD index buffers. Copy those
		# into the original serialized surface; re-encoding all arrays
		# can re-quantize otherwise unchanged normals. Pinned Godot 4.7.2.
		var encoded := ArrayMesh.new()
		encoded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		var original: Array = source.get("_surfaces")
		var generated: Array = encoded.get("_surfaces")
		if original.size() != 1 or generated.size() != 1 or not generated[0].has("lods"):
			continue
		if original[0].vertex_count != generated[0].vertex_count or original[0].index_data.size() != generated[0].index_data.size():
			continue
		var surfaces: Array = original.duplicate(true)
		surfaces[0]["lods"] = generated[0]["lods"]
		var result := ArrayMesh.new()
		result.set("_surfaces", surfaces)
		result.resource_name = source.resource_name
		if result.surface_get_arrays(0) != arrays:
			print("Skipped changed base arrays: ", path)
			continue
		if apply and ResourceSaver.save(result, path, ResourceSaver.FLAG_COMPRESS) != OK:
			failures += 1
			continue
		var smallest: int = indices.size()
		for value: PackedInt32Array in lods.values():
			smallest = mini(smallest, value.size())
		changed += 1
		total += indices.size() / 3
		low += smallest / 3
		print("Terrain LOD ", path, " ", indices.size()/3, " -> ", smallest/3, " (", lods.size(), " levels; boundaries/base exact)")
	map.free()
	print("Terrain LOD: ", changed, " resources; triangles ", total, " -> ", low, "; errors ", failures)
	quit(0 if failures == 0 and changed > 0 else 1)

static func boundary(indices: PackedInt32Array) -> Dictionary:
	var edges: Dictionary = {}
	for i: int in range(0, indices.size(), 3):
		for j: int in range(3):
			var a: int = indices[i+j]
			var b: int = indices[i+(j+1)%3]
			var key := Vector2i(mini(a,b), maxi(a,b))
			edges[key] = int(edges.get(key, 0)) + 1
	var result: Dictionary = {}
	for edge: Vector2i in edges:
		if edges[edge] == 1:
			result[edge] = true
	return result
