extends "res://tools/diorama_mesh_builder.gd"
## Reusable oriented primitives for the LP-1 bake. All lengths are metres.
func box(center: Vector3, x: Vector3, y: Vector3, z: Vector3, tint: Color) -> void:
	var a := center-x-y-z
	var b := center+x-y-z
	var c := center+x-y+z
	var d := center-x-y+z
	var up := y*2
	quad(a,b,b+up,a+up,tint,-z)
	quad(c,d,d+up,c+up,tint,z)
	quad(b,c,c+up,b+up,tint,x)
	quad(d,a,a+up,d+up,tint,-x)
	quad(a+up,b+up,c+up,d+up,tint,y)
	quad(a,b,c,d,tint.darkened(0.12),-y)

func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color) -> void:
	var x := (b-a)*0.5
	if x.length_squared() < 0.000001:
		return
	var z := x.cross(Vector3.UP).normalized()
	if z.is_zero_approx():
		z = Vector3.BACK
	box((a+b)*0.5, x, z.cross(x).normalized()*depth*0.5, z*width*0.5, tint)

func fence(a: Vector3, b: Vector3, height: float, tint: Color) -> void:
	var dy := Vector3.UP*height
	quad(a,b,b+dy,a+dy,tint,(b-a).cross(dy))

func cap(poly: PackedVector2Array, h: float, tint: Color) -> bool:
	var indices := Geometry2D.triangulate_polygon(poly)
	for j: int in range(0, indices.size(), 3):
		var a := poly[indices[j]]
		var b := poly[indices[j+1]]
		var c := poly[indices[j+2]]
		triangle(Vector3(a.x,h,a.y),Vector3(b.x,h,b.y),Vector3(c.x,h,c.y),tint,Vector3.UP)
	return not indices.is_empty()

static func polygon(rows: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for row: Array in rows:
		var q := Vector2(row[0], -float(row[1]))
		if poly.is_empty() or q.distance_squared_to(poly[-1]) > 0.0001:
			poly.append(q)
	if poly.size() > 1 and poly[-1].distance_squared_to(poly[0]) < 0.0001:
		poly.resize(poly.size()-1)
	return poly
