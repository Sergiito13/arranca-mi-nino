extends RefCounted
## Geometry in hub coordinates. Both faces are finished, so either pivot can
## use the same mesh without reflection, negative scale or an extra rotation.
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const DARK := Color("#161517")
const RUBBER := Color("#2c2a2a")
const COUNT := 24
const STEP := TAU/COUNT
var _radius: float
var _width: float

func build(parent: Node3D, radius: float, half_width: float, style: String) -> void:
	_radius = radius
	_width = half_width
	var tyre := Builder.new()
	var rim := Builder.new()
	var street := style == "corsa"
	var bead := 0.716 if street else (0.547 if style == "bus" else 0.597)
	_band(tyre,Vector2(-0.74,0.951),Vector2(0.74,0.951),DARK,1.0)
	for s: float in [-1.0,1.0]:
		var shoulder := [Vector2(0.74,0.951),Vector2(0.926,0.89),Vector2(1.0,0.804),
			Vector2(1.0,bead+0.048),Vector2(0.96,bead),Vector2(0.68,bead-0.025)]
		for i: int in range(shoulder.size()-1):
			_band(tyre,shoulder[i],shoulder[i+1],DARK if i in [0,4] else RUBBER,s)
		for j: int in range(COUNT):
			_block(tyre,s,j,street)
		_hub(rim,s,bead,style)
	_surface(parent,tyre,"Tread",0.92,0.0)
	_surface(parent,rim,"Rim",0.36,0.31)

func _surface(parent: Node3D, builder: Builder, title: String, rough: float, metal: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = builder.mesh()
	node.name = title
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic = metal
	node.material_override = mat
	parent.add_child(node)

func _p(x: float, r: float, a: float) -> Vector3:
	return Vector3(x*_width,cos(a)*r*_radius,sin(a)*r*_radius)

func _band(mesh: Builder, a: Vector2, b: Vector2, tint: Color, s: float) -> void:
	for i: int in range(COUNT):
		var t := i*STEP
		var n := Vector3((a.y-b.y)*s,cos(t+STEP*0.5)*(b.x-a.x),sin(t+STEP*0.5)*(b.x-a.x))
		mesh.quad(_p(s*a.x,a.y,t),_p(s*a.x,a.y,t+STEP),_p(s*b.x,b.y,t+STEP),_p(s*b.x,b.y,t),tint,n)

func _block(mesh: Builder, s: float, i: int, street: bool) -> void:
	var t := STEP*(i+0.12*s)
	var skew := STEP*(0.43 if street else 0.29)
	var turn := Basis(Vector3.RIGHT,STEP*(0.88 if street else 0.78))
	var a := _p(s*0.025,1,t)
	var b := _p(s*0.676,1,t-skew)
	var c := _p(s*0.951,0.866,t-skew*1.25)
	var n := _p(0,1,t+0.22*STEP).normalized()
	var color := RUBBER.lightened(0.011*(i%3))
	mesh.quad(a,b,turn*b,turn*a,color,n)
	mesh.quad(b,c,turn*c,turn*b,color,n+Vector3.RIGHT*s)
	var outline := PackedVector3Array([a,b,c,turn*c,turn*b,turn*a])
	var midpoint := (a+turn*c)*0.5
	for j: int in range(6):
		var u := outline[j]
		var v := outline[(j+1)%6]
		var down := n*_radius*0.077
		mesh.quad(u,v,v-down,u-down,DARK,(u+v)*0.5-midpoint)

func _hub(mesh: Builder, s: float, bead: float, style: String) -> void:
	var bus := style == "bus"
	var rally := style == "lancia"
	var paint := Color("#da1822") if rally else (Color("#e2d4bd") if bus else Color("#cbd0d4"))
	var brake := paint.darkened(0.31) if bus else Color("#37373a")
	var profile := [Vector2(0.56,0),Vector2(0.56,bead-0.09),Vector2(0.81,bead-0.065),
		Vector2(0.94,bead-0.052),Vector2(0.98,bead-0.026),Vector2(0.968,bead+0.006)]
	for j: int in range(profile.size()-1):
		# Rim runs from the centre out, with the opposite winding to the casing.
		_band(mesh,profile[j+1],profile[j],[brake,paint.darkened(0.42),paint.darkened(0.15),paint,paint.lightened(0.09)][j],s)
	var axis := Vector3.RIGHT*s
	if bus:
		_band(mesh,Vector2(0.755,0.423),Vector2(0.851,0.301),paint,s)
		_band(mesh,Vector2(0.851,0.301),Vector2(0.851,0.10),paint,s)
		for i: int in range(8):
			var t := i*TAU/8
			mesh.rod(_p(0.75*s,0.403,t),_p(0.794*s,0.403,t),_radius*0.031,brake,7)
	else:
		var count := 8 if rally else 10
		for i: int in range(count):
			var t := i*TAU/count
			var spread := 0.112 if rally else 0.144
			var twist := 0.0 if rally else 0.086
			var a := _p(s*0.901,0.142,t-0.21)
			var b := _p(s*0.901,0.142,t+0.21)
			var c := _p(s*0.897,bead-0.047,t+spread+twist)
			var d := _p(s*0.897,bead-0.047,t-spread+twist)
			var ridge := _p(s*0.969,bead-0.064,t+twist)
			var back := axis*_width*0.205
			mesh.quad(a,b,ridge,d,paint,axis)
			mesh.tri(b,c,ridge,paint.darkened(0.16),axis)
			mesh.quad(b,c,c-back,b-back,paint.darkened(0.44),b-a)
			mesh.quad(d,a,a-back,d-back,paint.darkened(0.29),a-b)
	var hub_color := paint if rally or bus else DARK
	mesh.tube([axis*_width*0.54,axis*_width*0.89,axis*_width*0.959],
		[_radius*0.205,_radius*0.203,_radius*0.173],hub_color,16)
	for i: int in range(6 if bus else 4):
		var a := i*TAU/(6 if bus else 4)
		var pin := _p(s*0.94,0.136,a)
		mesh.rod(pin,pin+axis*_width*0.04,_radius*0.023,paint.darkened(0.43),6)
	mesh.rod(axis*_width*0.951,axis*_width*0.995,_radius*(0.108 if bus else 0.077),
		Color("#8a8078") if rally else paint,12)


# Common body construction tools kept here so all three body scripts can
# share the same arch returns, label sizing and material settings.
class Bodywork:
	const MeshBuilder = preload("res://game/vehicles/truck_mesh_builder.gd")
	const BLACK := Color("#17181b")
	var body := MeshBuilder.new()
	var trim := MeshBuilder.new()
	var glass := MeshBuilder.new()
	var metal := MeshBuilder.new()
	var lamps := MeshBuilder.new()
	var parent: Node3D

	func _init(target: Node3D) -> void:
		parent = target

	func finish() -> void:
		_emit(body,"Enamel",0.41,0.07)
		_emit(trim,"Mouldings",0.82,0.0)
		_emit(glass,"Glazing",0.18,0.19)
		_emit(metal,"Brightwork",0.29,0.52)
		_emit(lamps,"Optics",0.22,0.08)

	func _emit(source: MeshBuilder, title: String, roughness: float, metallic: float) -> void:
		var instance := MeshInstance3D.new()
		instance.name = title
		instance.mesh = source.mesh()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = roughness
		mat.metallic = metallic
		if source == lamps:
			mat.emission_enabled = true
			mat.emission = Color("#ffefce")
			mat.emission_energy_multiplier = 0.12
		instance.material_override = mat
		parent.add_child(instance)

	func label(words: String, pos: Vector3, n: Vector3, w: float, h: float, tint: Color) -> void:
		var signboard := Label3D.new()
		signboard.text = words
		signboard.font_size = 64
		signboard.outline_size = 2
		signboard.outline_modulate = tint
		signboard.modulate = tint
		signboard.pixel_size = h/48.0
		var font := ThemeDB.fallback_font
		signboard.font = font
		var length := font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,64).x
		var z := n.normalized()
		var x := Vector3.UP.cross(z).normalized()
		signboard.transform = Transform3D(Basis(x*(w/(length*signboard.pixel_size)),z.cross(x),z),pos)
		signboard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(signboard)

	# Side drawings use (z,y), end elevations use (x,y).
	func plane(n: Vector3, at: float, xy: Array, lean: float = 0.0, datum: float = 0.0) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i: int in range(0,xy.size(),2):
			var h: float = xy[i+1]
			var depth := at+lean*(h-datum)
			out.append(Vector3(depth,h,xy[i]) if absf(n.x)>0.5 else Vector3(xy[i],h,depth))
		return out

	func patch(mesh: MeshBuilder, n: Vector3, at: float, xy: Array, tint: Color, lean: float = 0.0, datum: float = 0.0) -> void:
		mesh.polygon(plane(n,at,xy,lean,datum),n,tint)

	func line(mesh: MeshBuilder, points: PackedVector3Array, radius: float, tint: Color) -> void:
		var widths := PackedFloat32Array()
		widths.resize(points.size())
		widths.fill(radius)
		mesh.tube(points,widths,tint,5)

	func hoop(mesh: MeshBuilder, p: Vector3, u: Vector3, v: Vector3, radius: float, tint: Color) -> void:
		var points := PackedVector3Array()
		for i: int in range(17):
			var a := TAU*i/16
			points.append(p+u*cos(a)+v*sin(a))
		line(mesh,points,radius,tint)

	func section(y: float, w: float, front: float, back: float, nose: float, tail: float, corner: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(-w+corner,y,front),Vector3(w-corner,y,front),
			Vector3(w-corner*0.32,y,lerpf(front,nose,0.31)),Vector3(w,y,nose),
			Vector3(w,y,tail),Vector3(w-corner*0.32,y,lerpf(back,tail,0.31)),
			Vector3(w-corner,y,back),Vector3(-w+corner,y,back),
			Vector3(-w+corner*0.32,y,lerpf(back,tail,0.31)),Vector3(-w,y,tail),
			Vector3(-w,y,nose),Vector3(-w+corner*0.32,y,lerpf(front,nose,0.31))])

	func join(a: PackedVector3Array, b: PackedVector3Array, tint: Color, skip_sides: bool = false) -> void:
		for i: int in range(a.size()):
			if skip_sides and i in [3,9]:
				continue
			var j := (i+1)%a.size()
			body.quad(a[i],a[j],b[j],b[i],tint,Vector3.UP.cross(a[j]-a[i]))

	# Concave lower skin with genuine cutouts and deep, dark wheel tubs.
	func arches(s: float, width: float, nose: float, tail: float, base: float, waist: float,
			axles: Array, radius: float, clearance: float, lip: float, depth: float, tint: Color, edge: Color) -> void:
		var n := Vector3.RIGHT*s
		var skin := PackedVector3Array([Vector3(s*width,base,nose)])
		for axle: float in axles:
			var center := Vector3(0,radius,axle)
			var rim := PackedVector3Array()
			var outer := PackedVector3Array()
			var lining := PackedVector3Array()
			for i: int in range(-1,14):
				var t := PI*clampi(i,0,12)/12.0
				var ray := Vector3(0,sin(t),-cos(t))
				var p := center+ray*(radius+clearance)
				var q := p+ray*lip
				if i in [-1,13]:
					p.y = base
					q.y = base
				rim.append(p+n*width)
				outer.append(q+n*width)
				lining.append(p+n*(width-depth))
			skin.append_array(outer)
			var ridge := PackedVector3Array()
			for i: int in range(rim.size()):
				ridge.append(rim[i].lerp(outer[i],0.42)+n*0.009)
			body.strip(outer,ridge,n,edge,false)
			body.strip(ridge,rim,n,tint,false)
			trim.polygon(lining,n,BLACK)
			for i: int in range(rim.size()-1):
				trim.quad(rim[i],rim[i+1],lining[i+1],lining[i],BLACK,center-rim[i])
		skin.append(Vector3(s*width,base,tail))
		skin.append(Vector3(s*width,waist,tail))
		skin.append(Vector3(s*width,waist,nose))
		body.polygon(skin,n,tint)
