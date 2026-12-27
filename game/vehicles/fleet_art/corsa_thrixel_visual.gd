extends "res://game/vehicles/fleet_visual.gd"
## Preserve Thrixel's named meshes. The common visual owns suspension, roll,
## steering, wheel spin and the contact shadow; only the imported art is adapted.
const MODEL = preload("res://game/vehicles/corsa_cicar_thrixel_polished.glb")
const MODEL_SCALE := 1.30
const WHEEL_NAMES := ["wheel_FL", "wheel_FR", "wheel_RL", "wheel_RR"]

func _ready() -> void:
	super._ready()
	var imported: Node3D = MODEL.instantiate()
	imported.name = "Thrixel"
	_sprung.add_child(imported)
	imported.rotation.y = PI
	imported.scale = Vector3.ONE * MODEL_SCALE
	for index: int in range(WHEEL_NAMES.size()):
		var source := imported.find_child(WHEEL_NAMES[index], true, false) as Node3D
		assert(source != null, "Missing named Thrixel wheel")
		source.reparent(_wheels[index], true)
		# The imported pivot is the measured hub center. Reset only tiny float
		# roundoff, preserving the original orientation and uniform model scale.
		assert(source.position.length() < 0.001, "Imported wheel pivot mismatch")
		source.position = Vector3.ZERO
