extends Node3D

# Original low-poly model made solely of procedural primitives. No manufacturer marks.
func _ready() -> void:
	var white: StandardMaterial3D = _material(Color("#f4eddd"))
	var dark: StandardMaterial3D = _material(Color("#263332"))
	var rubber: StandardMaterial3D = _material(Color("#252626"))
	var metal: StandardMaterial3D = _material(Color("#9a9f98"))
	var glass: StandardMaterial3D = _material(Color("#395c71"))
	var wood: StandardMaterial3D = _material(Color("#98613f"))
	var rail: StandardMaterial3D = _material(Color("#bd8652"))
	var amber: StandardMaterial3D = _material(Color("#ffe1a0"))
	var red: StandardMaterial3D = _material(Color("#dd5239"))
	_box(Vector3(1.86, 0.26, 4.2), Vector3(0, 0.5, 0), dark)
	_box(Vector3(1.89, 1.37, 1.72), Vector3(0, 1.23, -1.07), white)
	_box(Vector3(1.98, 0.13, 1.83), Vector3(0, 1.97, -1.07), white)
	_box(Vector3(1.58, 0.48, 0.04), Vector3(0, 1.55, -1.95), glass)
	_box(Vector3(1.57, 0.40, 0.04), Vector3(0, 1.65, -0.19), glass)
	for side: int in [-1, 1]:
		_box(Vector3(0.04, 0.48, 1.04), Vector3(side * 0.955, 1.55, -1.11), glass)
		_box(Vector3(0.06, 0.055, 0.20), Vector3(side * 0.966, 1.21, -0.70), dark)
		_box(Vector3(0.17, 0.07, 0.07), Vector3(side * 1.02, 1.54, -1.78), dark)
		_box(Vector3(0.14, 0.24, 0.13), Vector3(side * 1.12, 1.53, -1.78), dark)
		_box(Vector3(0.38, 0.18, 0.05), Vector3(side * 0.61, 0.95, -1.96), amber)
		_box(Vector3(0.25, 0.15, 0.05), Vector3(side * 0.69, 0.72, 2.12), red)
		_box(Vector3(0.13, 0.47, 2.16), Vector3(side * 0.93, 1.03, 0.98), wood)
		_box(Vector3(0.15, 0.10, 2.19), Vector3(side * 0.93, 1.26, 0.98), rail)
		for index: int in range(3):
			_box(Vector3(0.17, 0.51, 0.08), Vector3(side * 0.95, 1.02, 0.10 + index * 0.88), rail)
		for z: float in [-1.22, 1.26]:
			_wheel(Vector3(side * 0.89, 0.34, z), side, rubber, metal)
	_box(Vector3(1.98, 0.20, 2.14), Vector3(0, 0.72, 0.99), wood)
	_box(Vector3(1.95, 0.48, 0.13), Vector3(0, 1.03, 2.08), wood)
	_box(Vector3(1.95, 0.10, 0.15), Vector3(0, 1.26, 2.08), rail)
	_box(Vector3(1.92, 0.19, 0.17), Vector3(0, 0.56, -2.01), dark)
	_box(Vector3(0.74, 0.14, 0.05), Vector3(0, 0.92, -1.96), metal)
	var green: StandardMaterial3D = _material(Color("#8cad27"))
	var yellow: StandardMaterial3D = _material(Color("#f2c545"))
	var stem: StandardMaterial3D = _material(Color("#70552d"))
	for index: int in range(6):
		var x: float = -0.52 if index % 2 == 0 else 0.52
		var z: float = 0.24 + floorf(float(index) / 2.0) * 0.63
		_bunch(Vector3(x, 1.01, z), green if index % 3 != 0 else yellow, stem, float(index) * 0.7)

func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material

func _mesh_instance(mesh: Mesh, position_value: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position_value
	add_child(instance)
	return instance

func _box(size_value: Vector3, position_value: Vector3, material: StandardMaterial3D) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size_value
	_mesh_instance(mesh, position_value, material)

func _wheel(center: Vector3, side: int, tire: StandardMaterial3D, hub: StandardMaterial3D) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.34
	mesh.bottom_radius = 0.34
	mesh.height = 0.23
	mesh.radial_segments = 12
	mesh.rings = 0
	_mesh_instance(mesh, center, tire).rotation.z = PI / 2.0
	var cap: CylinderMesh = CylinderMesh.new()
	cap.top_radius = 0.18
	cap.bottom_radius = 0.18
	cap.height = 0.035
	cap.radial_segments = 8
	cap.rings = 0
	_mesh_instance(cap, center + Vector3(side * 0.125, 0, 0), hub).rotation.z = PI / 2.0

func _fruit_segment(from: Vector3, to: Vector3, material: StandardMaterial3D) -> void:
	var axis: Vector3 = to - from
	var fruit: CylinderMesh = CylinderMesh.new()
	fruit.top_radius = 0.065
	fruit.bottom_radius = 0.088
	fruit.height = axis.length()
	fruit.radial_segments = 6
	fruit.rings = 0
	var instance: MeshInstance3D = _mesh_instance(fruit, from + axis * 0.5, material)
	instance.quaternion = Quaternion(Vector3.UP, axis.normalized())

func _bunch(center: Vector3, material: StandardMaterial3D, stem: StandardMaterial3D, offset: float) -> void:
	_box(Vector3(0.09, 0.34, 0.09), center + Vector3(0, 0.27, 0), stem)
	for index: int in range(7):
		var angle: float = float(index) * TAU / 7.0 + offset
		var radial: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var from: Vector3 = center + radial * 0.06 + Vector3(0, 0.25, 0)
		var middle: Vector3 = center + radial * 0.20 + Vector3(0, 0.12, 0)
		var to: Vector3 = center + radial * 0.34 + Vector3(0, 0.24, 0)
		_fruit_segment(from, middle, material)
		_fruit_segment(middle, to, material)
