extends SceneTree
## Verify globally closed cuts across chunk boundaries, with identical visual and physics faces.
const GENERATED := "res://game/world/subida_al_time/generated/"

func _initialize() -> void:
	call_deferred("_run")

func _vertex_key(p: Vector3) -> String:
	return str(Vector3i((p*10000.0).round()))

func _edge_key(a: Vector3, b: Vector3) -> String:
	var ka := _vertex_key(a)
	var kb := _vertex_key(b)
	return ka+"|"+kb if ka < kb else kb+"|"+ka

func _run() -> void:
	var edges := {}
	var chunks := 0
	var triangles := 0
	var failures := 0
	for file: String in DirAccess.get_files_at(GENERATED):
		if not file.begins_with("cut_") or not file.ends_with(".res") or file.ends_with("_collision.res"):
			continue
		chunks += 1
		var mesh := load(GENERATED+file) as ArrayMesh
		var collider := load(GENERATED+file.trim_suffix(".res")+"_collision.res") as ConcavePolygonShape3D
		if mesh == null or collider == null or mesh.get_surface_count() != 1:
			push_error("Missing cut visual/collision resource: "+file)
			failures += 1
			continue
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var indices: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var faces := PackedVector3Array()
		if indices == null or indices.is_empty():
			faces = vertices
		else:
			for index: int in indices:
				faces.append(vertices[index])
		if faces.size() % 3 != 0 or faces != collider.get_faces():
			push_error("Visual/collision triangle mismatch: "+file)
			failures += 1
			continue
		for i: int in range(0, faces.size(), 3):
			triangles += 1
			var a := faces[i]
			var b := faces[i+1]
			var c := faces[i+2]
			if (b-a).cross(c-a).length_squared() < 0.0000000001:
				failures += 1
			for edge: String in [_edge_key(a,b),_edge_key(b,c),_edge_key(c,a)]:
				edges[edge] = int(edges.get(edge,0))+1
	var unsealed := 0
	for edge: String in edges:
		if edges[edge] != 2:
			unsealed += 1
			if unsealed <= 5:
				print("Non-manifold edge: ",edge," count=",edges[edge])
	if chunks == 0 or triangles == 0:
		failures += 1
	print("CUT topology: ",chunks," chunks; ",triangles," visual/collision triangles; ",edges.size()," edges; ",unsealed," non-manifold; ",failures," failures")
	quit(0 if failures == 0 and unsealed == 0 else 1)
