extends RefCounted
## Geometry only. The visual owns the six slots, suspension and falling fruit.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Dimensions = preload("res://game/vehicles/truck_dimensions.gd")
const CargoLoad = preload("res://game/vehicles/cargo_load.gd")
const WOOD_SHADER = preload("res://game/vehicles/truck_wood.gdshader")
# The reference has the bed sill just above the tyre, with shorter boards.
const BED_VERTICAL_SCALE := 0.86
const BED_OFFSET := -0.162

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
	_steel = Builder.new()
	_bed()
	_wood.reshape(Dimensions.BED_SCALE, Dimensions.BED_OFFSET, Dimensions.BED_SCALE, Dimensions.BED_OFFSET)
	var boards: MeshInstance3D = truck._emit(_wood, "WoodBed", truck._sprung, 0.86)
	var timber := ShaderMaterial.new()
	timber.shader = WOOD_SHADER
	boards.material_override = timber
	boards.scale.y = BED_VERTICAL_SCALE
	boards.position.y = BED_OFFSET
	_load_bunches(truck)
	_tie_down(truck)
	_steel.reshape(Dimensions.BED_SCALE, Dimensions.BED_OFFSET, Dimensions.BED_SCALE, Dimensions.BED_OFFSET)
	var hardware: MeshInstance3D = truck._emit(_steel, "BedHardware", truck._sprung, 0.57, 0.16)
	hardware.scale.y = BED_VERTICAL_SCALE
	hardware.position.y = BED_OFFSET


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
			# Individual small recessed nail heads hold each board on the posts.
			for z: float in [0.352, 1.448]:
				_nail(Vector3(side * 0.899, y - 0.055, z), Vector3.RIGHT * side)
				_nail(Vector3(side * 0.899, y + 0.055, z), Vector3.RIGHT * side)
			for x: float in [-0.70, 0.70]:
				_nail(Vector3(x, y, 0.90 + side * 0.645), Vector3.BACK * side)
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
		_steel.bevel_box(Vector3(side * 0.908, 1.244, 1.375), Vector3(0.018, 0.068, 0.104), 0.006, IRON)
		_steel.bevel_box(Vector3(side * 0.923, 1.244, 1.375), Vector3(0.012, 0.044, 0.083), 0.006, Color("#dca13d"))
		_steel.bevel_box(Vector3(side * 0.51, 1.244, 1.560), Vector3(0.095, 0.065, 0.018), 0.006, IRON)
		_steel.bevel_box(Vector3(side * 0.51, 1.244, 1.574), Vector3(0.073, 0.044, 0.012), 0.006, Color("#b83d27"))


func _nail(base: Vector3, normal: Vector3) -> void:
	_steel.rod(base, base + normal * 0.002, 0.008, Color("#433e37"), 6)
	_steel.rod(base + normal * 0.002, base + normal * 0.004, 0.005, Color("#a49b88"), 6)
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
	# Six detachable clusters, irregularly staggered like the model sheet.
	for slot: int in range(CargoLoad.CAPACITY):
		var row := int(slot / 2.0)
		var side := -1.0 if slot % 2 == 0 else 1.0
		var half_pair: float = [0.53, 0.31, 0.691][row]
		var base: Vector3 = Vector3(side * half_pair, 1.18, [0.493, 0.989, 1.343][row])
		# Tilt the bunches into one another, with layered hands filling the box.
		var crown := Vector3(side * [0.10, 0.04, 0.13][row], [1.12, 1.077, 0.823][row] + 0.018 * side, 0.02 * side)
		var hand_axis := Vector3(-side * 0.62, 0, 0.78).normalized() if row == 0 else Vector3(-side, 0, -0.08).normalized()
		if row == 1:
			hand_axis = Vector3(-side * 0.98, 0, -0.07).normalized()
		var bunch := Builder.new()
		_hand(bunch, base, crown, hand_axis, slot)
		bunch.contain_cargo(base, 1.48)
		bunch.reshape(Dimensions.BED_SCALE, Vector3.ZERO, Dimensions.BED_SCALE, Vector3.ZERO)
		var fruit: MeshInstance3D = truck._emit(bunch, "Bunch%d" % slot, truck._sprung, 0.77)
		fruit.position = base * Dimensions.BED_SCALE + Dimensions.BED_OFFSET
		truck._bunches.append(fruit)


func _hand(bunch: Builder, base: Vector3, crown: Vector3, axis: Vector3, slot: int) -> void:
	# A cut stalk with two hands of separate bowed fruit. Each banana hangs
	# from the top, curves downward and turns up at its narrow end.
	var stalk_tip := crown - axis * 0.023 + Vector3.UP * 0.008
	bunch.rod(crown + Vector3.DOWN * 0.042, stalk_tip, 0.057, Color("#65752d"), 8)
	bunch.rod(stalk_tip, stalk_tip + (stalk_tip - crown).normalized() * 0.009, 0.052, CUT, 8)
	for tier: int in range(3):
		var count := 8 if tier == 0 else 6
		var stem: Vector3 = crown - Vector3.UP * [0.0, 0.215, 0.408][tier] + axis * [0.0, -0.04, 0.0][tier]
		var hand_turn: float = [-0.08, 0.12, -0.25][tier] if slot >= 4 else [-0.08, 0.38, -0.52][tier]
		for i: int in range(count):
			var fan := lerpf(-1.0, 1.0, float(i) / float(count - 1))
			var hand := axis.rotated(Vector3.UP, hand_turn)
			if tier == 1 and slot < 2:
				hand = Vector3(-signf(base.x)*0.07, 0, 1.0).normalized()
			if tier == 1 and slot in [2,3]:
				hand = Vector3(-signf(base.x)*0.43, 0, 0.90).normalized()
			if tier == 2 and slot < 2:
				hand = Vector3(-signf(base.x)*0.20, 0, 0.98).normalized()
			var origin := stem + hand.cross(Vector3.UP) * fan * 0.042 + Vector3.UP * fan * 0.012
			var spread := 0.68 if slot >= 4 else 1.0
			var direction := hand.rotated(Vector3.UP, fan * spread)
			var reach := lerpf(0.59, 0.89, 1.0 - absf(fan)) * _rng.randf_range(0.94, 1.04)
			if tier > 0:
				reach *= 0.91
			if tier == 2 and slot >= 4:
				direction = Vector3(-signf(base.x)*0.54, 0, -0.84).rotated(Vector3.UP, fan * 0.8)
			# Keep the fruit above and within the boards even in the outer slots.
			var world_origin := base + origin
			var centre_direction := Vector3(-world_origin.x, 0.0, 0.9 - world_origin.z).normalized()
			var trial := world_origin + direction * reach
			if absf(trial.x) > 1.00 or trial.z < 0.12 or trial.z > 1.68:
				direction = direction.lerp(centre_direction, 0.45).normalized()
			var edge := world_origin + direction * reach
			var max_x := 0.79 if world_origin.y < 1.53 else 0.94
			var min_z := 0.26 if world_origin.y < 1.53 else 0.286
			var max_z := 1.49 if world_origin.y < 1.53 else 1.555
			if absf(edge.x) > max_x:
				reach *= maxf(0.38, (max_x - absf(world_origin.x)) / maxf(0.01, absf(edge.x - world_origin.x)))
			if edge.z < min_z or edge.z > max_z:
				var available := max_z - world_origin.z if direction.z > 0.0 else world_origin.z - min_z
				reach = minf(reach, maxf(0.18, available / maxf(0.01, absf(direction.z))))
			var peel := Color("#396b22").lerp(Color("#98b336"), _rng.randf_range(0.25, 0.85))
			if (slot == 4 and tier == 1 and i == 2) or (slot == 2 and tier == 1 and i == 1):
				peel = Color("#c2b641")
			_finger(bunch, origin, direction, reach, peel, tier, i, count, 1.08 if slot in [2,3] and tier == 0 else 1.0)


func _finger(bunch: Builder, origin: Vector3, direction: Vector3, reach: float, peel: Color, tier: int, index: int, count: int, arch_scale: float) -> void:
	const DISTANCE := [0.0, 0.07, 0.13, 0.23, 0.35, 0.49, 0.64, 0.77, 0.88, 0.96, 1.0]
	const DROP := [0.0, 0.085, 0.20, 0.38, 0.60, 0.79, 0.93, 0.992, 1.0, 0.97, 0.925]
	const WIDTH := [0.023, 0.039, 0.056, 0.073, 0.079, 0.084, 0.083, 0.076, 0.054, 0.026, 0.012]
	const SIDES := 9
	var spine := PackedVector3Array()
	var sag := lerpf(0.235, 0.61, float(index) / float(count-1)) if tier == 0 else lerpf(0.40, 0.53, float(index) / float(count-1))
	if tier == 2:
		sag = lerpf(0.48, 0.64, float(index) / float(count-1))
	# A fruit shortened by the bed limits must retain its curved aspect ratio.
	sag *= clampf(reach / 0.70, 0.82, 1.05) * arch_scale

	for i: int in range(DISTANCE.size()):
		spine.append(origin + direction * reach * DISTANCE[i] - Vector3.UP * sag * DROP[i])
	var lateral := Vector3.UP.cross(direction).normalized()
	var previous := PackedVector3Array()
	var thickness := _rng.randf_range(1.19, 1.31) * (0.93 if tier >= 2 else 1.0)
	for i: int in range(spine.size()):
		var low := maxi(0, i - 1)
		var high := mini(spine.size() - 1, i + 1)
		var tangent := (spine[high] - spine[low]).normalized()
		var outward := lateral.cross(tangent).normalized()
		var ring := PackedVector3Array()
		var normals := PackedVector3Array()
		for j: int in range(SIDES):
			var angle := TAU * (j - 0.5) / SIDES
			var normal := outward * cos(angle) + lateral * sin(angle)
			ring.append(spine[i] + normal * WIDTH[i] * thickness)
			normals.append(normal)
		if i > 0:
			for j: int in range(SIDES):
				var k := (j + 1) % SIDES
				var shade := peel.darkened(0.39 * (1.0 - cos(TAU * float(j)/SIDES)) * 0.5)
				if j in [0, SIDES-1]:
					shade = peel.lerp(Color("#c5d66f"), 0.55)
				if i == 1:
					shade = shade.darkened(0.18)
				if i == 10:
					shade = peel.lerp(TIP, 0.78)
				bunch.quad(previous[j], previous[k], ring[k], ring[j], shade, normals[j] + normals[k])
		previous = ring
	bunch.face(previous, TIP, spine[-1] - spine[-2])



func _tie_down(truck) -> void:
	# Two transverse ropes straddle the raised row. The visual keeps this
	# order when it slackens the ropes of a row that has been emptied.
	for z: float in [0.584, 1.075]:
		for side: int in [-1, 1]:
			var anchor := Vector3(side * 0.925, 1.765, z)
			_steel.rod(anchor - Vector3.RIGHT * side * 0.032, anchor, 0.023, IRON)
			_steel.rod(anchor, anchor + Vector3.RIGHT * side * 0.016, 0.030, STEEL, 8)
		var path := PackedVector3Array([
			Vector3(-0.920, 1.757, z), Vector3(-0.920, 1.901, z),
			Vector3(-0.797, 2.156, z), Vector3(-0.555, 2.318, z),
			Vector3(-0.285, 2.298, z), Vector3(0, 2.225, z),
			Vector3(0.285, 2.298, z), Vector3(0.555, 2.318, z),
			Vector3(0.797, 2.156, z), Vector3(0.920, 1.901, z),
			Vector3(0.920, 1.757, z),
		])
		_rope(truck, "Strap%d" % truck._straps.size(), path)
	_rope(truck, "Lashing", PackedVector3Array([
		Vector3(0, 1.789, 0.275), Vector3(0, 1.910, 0.275),
		Vector3(0, 1.95, 0.451), Vector3(0, 2.236, 0.681),
		Vector3(0, 2.246, 0.90), Vector3(0, 2.236, 1.119),
		Vector3(0, 2.030, 1.330), Vector3(0, 1.910, 1.560),
		Vector3(0, 1.827, 1.560),
	]))
	_bolt(Vector3(0, 1.830, 1.544), Vector3.BACK)


func _rope(truck, label: String, path: PackedVector3Array) -> void:
	var rope := Builder.new()
	# The tie hooks follow the lowered board. The crest follows the fruit.
	for i: int in range(path.size()):
		var p := path[i]
		p.y -= lerpf(0.40, 0.39, smoothstep(1.76, 2.33, p.y))
		path[i] = p * Dimensions.BED_SCALE + Dimensions.BED_OFFSET
	var radii := PackedFloat32Array()
	radii.resize(path.size())
	radii.fill(0.007)
	rope.tube(path, radii, HEMP, 7)
	truck._straps.append(truck._emit(rope, label, truck._sprung, 0.91))
