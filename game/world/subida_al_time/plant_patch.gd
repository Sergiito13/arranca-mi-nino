extends MultiMeshInstance3D
## Store the transforms in the scene. The headless rendering backend discards
## MultiMesh buffer writes, so keep the authoritative placements.
@export var prototype: ArrayMesh
@export var placements: Array[Transform3D] = []

# Direct map scenes (editor, bake, contract tests) retain the original eager
# behaviour. A driving session opts into spatially managed visual batches.
var sector_managed: bool = false

func _ready() -> void:
	if not sector_managed:
		activate(prototype)

func activate(mesh: ArrayMesh) -> void:
	if mesh == null:
		return
	if multimesh != null:
		if multimesh.mesh != mesh:
			multimesh.mesh = mesh
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	for i: int in range(placements.size()):
		batch.set_instance_transform(i, placements[i])
	multimesh = batch

func deactivate() -> void:
	multimesh = null
