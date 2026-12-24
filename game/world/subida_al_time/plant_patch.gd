extends MultiMeshInstance3D
## Store the transforms in the scene. The headless rendering backend discards
## MultiMesh buffer writes, so build the GPU instances when the map is loaded.
@export var prototype: ArrayMesh
@export var placements: Array[Transform3D] = []

func _ready() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = prototype
	batch.instance_count = placements.size()
	for i: int in range(placements.size()):
		batch.set_instance_transform(i, placements[i])
	multimesh = batch
