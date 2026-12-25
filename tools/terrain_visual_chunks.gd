extends RefCounted
## Split only the large visual terrain tiles around Las Angustias into
## smaller frustum-cullable chunks. No vertex, normal, colour or collision
## face changes. Chunks conserve original triangles exactly.
const TARGETS:=["Dem_336_336","Dem_420_336","Dem_336_420","Dem_420_420"]
const CELL_M:=105.0

class Part:
	var positions:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var remap:={}
	func add(index:int,v:PackedVector3Array,n:PackedVector3Array,c:PackedColorArray)->void:
		if not remap.has(index):
			remap[index]=positions.size()
			positions.append(v[index]);normals.append(n[index]);colors.append(c[index])
		indices.append(remap[index])
	func mesh()->ArrayMesh:
		var a:=[];a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=positions;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_COLOR]=colors;a[Mesh.ARRAY_INDEX]=indices
		var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);return m

static func split(mesh:ArrayMesh)->Dictionary:
	assert(mesh.get_surface_count()==1)
	var arrays:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var c:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var parts:={}
	for i:int in range(0,ids.size(),3):
		var mid:=(v[ids[i]]+v[ids[i+1]]+v[ids[i+2]])/3.0
		var key:=Vector2i(floori(mid.x/CELL_M),floori(mid.z/CELL_M))
		if not parts.has(key):parts[key]=Part.new()
		var p:Part=parts[key]
		p.add(ids[i],v,n,c);p.add(ids[i+1],v,n,c);p.add(ids[i+2],v,n,c)
	var out:={}
	for key:Vector2i in parts:
		out["Visual_%d_%d" % [key.x+100,key.y+100]]=parts[key].mesh()
	return out
