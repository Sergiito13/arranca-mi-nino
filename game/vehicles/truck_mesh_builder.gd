extends RefCounted
## Compact vertex-coloured geometry builder for the original vehicle model.
## All faces use Godot's clockwise winding and explicit outward normals.
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()

func tri(a: Vector3,b: Vector3,c: Vector3,color: Color,outward: Vector3) -> void:
	var n: Vector3=(c-a).cross(b-a)
	if n.length_squared()<0.00000001:return
	if n.dot(outward)<0:
		var temporary: Vector3=b
		b=c;c=temporary;n=-n
	n=n.normalized()
	_vertices.append_array([a,b,c])
	_normals.append_array([n,n,n])
	_colors.append_array([color,color,color])

func face(points: PackedVector3Array,color: Color,outward: Vector3) -> void:
	for i: int in range(1,points.size()-1):
		tri(points[0],points[i],points[i+1],color,outward)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color,outward: Vector3) -> void:
	tri(a,b,c,color,outward);tri(a,c,d,color,outward)

# Rounded normals for curved produce while preserving the low-poly outline.
# Other vehicle geometry keeps the existing flat faces.
func curved_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, color: Color) -> void:
	_curved_triangle(a, b, c, na, nb, nc, color)
	_curved_triangle(a, c, d, na, nc, nd, color)

func _curved_triangle(a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, color: Color) -> void:
	var face_normal := (c - a).cross(b - a)
	if face_normal.length_squared() < 0.00000001:
		return
	if face_normal.dot(na + nb + nc) < 0.0:
		var temporary := b
		b = c
		c = temporary
		var temporary_normal := nb
		nb = nc
		nc = temporary_normal
		face_normal = -face_normal
	face_normal = face_normal.normalized()
	_vertices.append_array([a, b, c])
	_normals.append_array([
		face_normal.lerp(na.normalized(), 0.68).normalized(),
		face_normal.lerp(nb.normalized(), 0.68).normalized(),
		face_normal.lerp(nc.normalized(), 0.68).normalized()])
	_colors.append_array([color, color, color])


func box(center: Vector3,size: Vector3,color: Color) -> void:
	var h: Vector3=size/2.0
	var a: Vector3=center+Vector3(-h.x,-h.y,-h.z)
	var b: Vector3=center+Vector3(h.x,-h.y,-h.z)
	var c: Vector3=center+Vector3(h.x,-h.y,h.z)
	var d: Vector3=center+Vector3(-h.x,-h.y,h.z)
	var up: Vector3=Vector3.UP*size.y
	quad(a,b,b+up,a+up,color,Vector3.FORWARD)
	quad(b,c,c+up,b+up,color.darkened(0.04),Vector3.RIGHT)
	quad(c,d,d+up,c+up,color,Vector3.BACK)
	quad(d,a,a+up,d+up,color.darkened(0.04),Vector3.LEFT)
	quad(a+up,b+up,c+up,d+up,color.lightened(0.035),Vector3.UP)
	quad(a,d,c,b,color.darkened(0.11),Vector3.DOWN)

func tube(points: PackedVector3Array,radii: PackedFloat32Array,color: Color,segments: int=8, cap_ends: bool=true) -> void:
	if points.size()<2 or radii.size()!=points.size():return
	var rings: Array[PackedVector3Array]=[]
	var tangent := Vector3.ZERO
	for i: int in range(points.size()):
		var axis: Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var reference: Vector3=Vector3.UP if absf(axis.dot(Vector3.UP))<0.92 else Vector3.RIGHT
		# Transport the existing cross-section through bends, especially when
		# a lashing changes from almost vertical to horizontal over the fruit.
		var u := tangent.slide(axis)
		if u.length_squared() < 0.0001:
			u = axis.cross(reference)
		u = u.normalized()
		tangent = u
		var v: Vector3=axis.cross(u).normalized()
		var ring := PackedVector3Array()
		for j: int in range(segments):
			var angle: float=TAU*float(j)/float(segments)
			ring.append(points[i]+(u*cos(angle)+v*sin(angle))*radii[i])
		rings.append(ring)
	for i: int in range(points.size()-1):
		for j: int in range(segments):
			var k: int=(j+1)%segments
			var a: Vector3=rings[i][j];var b: Vector3=rings[i][k]
			var c: Vector3=rings[i+1][k];var d: Vector3=rings[i+1][j]
			quad(a,b,c,d,color.lightened(float(j%3)*0.024),(a+b)*0.5-points[i])
	if not cap_ends: return
	for j: int in range(segments):
		var k: int=(j+1)%segments
		tri(rings[0][j],rings[0][k],points[0],color,points[0]-points[1])
		tri(rings[-1][j],rings[-1][k],points[-1],color,points[-1]-points[-2])

func rod(a: Vector3,b: Vector3,r: float,color: Color,segments: int=6) -> void:
	tube(PackedVector3Array([a,b]),PackedFloat32Array([r,r]),color,segments)

# Bake the silhouette into vertices (and transform normals correctly). No
# scaled physics nodes or inherited non-uniform transforms at runtime.
func reshape(axes: Vector3, offset: Vector3 = Vector3.ZERO, rear_axes: Vector3 = Vector3.ZERO, rear_offset: Vector3 = Vector3.ZERO) -> void:
	if rear_axes == Vector3.ZERO:
		rear_axes = axes
		rear_offset = offset
	for i: int in range(_vertices.size()):
		var stretch := axes if _vertices[i].z < 0.2 else rear_axes
		_vertices[i] = _vertices[i] * stretch + (offset if _vertices[i].z < 0.2 else rear_offset)
		_normals[i] = (_normals[i] / stretch).normalized()

# Keep the portions of the fruit below the bed lip inside the wooden box.
# Fruit above the lip may naturally project over the sideboards.
func contain_cargo(base: Vector3, lip_y: float) -> void:
	for i: int in range(_vertices.size()):
		var p := _vertices[i] + base
		var inside := 1.0 - smoothstep(lip_y, lip_y + 0.13, p.y)
		p.x = lerpf(p.x, clampf(p.x, -0.78, 0.78), inside)
		p.z = lerpf(p.z, clampf(p.z, 0.32, 1.46), inside)
		_vertices[i] = p - base
func mesh() -> ArrayMesh:
	var result := ArrayMesh.new()
	if _vertices.is_empty():return result
	var data: Array=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=_vertices;data[Mesh.ARRAY_NORMAL]=_normals;data[Mesh.ARRAY_COLOR]=_colors
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return result

# Flat bevels preserve a crisp low-poly highlight without adding extra draw calls.
func bevel_box(center: Vector3, size: Vector3, cut: float, color: Color) -> void:
	var half := size * 0.5
	var radius := minf(cut, minf(half.x, minf(half.y, half.z)) * 0.96)
	var inner := half - Vector3.ONE * radius
	for axis: int in range(3):
		var n := Vector3.ZERO
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		n[axis] = 1.0
		u[(axis + 1) % 3] = 1.0
		v[(axis + 2) % 3] = 1.0
		for s: float in [-1.0, 1.0]:
			var p := center + s * n * half
			var a := u * inner
			var b := v * inner
			quad(p-a-b, p+a-b, p+a+b, p-a+b, color, s*n)
			for t: float in [-1.0, 1.0]:
				var edge := (s*n + t*u) * inner + center
				var left := edge + s*n*radius
				var right := edge + t*u*radius
				quad(left-b, right-b, right+b, left+b, color, s*n + t*u)
				if axis == 0:
					for k: float in [-1.0, 1.0]:
						var corner := edge + k*b
						tri(corner+s*n*radius, corner+t*u*radius, corner+k*v*radius,
							color, s*n + t*u + k*v)

func polygon(points: PackedVector3Array, normal: Vector3, color: Color) -> void:
	var flat := PackedVector2Array()
	for point: Vector3 in points:
		flat.append(Vector2(point.z if absf(normal.x) > 0.5 else point.x, point.y))
	var ids := Geometry2D.triangulate_polygon(flat)
	for i: int in range(0, ids.size(), 3):
		tri(points[ids[i]], points[ids[i+1]], points[ids[i+2]], color, normal)

func strip(a: PackedVector3Array, b: PackedVector3Array, normal: Vector3, color: Color, closed: bool = true) -> void:
	assert(a.size() == b.size())
	for i: int in range(a.size() if closed else a.size()-1):
		var j := (i+1) % a.size()
		quad(a[i], a[j], b[j], b[i], color, normal)
