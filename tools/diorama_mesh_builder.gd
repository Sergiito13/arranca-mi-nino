extends RefCounted
## Low-poly mesh accumulator. Godot uses clockwise front faces.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()

func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	var normal: Vector3 = (c-a).cross(b-a)
	if normal.length_squared() < 0.0000001:
		return
	if normal.dot(outward) < 0.0:
		var temporary: Vector3 = b
		b = c
		c = temporary
		normal = -normal
	normal = normal.normalized()
	vertices.append_array([a,b,c])
	normals.append_array([normal,normal,normal])
	colors.append_array([color,color,color])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	triangle(a,b,c,color,outward)
	triangle(a,c,d,color,outward)

func ring(center: Vector3, radius: float, count: int, rotation: float = 0.0) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i: int in range(count):
		var angle: float = rotation + TAU * float(i) / float(count)
		result.append(center + Vector3(cos(angle)*radius,0,sin(angle)*radius))
	return result

func frustum(base: Vector3, bottom: float, top: float, height: float, count: int, color: Color, rotation: float = 0.0) -> void:
	var lower: PackedVector3Array = ring(base,bottom,count,rotation)
	var upper: PackedVector3Array = ring(base+Vector3.UP*height,top,count,rotation)
	for i: int in range(count):
		var k: int = (i+1)%count
		var outward: Vector3 = (lower[i]+lower[k])*0.5-base
		quad(lower[i],lower[k],upper[k],upper[i],color.lightened(float(i%3)*0.035),outward)
		triangle(upper[i],upper[k],base+Vector3.UP*height,color,Vector3.UP)

func mesh(uv_by_position: Dictionary[Vector3,Vector2] = {}) -> ArrayMesh:
	var result := ArrayMesh.new()
	if vertices.is_empty():
		return result
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if not uv_by_position.is_empty():
		var uv := PackedVector2Array()
		for position: Vector3 in vertices:
			uv.append(uv_by_position[position])
		arrays[Mesh.ARRAY_TEX_UV] = uv
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

func smooth_quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,na: Vector3,nb: Vector3,color: Color) -> void:
	# Strip endpoints share smoothly interpolated longitudinal normals.
	if (c-a).cross(b-a).dot(Vector3.UP)>0:
		vertices.append_array([a,b,c,a,c,d])
		normals.append_array([na,na,nb,na,nb,nb])
	else:
		vertices.append_array([a,c,b,a,d,c])
		normals.append_array([na,nb,na,na,nb,nb])
	colors.append_array([color,color,color,color,color,color])