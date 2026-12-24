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
	for i: int in range(points.size()):
		var axis: Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var reference: Vector3=Vector3.UP if absf(axis.dot(Vector3.UP))<0.92 else Vector3.RIGHT
		var u: Vector3=axis.cross(reference).normalized()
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

func mesh() -> ArrayMesh:
	var result := ArrayMesh.new()
	if _vertices.is_empty():return result
	var data: Array=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=_vertices;data[Mesh.ARRAY_NORMAL]=_normals;data[Mesh.ARRAY_COLOR]=_colors
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return result
