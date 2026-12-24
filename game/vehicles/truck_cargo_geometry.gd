extends RefCounted
## Geometry only. The visual owns the six slots, suspension and falling fruit.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")
const WOOD_SHADER = preload("res://game/vehicles/truck_wood.gdshader")

const PLANKS := [Color("#8b5839"), Color("#96613c"), Color("#a56d43")]
const BATTEN := Color("#875536")
const IRON := Color("#43413c")
const STEEL := Color("#706e66")
const BOLT := Color("#928b7a")
const HEMP := Color("#776445")
const CUT := Color("#a18b50")
const PEEL := Color("#5b8523")
const RIPE := Color("#d6b632")
const TIP := Color("#544422")

var _wood := Builder.new()
var _steel: Builder
var _rng := RandomNumberGenerator.new()


func build(truck) -> void:
	_rng.seed = 10008
	_steel = truck._metal
	_bed()
	var boards: MeshInstance3D = truck._emit(_wood, "WoodBed", truck._sprung, 0.86)
	var timber := ShaderMaterial.new()
	timber.shader = WOOD_SHADER
	boards.material_override = timber
	_load_bunches(truck)
	_tie_down(truck)


# An octagonal cross section gives each long edge a small worn bevel.
func _timber(center: Vector3, size: Vector3, tint: Color, bevel: float = 0.008) -> void:
	var axis := size.max_axis_index()
	var along := Vector3.ZERO
	var across := Vector3.ZERO
	var up := Vector3.ZERO
	along[axis] = 1.0
	across[(axis + 1) % 3] = 1.0
	up[(axis + 2) % 3] = 1.0
	var a := size.dot(across) * 0.5
	var b := size.dot(up) * 0.5
	var half := size[axis] * 0.5 * along
	var section := PackedVector2Array([
		Vector2(-a + bevel, -b), Vector2(a - bevel, -b),
		Vector2(a, -b + bevel), Vector2(a, b - bevel),
		Vector2(a - bevel, b), Vector2(-a + bevel, b),
		Vector2(-a, b - bevel), Vector2(-a, -b + bevel),
	])
	var start := PackedVector3Array()
	var end := PackedVector3Array()
	for point: Vector2 in section:
		var v := center + across * point.x + up * point.y
		start.append(v - half)
		end.append(v + half)
	tint.a = axis * 0.5
	for i: int in range(section.size()):
		var j := (i + 1) % section.size()
		var outward := (start[i] + end[j]) * 0.5 - center
		var shade := tint.lightened(0.06) if i % 2 else tint
		_wood.quad(start[i], start[j], end[j], end[i], shade, outward)
	_wood.face(start, tint.darkened(0.1), -along)
	_wood.face(end, tint.darkened(0.1), along)


func _bed() -> void:
	_steel.box(Vector3(0, 1.15, 0.89), Vector3(1.86, 0.10, 1.38), IRON)
	for i: int in range(7):
		_timber(Vector3((i - 3) * 0.234, 1.23, 0.90), Vector3(0.232, 0.06, 1.20), PLANKS[i % 3].darkened(0.22))
	for side: int in [-1, 1]:
		_steel.box(Vector3(side * 0.814, 1.55, 0.90), Vector3(0.018, 0.68, 1.34), Color("#38281d"))
		_steel.box(Vector3(0, 1.55, 0.90 + side * 0.556), Vector3(1.63, 0.68, 0.018), Color("#38281d"))
		for i: int in range(3):
			var y := 1.315 + 0.235 * i
			_timber(Vector3(side * 0.861, y, 0.90), Vector3(0.074, 0.218, 1.40), PLANKS[i])
			_timber(Vector3(0, y, 0.90 + side * 0.606), Vector3(1.648, 0.218, 0.076), PLANKS[i])
		for z: float in [0.304, 1.496]:
			_timber(Vector3(side * 0.923, 1.55, z), Vector3(0.054, 0.70, 0.094), BATTEN)
			_steel.box(Vector3(side * 0.915, 1.206, z), Vector3(0.034, 0.054, 0.19), IRON)
			_steel.box(Vector3(side * 0.911, 1.79, z), Vector3(0.026, 0.050, 0.19), IRON)
			for y: float in [1.223, 1.79]:
				_bolt(Vector3(side * 0.932, y, z + 0.071 * signf(0.90 - z)), Vector3.RIGHT * side)
			_bolt(Vector3(side * 0.924, 1.79, z - 0.071 * signf(0.90 - z)), Vector3.RIGHT * side)
		for z: float in [0.228, 1.572]:
			_timber(Vector3(side * 0.776, 1.55, z), Vector3(0.088, 0.70, 0.056), BATTEN)
		_tailgate_hardware(side)


func _bolt(base: Vector3, normal: Vector3) -> void:
	_steel.rod(base, base + normal * 0.006, 0.017, IRON, 8)
	_steel.rod(base + normal * 0.006, base + normal * 0.015, 0.012, BOLT, 6)


func _tailgate_hardware(side: int) -> void:
	# Two pivoting straps at the sill and a slide bolt at each upper corner.
	var x := side * 0.66
	_steel.box(Vector3(x, 1.223, 1.559), Vector3(0.052, 0.135, 0.038), STEEL)
	_steel.box(Vector3(x, 1.152, 1.588), Vector3(0.074, 0.050, 0.022), IRON)
	_steel.rod(Vector3(x - 0.049, 1.203, 1.580), Vector3(x + 0.049, 1.203, 1.580), 0.019, IRON, 8)
	_bolt(Vector3(x, 1.258, 1.579), Vector3.BACK)
	_steel.box(Vector3(side * 0.727, 1.79, 1.558), Vector3(0.254, 0.046, 0.026), IRON)
	_steel.box(Vector3(side * 0.825, 1.79, 1.585), Vector3(0.056, 0.091, 0.029), STEEL)
	_steel.rod(Vector3(side * 0.64, 1.79, 1.578), Vector3(side * 0.73, 1.79, 1.578), 0.011, STEEL)
	_bolt(Vector3(side * 0.626, 1.79, 1.571), Vector3.BACK)
	_bolt(Vector3(side * 0.706, 1.153, 1.580), Vector3.BACK)


func _load_bunches(truck) -> void:
	# Two columns of hands. The middle pair sits higher and points across
	# the bed. The ends lean in fore/aft so the load reads from both sides.
	for slot: int in range(CargoLoad.CAPACITY):
		var row := int(slot / 2.0)
		var side := -1 if slot % 2 == 0 else 1
		var forward := float(1 - row)
		var base := Vector3(0.415 * side, 1.53, 0.90 - forward * 0.405)
		var height: float = [2.31, 2.46, 2.33][row] + 0.035 * side
		var crown := Vector3(0.211 * side, height - base.y - 0.05, -forward * 0.052)
		var reach := Vector3(-0.50 * side, -0.40, forward * 0.19)
		if row == 1:
			crown.x = -side * 0.24
			reach = Vector3(0.39 * side, -0.29, 0.22 * side)
		var bunch := Builder.new()
		_hand(bunch, crown, reach, slot)
		var fruit: MeshInstance3D = truck._emit(bunch, "Bunch%d" % slot, truck._sprung, 0.71)
		fruit.position = base
		truck._bunches.append(fruit)


func _hand(bunch: Builder, crown: Vector3, reach: Vector3, slot: int) -> void:
	var axis := reach.normalized()
	var across := axis.cross(Vector3.UP).normalized()
	var around := across.cross(axis)
	var stump := crown - axis * 0.067
	bunch.rod(crown + axis * 0.053, stump, 0.055, Color("#6a7726"), 7)
	bunch.rod(stump, stump - axis * 0.012, 0.058, CUT, 7)
	# A full hand has a curved outer layer and a smaller nested layer.
	# Vary the stem orientation between slots rather than mirroring a flower.
	for i: int in range(12):
		var inner := i >= 8
		var theta := TAU * float(i - 8 if inner else i) / (4.0 if inner else 8.0) + slot * 0.71
		var radial := across * cos(theta) + around * sin(theta)
		var bend := _rng.randf_range(0.205, 0.25) if not inner else 0.103
		var length := _rng.randf_range(0.85, 1.07) if not inner else 0.79
		var gold := slot == 5 and i == 4
		var peel := RIPE if gold else PEEL.lerp(Color("#9db83c"), _rng.randf_range(0.10, 0.85))
		_finger(bunch, crown, reach * length, radial, bend, peel)

# Sweep a six-sided section around a bowed spine. Keeping the same binormal
# from cut to tip avoids twisting the coloured ridges at the steepest turn.
func _finger(bunch: Builder, crown: Vector3, reach: Vector3, radial: Vector3, bend: float, peel: Color) -> void:
	const DISTANCE := [0.0, 0.14, 0.35, 0.60, 0.85, 0.97, 1.0]
	const CURVE := [0.18, 0.40, 0.81, 1.0, 0.93, 0.74, 0.67]
	const WIDTH := [0.025, 0.046, 0.072, 0.085, 0.073, 0.040, 0.014]
	var spine := PackedVector3Array()
	for i: int in range(DISTANCE.size()):
		spine.append(crown + reach * DISTANCE[i] + radial * bend * CURVE[i])
	var lateral := reach.cross(radial).normalized()
	var previous := PackedVector3Array()
	var thickness := _rng.randf_range(0.95, 1.05) if bend > 0.1 else 0.82
	for i: int in range(spine.size()):
		var low := maxi(0, i - 1)
		var high := mini(spine.size() - 1, i + 1)
		var tangent := (spine[high] - spine[low]).normalized()
		var outward := lateral.cross(tangent)
		var ring := PackedVector3Array()
		for j: int in range(6):
			var angle := TAU * (j - 0.5) / 6.0
			var normal := outward * cos(angle) + lateral * sin(angle)
			ring.append(spine[i] + normal * WIDTH[i] * thickness)
		if i > 0:
			for j: int in range(6):
				var k := (j + 1) % 6
				var shade := peel.darkened(0.19 if j in [2, 3, 4] else 0.04)
				if j == 0:
					shade = peel.lerp(Color("#d4de66"), 0.35)
				if i == 1 or i == 6:
					shade = shade.darkened(0.23)
				var outside := (ring[j] + ring[k]) * 0.5 - spine[i]
				bunch.quad(previous[j], previous[k], ring[k], ring[j], shade, outside)
		previous = ring
	bunch.face(previous, TIP, spine[-1] - spine[-2])


func _tie_down(truck) -> void:
	# Two transverse ropes straddle the raised row. The visual keeps this
	# order when it slackens the ropes of a row that has been emptied.
	for z: float in [0.681, 1.119]:
		for side: int in [-1, 1]:
			var anchor := Vector3(side * 0.925, 1.765, z)
			_steel.rod(anchor - Vector3.RIGHT * side * 0.032, anchor, 0.023, IRON)
			_steel.rod(anchor, anchor + Vector3.RIGHT * side * 0.016, 0.030, STEEL, 8)
		var path := PackedVector3Array([
			Vector3(-0.920, 1.757, z), Vector3(-0.920, 1.901, z),
			Vector3(-0.813, 2.163, z), Vector3(-0.623, 2.329, z),
			Vector3(-0.285, 2.298, z), Vector3(0, 2.225, z),
			Vector3(0.285, 2.298, z), Vector3(0.623, 2.329, z),
			Vector3(0.813, 2.163, z), Vector3(0.920, 1.901, z),
			Vector3(0.920, 1.757, z),
		])
		_rope(truck, "Strap%d" % truck._straps.size(), path)
	_rope(truck, "Lashing", PackedVector3Array([
		Vector3(0, 1.827, 0.240), Vector3(0, 1.910, 0.240),
		Vector3(0, 2.050, 0.451), Vector3(0, 2.236, 0.681),
		Vector3(0, 2.246, 0.90), Vector3(0, 2.236, 1.119),
		Vector3(0, 2.030, 1.330), Vector3(0, 1.910, 1.560),
		Vector3(0, 1.827, 1.560),
	]))
	_bolt(Vector3(0, 1.830, 1.544), Vector3.BACK)


func _rope(truck, label: String, path: PackedVector3Array) -> void:
	var rope := Builder.new()
	var radii := PackedFloat32Array()
	radii.resize(path.size())
	radii.fill(0.010)
	rope.tube(path, radii, HEMP, 7)
	truck._straps.append(truck._emit(rope, label, truck._sprung, 0.91))
