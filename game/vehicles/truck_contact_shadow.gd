extends Node3D
## Soft road-contact occlusion for the compatibility renderer. Visual only:
## the local support plane is already measured by TruckVisual on every tick.
const SHADER = preload("res://game/vehicles/truck_contact_shadow.gdshader")

var _body_shadow: MeshInstance3D
var _tyre_shadows: Array[MeshInstance3D] = []

func build() -> void:
	_body_shadow = _patch(Vector2(2.40, 3.60), 0.53)
	_body_shadow.position.y = 0.018
	for i: int in range(4):
		_tyre_shadows.append(_patch(Vector2(0.76, 0.95), 0.82))
	hide()

func follow_ground(hubs: Array[Node3D], radius: float, grounded: bool) -> void:
	visible = grounded
	if not grounded:
		return
	for i: int in range(mini(hubs.size(), _tyre_shadows.size())):
		var hub := hubs[i]
		var shadow := _tyre_shadows[i]
		shadow.position = Vector3(hub.position.x, hub.position.y - radius + 0.022, hub.position.z)
		shadow.rotation.y = hub.rotation.y

func _patch(size: Vector2, opacity: float) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("opacity", opacity)
	instance.material_override = material
	add_child(instance)
	return instance
