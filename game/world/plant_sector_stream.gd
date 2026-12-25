extends RefCounted
## Visual streaming for existing geographic vegetation cells. Collision bodies,
## terrain, roads, landmarks and the ocean are never unloaded or altered.
const Patch = preload("res://game/world/subida_al_time/plant_patch.gd")
const PRELOAD_MARGIN_M: float = 80.0
const RELEASE_MARGIN_M: float = 160.0
const DETAIL_NEAR_M: float = 120.0
const DETAIL_FAR_M: float = 150.0
const MAX_CHANGES: int = 8
const UPDATE_INTERVAL: float = 0.1

class Cell:
	var patch: Patch
	var bounds: AABB
	var far_mesh: ArrayMesh
	var distance: float = 0.0
	var far: bool = false

var _cells: Array[Cell] = []
var _far_cache: Dictionary = {}
var _elapsed: float = 0.0

func prepare(map: Node) -> void:
	_cells.clear()
	_far_cache.clear()
	for node: Node in map.find_children("*", "MultiMeshInstance3D", true, false):
		if not node is Patch:
			continue
		var patch: Patch = node
		if patch.placements.is_empty() or patch.prototype == null or patch.visibility_range_end <= 0.0:
			continue
		patch.sector_managed = true
		var cell := Cell.new()
		cell.patch = patch
		# MapRoot uses identity transform; calculate bounds off-tree.
		var local_to_map: Transform3D = patch.transform
		var ancestor: Node = patch.get_parent()
		while ancestor != null and ancestor != map:
			if ancestor is Node3D:
				local_to_map = (ancestor as Node3D).transform * local_to_map
			ancestor = ancestor.get_parent()
		cell.bounds = local_to_map * patch.custom_aabb
		var id: int = patch.prototype.get_instance_id()
		if not _far_cache.has(id):
			_far_cache[id] = authored_far_mesh(patch.prototype)
		cell.far_mesh = _far_cache[id] as ArrayMesh
		_cells.append(cell)

func bind(origin: Vector3) -> void:
	prime(origin, origin)

func warmup_step(origin: Vector3) -> float:
	_update(origin, origin, MAX_CHANGES)
	var required: int = 0
	var resident: int = 0
	for cell: Cell in _cells:
		if cell.distance <= cell.patch.visibility_range_end + PRELOAD_MARGIN_M:
			required += 1
			if cell.patch.multimesh != null:
				resident += 1
	return float(resident) / required if required > 0 else 1.0

func prime(vehicle: Vector3, camera: Vector3) -> void:
	# Synchronous prewarm at initial spawn/reset so nearby vegetation is
	# complete before the first rendered frame. Other cells remain lazy.
	_update(vehicle, camera, _cells.size())

func tick(delta: float, vehicle: Vector3, camera: Vector3) -> void:
	_elapsed += delta
	if _elapsed < UPDATE_INTERVAL:
		return
	_elapsed = 0.0
	_update(vehicle, camera, MAX_CHANGES)

func _update(vehicle: Vector3, camera: Vector3, budget: int) -> void:
	var pending: Array[Cell] = []
	for cell: Cell in _cells:
		cell.distance = minf(distance_to_bounds(vehicle, cell.bounds), distance_to_bounds(camera, cell.bounds))
		var limit: float = cell.patch.visibility_range_end
		var loaded: bool = cell.patch.multimesh != null
		if loaded and cell.distance > limit + RELEASE_MARGIN_M:
			cell.patch.deactivate()
			cell.far = false
			continue
		if not loaded and cell.distance <= limit + PRELOAD_MARGIN_M:
			pending.append(cell)
		elif loaded and cell.far_mesh != null:
			var far: bool = cell.distance > (DETAIL_NEAR_M if cell.far else DETAIL_FAR_M)
			if far != cell.far:
				pending.append(cell)
	pending.sort_custom(func(a: Cell, b: Cell) -> bool: return a.distance < b.distance)
	for index: int in range(mini(budget, pending.size())):
		var cell: Cell = pending[index]
		cell.far = cell.far_mesh != null and cell.distance > (DETAIL_NEAR_M if cell.far else DETAIL_FAR_M)
		cell.patch.activate(cell.far_mesh if cell.far else cell.patch.prototype)

static func distance_to_bounds(point: Vector3, bounds: AABB) -> float:
	# Horizontal distance is deliberately conservative for steep terrain;
	# a sector never disappears simply because the camera looks uphill.
	var x: float = clampf(point.x, bounds.position.x, bounds.end.x)
	var z: float = clampf(point.z, bounds.position.z, bounds.end.z)
	return Vector2(point.x - x, point.z - z).length()

static func authored_far_mesh(source: ArrayMesh) -> ArrayMesh:
	# The map bake appends a separately authored distant silhouette after
	# the contiguous near index range (tree_lod in the generator). Reuse
	# that exact tail rather than inventing or decimating real-world detail.
	if source.get_surface_count() != 1:
		return null
	var arrays: Array = source.surface_get_arrays(0)
	if arrays.size() != Mesh.ARRAY_MAX:
		return null
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] if arrays[Mesh.ARRAY_VERTEX] != null else PackedVector3Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty() or indices.size() >= vertices.size() or (vertices.size() - indices.size()) % 3 != 0:
		return null
	for i: int in range(indices.size()):
		if indices[i] != i:
			return null
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	if normals.size() != vertices.size() or colors.size() != vertices.size():
		return null
	var first: int = indices.size()
	var far_arrays: Array = []
	far_arrays.resize(Mesh.ARRAY_MAX)
	far_arrays[Mesh.ARRAY_VERTEX] = vertices.slice(first)
	far_arrays[Mesh.ARRAY_NORMAL] = normals.slice(first)
	far_arrays[Mesh.ARRAY_COLOR] = colors.slice(first)
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, far_arrays)
	result.surface_set_material(0, source.surface_get_material(0))
	return result

func active_count() -> int:
	var count: int = 0
	for cell: Cell in _cells:
		if cell.patch.multimesh != null:
			count += 1
	return count

func far_count() -> int:
	var count: int = 0
	for cell: Cell in _cells:
		if cell.far and cell.patch.multimesh != null:
			count += 1
	return count

func sector_count() -> int:
	return _cells.size()
