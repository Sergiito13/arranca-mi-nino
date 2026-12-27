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
	_prepare_lettering(imported)
	for index: int in range(WHEEL_NAMES.size()):
		var source := imported.find_child(WHEEL_NAMES[index], true, false) as Node3D
		assert(source != null, "Missing named Thrixel wheel")
		source.reparent(_wheels[index], true)
		# The imported pivot is the measured hub center. Reset only tiny float
		# roundoff, preserving the original orientation and uniform model scale.
		assert(source.position.length() < 0.001, "Imported wheel pivot mismatch")
		source.position = Vector3.ZERO

# The embedded source images contain no mip chain. Make each one once per
# scene so thin lettering stays stable at the chase-camera's oblique angle.
func _prepare_lettering(imported: Node3D) -> void:
	var cache: Dictionary[Texture2D, StandardMaterial3D] = {}
	for part: String in ["door_FL", "door_FR", "plate_front", "plate_rear"]:
		var mesh_instance := imported.find_child(part, true, false) as MeshInstance3D
		assert(mesh_instance != null, "Missing named Thrixel lettering part")
		for surface: int in range(mesh_instance.mesh.get_surface_count()):
			var original := mesh_instance.mesh.surface_get_material(surface) as StandardMaterial3D
			if original == null or original.albedo_texture == null:
				continue
			var source: Texture2D = original.albedo_texture
			if not cache.has(source):
				var pixels: Image = source.get_image()
				if not pixels.has_mipmaps() and pixels.generate_mipmaps() != OK:
					push_error("Cannot generate Corsa lettering mipmaps")
					continue
				var material := original.duplicate() as StandardMaterial3D
				material.albedo_texture = ImageTexture.create_from_image(pixels)
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				cache[source] = material
			mesh_instance.set_surface_override_material(surface, cache[source])
