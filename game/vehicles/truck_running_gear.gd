extends RefCounted
## Unsprung wheels share geometry. The straight rails, guards and tank ride
## with the bed. The CharacterBody keeps its own support surface on grades.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const Dimensions = preload("res://game/vehicles/truck_dimensions.gd")
const RADIUS := Dimensions.TYRE_RADIUS
const HALF_WIDTH := Dimensions.TYRE_HALF_WIDTH
const TRACK_CENTER := Dimensions.TRACK_CENTER
const FRONT := Dimensions.FRONT_AXLE
const REAR := Dimensions.REAR_AXLE
# Original sectional drawing, enlarged in _point without scaling contact nodes.
const PROFILE_RADIUS := 0.425
const PROFILE_HALF_WIDTH := 0.225
const STEPS := 20
const STEP := TAU / STEPS
const RUBBER := Color("#37312e")
const GROOVE := Color("#201c1a")
const ENAMEL := Color("#dccab6")
const SHADOW := Color("#8d7b6f")
const FRAME := Color("#393531")
const STEEL := Color("#756e64")

# Share only steering. Body roll, pitch and cosmetic hub travel don't move
# the physical tyre shoulders or change the vehicle's support height.
var _steered: Array[Node3D] = []
var _angle: float = 0.0

func steer(input: float, delta: float, max_angle: float = 0.43) -> void:
	_set_angle(lerp_angle(_angle, -input * max_angle, 1.0 - exp(-12.0 * delta)))

func reset_steering() -> void:
	_set_angle(0.0)

func _set_angle(value: float) -> void:
	_angle = value
	for pivot: Node3D in _steered:
		pivot.rotation.y = value

func build(truck) -> void:
	_underframe(truck._trim, truck._metal)
	truck._trim.reshape(Dimensions.BODY_SCALE)
	truck._metal.reshape(Dimensions.BODY_SCALE)
	var plate := Label3D.new()
	plate.name = "RearRegistration"
	plate.text = "LP  001"
	plate.font_size = 24
	plate.pixel_size = 0.0031
	plate.outline_size = 0
	plate.modulate = Color("#2f3030")
	plate.position = Vector3(0,0.702,1.588) * Dimensions.BODY_SCALE
	truck._sprung.add_child(plate)
	var tyre := Builder.new()
	var rim := Builder.new()
	_casing(tyre)
	_rim(rim)
	var template: Node3D
	for axle: float in [FRONT, REAR]:
		for side: int in [-1, 1]:
			var hub := Node3D.new()
			hub.name = ("Front" if axle == FRONT else "Rear") + ("Left" if side < 0 else "Right")
			hub.position = Vector3(side * TRACK_CENTER, RADIUS, axle)
			truck.add_child(hub)
			truck._hubs.append(hub)
			if axle == FRONT:
				_steered.append(hub)
				_steered.append(truck._body.get_node("Tyre" + hub.name))
			var wheel := template.duplicate() as Node3D if template else Node3D.new()
			wheel.name = "Wheel"
			hub.add_child(wheel)
			truck._wheels.append(wheel)
			if not template:
				template = wheel
				truck._emit(tyre, "Tyre", wheel, 0.93)
				truck._emit(rim, "SteelRim", wheel, 0.52, 0.13)
			for part: Node3D in wheel.get_children():
				part.rotation.y = PI if side < 0 else 0.0

func _radial(angle: float) -> Vector3:
	return Vector3(0, cos(angle), sin(angle))

func _point(offset: float, radius: float, angle: float) -> Vector3:
	return Vector3.RIGHT * offset * (HALF_WIDTH / PROFILE_HALF_WIDTH) + _radial(angle) * radius * (RADIUS / PROFILE_RADIUS)

# Each section is (axial distance, radius). Sweep the entire profile so
# sidewalls, rolled bead, dished steel and raised centre meet edge to edge.
func _revolve(mesh: RefCounted, profile: Array[Vector2], colors: Array[Color]) -> void:
	for i: int in range(profile.size() - 1):
		var a := profile[i]
		var b := profile[i + 1]
		for segment: int in range(STEPS):
			var t := segment * STEP
			var normal := _radial(t + STEP * 0.5) * (b.x - a.x) + Vector3.RIGHT * (a.y - b.y)
			mesh.quad(_point(a.x, a.y, t), _point(a.x, a.y, t + STEP),
				_point(b.x, b.y, t + STEP), _point(b.x, b.y, t), colors[i], normal)

func _casing(tyre: RefCounted) -> void:
	_revolve(tyre, [
		Vector2(-0.19, 0.227), Vector2(-PROFILE_HALF_WIDTH, 0.278), Vector2(-PROFILE_HALF_WIDTH, 0.335),
		Vector2(-0.205, 0.37), Vector2(-0.16, 0.405), Vector2(0.16, 0.405),
		Vector2(0.205, 0.37), Vector2(PROFILE_HALF_WIDTH, 0.335), Vector2(PROFILE_HALF_WIDTH, 0.278),
		Vector2(0.22, 0.253), Vector2(0.21, 0.238), Vector2(0.198, 0.227)
	], [
		GROOVE, RUBBER, RUBBER, GROOVE, GROOVE, GROOVE, RUBBER, RUBBER,
		Color("#302f2e"), RUBBER, GROOVE
	])
	# Chevron lugs extend 20 mm above the carcass. Their faces wrap down
	# the shoulder, so the tread is also visible from the side of the truck.
	for i: int in range(STEPS):
		for side: int in [-1, 1]:
			var t := STEP * i
			var start := _point(side * 0.006, PROFILE_RADIUS, t)
			var corner := _point(side * 0.149, PROFILE_RADIUS, t - STEP * 0.32)
			var edge := _point(side * 0.218, 0.344, t - STEP * 0.29)
			var sweep := Basis(Vector3.RIGHT, STEP * 0.815)
			var color := RUBBER.lightened(0.012 * (i % 3))
			var normal := _radial(t + STEP * 0.27)
			tyre.quad(start, corner, sweep * corner, sweep * start, color, normal)
			tyre.quad(corner, edge, sweep * edge, sweep * corner, color, normal + Vector3.RIGHT * side)
			var ends: Array[Vector3] = [start, corner, edge, sweep * edge, sweep * corner, sweep * start]
			var center := (start + sweep * edge) * 0.5
			for j: int in range(ends.size()):
				var a := ends[j]
				var b := ends[(j + 1) % ends.size()]
				var down := normal * 0.038
				tyre.quad(a, b, b - down, a - down, GROOVE, (a + b) * 0.5 - center)

func _rim(rim: RefCounted) -> void:
	_revolve(rim, [
		Vector2(-0.19, 0), Vector2(-0.19, 0.227), Vector2(0.198, 0.227),
		Vector2(0.209, 0.229), Vector2(0.212, 0.219), Vector2(0.205, 0.212),
		Vector2(0.185, 0.208), Vector2(0.135, 0.183), Vector2(0.124, 0.163),
		Vector2(0.127, 0.151), Vector2(0.148, 0.13), Vector2(0.151, 0.081),
		Vector2(0.174, 0.069), Vector2(0.194, 0.069), Vector2(0.203, 0.057),
		Vector2(0.203, 0)
	], [
		FRAME, STEEL, SHADOW, ENAMEL, ENAMEL, SHADOW, Color("#c1b6a4"),
		SHADOW, STEEL, Color("#c2b9ab"), ENAMEL, SHADOW, Color("#baae99"), ENAMEL, ENAMEL
	])
	for i: int in range(6):
		var t := TAU * float(i) / 6.0
		var lug := _point(0.15, 0.108, t)
		rim.rod(lug, lug + Vector3.RIGHT * 0.005, 0.017, SHADOW, 8)
		rim.rod(lug, lug + Vector3.RIGHT * 0.016, 0.012, STEEL, 6)
		var vent := _point(0.117, 0.16, t + PI / 6)
		rim.rod(vent, vent + Vector3.RIGHT * 0.014, 0.012, FRAME, 8)

func _underframe(trim: RefCounted, metal: RefCounted) -> void:
	for axle: float in [FRONT / Dimensions.BODY_SCALE.z, REAR / Dimensions.BODY_SCALE.z]:
		trim.rod(Vector3(-0.72, RADIUS, axle), Vector3(0.72, RADIUS, axle), 0.075, GROOVE, 10)
		trim.box(Vector3(0, 0.46, axle), Vector3(0.37, 0.22, 0.24), FRAME)
	trim.rod(Vector3(0, 0.48, FRONT / Dimensions.BODY_SCALE.z), Vector3(0, 0.48, REAR / Dimensions.BODY_SCALE.z), 0.066, FRAME)
	for side: int in [-1, 1]:
		var x := side * 0.49
		trim.box(Vector3(x, 0.54, 0.04), Vector3(0.13, 0.16, 2.92), FRAME)
		trim.box(Vector3(x, 0.735, 0.85), Vector3(0.12, 0.32, 1.26), GROOVE)
		trim.box(Vector3(x, 0.84, 0.88), Vector3(0.17, 0.116, 1.35), FRAME)
		_guard(trim, metal, side, -1)
		_guard(trim, metal, side, 1)
		trim.box(Vector3(side * 0.782, 0.534, 1.407), Vector3(0.31, 0.336, 0.035), GROOVE)
		metal.box(Vector3(side * 0.782, 0.599, 1.436), Vector3(0.33, 0.038, 0.021), STEEL)
		_tank(trim, metal, side)
	# Rear crossmember, two bolted brackets and lower protective rail.
	trim.box(Vector3(0, 0.696, 1.343), Vector3(1.09, 0.439, 0.38), FRAME)
	metal.box(Vector3(0, 0.569, 1.561), Vector3(0.85, 0.105, 0.055), STEEL)
	for x: float in [-0.38, 0.38]:
		trim.box(Vector3(x, 0.698, 1.549), Vector3(0.062, 0.408, 0.026), GROOVE)
		metal.rod(Vector3(x, 0.57, 1.58), Vector3(x, 0.57, 1.596), 0.021, SHADOW)

	# Visible exhaust, silencer, strap and open rolled tail pipe beneath bed.
	metal.rod(Vector3(-0.43, 0.48, 0.10), Vector3(-0.43, 0.48, 0.65), 0.047, STEEL, 10)
	metal.tube(PackedVector3Array([Vector3(-0.43,0.48,0.64), Vector3(-0.43,0.48,0.70), Vector3(-0.43,0.48,1.05), Vector3(-0.43,0.48,1.12)]), PackedFloat32Array([0.048,0.091,0.091,0.048]), Color("#65615a"), 12)
	metal.tube(PackedVector3Array([Vector3(-0.43,0.48,1.11),Vector3(-0.43,0.43,1.43),Vector3(-0.43,0.402,1.585)]),PackedFloat32Array([0.045,0.043,0.053]),Color("#90887a"),12,false)
	trim.rod(Vector3(-0.43,0.402,1.58),Vector3(-0.43,0.402,1.586),0.041,GROOVE,12)
	# Fictional, unbranded registration plate and lamp across the tail frame.
	metal.bevel_box(Vector3(0,0.702,1.557),Vector3(0.38,0.132,0.041),0.009,Color("#262525"))
	metal.bevel_box(Vector3(0,0.702,1.582),Vector3(0.344,0.108,0.008),0.003,Color("#d9d4c6"))
	metal.box(Vector3(0,0.78,1.568),Vector3(0.14,0.035,0.022),Color("#393531"))
	metal.bevel_box(Vector3(0,0.777,1.582),Vector3(0.118,0.024,0.012),0.004,Color("#d6dac4"))
	for x: float in [-0.035, 0.035]:
		metal.box(Vector3(x,0.768,1.587),Vector3(0.035,0.008,0.004),Color("#f0e2b9"))

func _guard(trim: RefCounted, metal: RefCounted, side: int, end: int) -> void:
	# Folded diagonal splash guard, tucked under the bed at both ends.
	var a := Vector3(side * 0.94, 0.852, REAR / Dimensions.BODY_SCALE.z + end * 0.253)
	var b := Vector3(side * 0.94, 0.636, REAR / Dimensions.BODY_SCALE.z + end * 0.51)
	var inner := Vector3.LEFT * side * 0.33
	if end == 1:
		trim.box(Vector3(side*0.775,0.844,REAR),Vector3(0.33,0.041,0.544),FRAME)
	var lip := Vector3.BACK * end * 0.035
	trim.quad(a, b, b + inner, a + inner, FRAME, Vector3.DOWN)
	trim.quad(a + lip, b + lip, b + inner + lip, a + inner + lip, FRAME, Vector3.UP)
	metal.quad(a, b, b + lip, a + lip, STEEL, Vector3.RIGHT * side)
	metal.quad(b, b + inner, b + inner + lip, b + lip, STEEL, Vector3.DOWN)

func _tank(trim: RefCounted, metal: RefCounted, side: int) -> void:
	var center := Vector3(side * 0.728, 0.597, 0.155)
	var axis := Vector3.BACK
	metal.tube(PackedVector3Array([center - axis * 0.216, center - axis * 0.194,
		center + axis * 0.194, center + axis * 0.216]),
		PackedFloat32Array([0.119, 0.14, 0.14, 0.119]), Color("#484641"), 12)
	trim.box(center - Vector3.UP * 0.213, Vector3(0.297, 0.051, 0.331), FRAME)
	metal.rod(center + Vector3(side * 0.088, 0.095, -0.10), center + Vector3(side * 0.146, 0.125, -0.10), 0.039, STEEL, 10)
	trim.rod(center + Vector3(side * 0.145, 0.125, -0.10), center + Vector3(side * 0.158, 0.135, -0.10), 0.046, GROOVE, 10)
	for z: float in [-0.153, 0.153]:
		var p := center + axis * z
		metal.rod(p - axis * 0.015, p + axis * 0.015, 0.15, STEEL, 12)
		metal.box(p + Vector3(side * 0.122, -0.135, 0), Vector3(0.024, 0.201, 0.031), STEEL)
