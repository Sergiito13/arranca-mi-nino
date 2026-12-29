"""F8. Bake the evaluated coach into render batches while keeping its rig editable."""
from collections import defaultdict
from pathlib import Path
import argparse
import hashlib
import json
import struct
import sys
import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def inspect(path):
    data = path.read_bytes()
    assert data[:4] == b'glTF' and struct.unpack_from('<I',data,8)[0] == len(data)
    doc = json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
    meshes = doc['meshes']
    nodes = [n for n in doc['nodes'] if 'mesh' in n]
    seats = [n['mesh'] for n in nodes if n['name'].startswith('BusSeat_')]
    assert len(seats) == 51 and len(set(seats)) == 1
    counts = [sum(doc['accessors'][p['indices']]['count']//3 for p in m['primitives']) for m in meshes]
    return dict(bytes=len(data),sha256=digest(path),instances=len(nodes),meshes=len(meshes),
        unique_triangles=sum(counts),triangles=sum(counts[n['mesh']] for n in nodes),
        unique_surfaces=sum(len(m['primitives']) for m in meshes),
        alpha={m['name']:m['pbrMetallicRoughness']['baseColorFactor'][3]
               for m in doc['materials'] if m.get('alphaMode')=='BLEND'},
        groups={n['name']:dict(triangles=counts[n['mesh']],surfaces=len(meshes[n['mesh']]['primitives']),
                              pivot=n.get('translation',[0,0,0])) for n in nodes if not n['name'].startswith('BusSeat_')})

def batch(o):
    if o.name.startswith('Needle') and o.parent.name=='ClusterFaces':
        return 'RevCounter' if o.matrix_world.translation.x < -.68 else 'Speedometer'
    if o.name.startswith('Seat_') or o.name=='CameraFeed':
        return o.name
    p = o.parent
    ancestors = []
    while p:
        if p.name.startswith(('Door_', 'Axle_')) or p.name=='Steering':
            return p.name
        ancestors.append(p.name)
        p = p.parent
    if o.name.startswith('Glass_Side'):
        return 'GlassLeft' if o.matrix_world.translation.x<0 else 'GlassRight'
    if o.name.startswith('Glass_Windscreen'):
        return 'Windshield'
    if o.name.startswith('Glass_Rear'):
        return 'RearWindow'
    if o.name.startswith('Glass_'):
        return 'Partitions'
    for key in ('Cockpit','Chassis','SideMarkings','PassengerAccess','Saloon'):
        if key in ancestors:
            return key
    return 'Shell'

def export(root,path):
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    groups = defaultdict(list)
    for o in sorted(root.children_recursive,key=lambda o:o.name):
        if o.type in ('MESH','FONT'):
            groups[batch(o)].append(o)
    bpy.ops.object.select_all(action='DESELECT')
    seat = None
    for name,objects in sorted(groups.items()):
        moving = name.startswith(('Door_', 'Axle_', 'Seat_')) or name in ('CameraFeed','Steering')
        at = bpy.data.objects[name].matrix_world.copy() if moving else Matrix.Identity(4)
        if name in ('RevCounter','Speedometer'):
            # Both gauge rods are centred on their midpoints. Export about
            # their actual pins instead, retaining the approved mesh.
            pivot = objects[0].matrix_world.translation.copy()
            pivot.x += .024
            pivot.z += .0085
            at = Matrix.Translation(pivot)
        inv = at.inverted()
        if name.startswith('Seat_') and seat is not None:
            data = seat
        else:
            points,faces,mats,indices = [],[],[],[]
            for src in objects:
                o = src.evaluated_get(graph)
                mesh = o.to_mesh()
                transform = inv @ o.matrix_world
                assert transform.to_3x3().determinant() > 0, src.name
                offset = len(points)
                points.extend(transform @ v.co for v in mesh.vertices)
                mesh.calc_loop_triangles()
                slots = {}
                for i,mat in enumerate(mesh.materials):
                    if mat not in mats:
                        mats.append(mat)
                    slots[i] = mats.index(mat)
                for t in mesh.loop_triangles:
                    faces.append(tuple(offset+i for i in t.vertices))
                    indices.append(slots[t.material_index])
                o.to_mesh_clear()
            data = bpy.data.meshes.new('Batch'+name)
            data.from_pydata(points,[],faces)
            for m in mats:
                data.materials.append(m)
            data.polygons.foreach_set('material_index',indices)
            # Map the dashboard display in its own local frame.
            if name=='CameraFeed':
                uv = data.uv_layers.new()
                for loop in data.loops:
                    v = data.vertices[loop.vertex_index].co
                    uv.data[loop.index].uv = (.5+v.x/.208,.5+v.z/.117)
            data.update()
            if name.startswith('Seat_'):
                seat = data
        obj = bpy.data.objects.new('Bus'+name,data)
        bpy.context.scene.collection.objects.link(obj)
        obj.matrix_world = at
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,
        export_animations=False,export_cameras=False,export_lights=False,export_yup=True,
        export_texcoords=True,export_normals=True,export_tangents=False,export_materials='EXPORT')
    return inspect(path)

if __name__=='__main__':
    from audit import audit
    parser = argparse.ArgumentParser()
    parser.add_argument('--out',required=True,type=Path)
    parser.add_argument('--export',required=True,type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
    source = Path(bpy.data.filepath)
    assert source.name=='TILP_F7.blend'
    root = bpy.data.objects['TILP']
    report = dict(source_sha256=digest(source),editable=audit(root))
    assert report['editable']['ok']
    root['vehicle_scene'] = 'res://game/vehicles/bus_tilp_1a1.tscn'
    for key,degrees in [('Door_F',-86),('Door_M1',-86),('Door_M2',86)]:
        bpy.data.objects[key]['opening_degrees_z'] = degrees
    bpy.context.preferences.filepaths.save_version = 0
    out = args.out/'art'/'TILP_F8.blend'
    bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
    report['editable_sha256'] = digest(out)
    report['glb'] = packed = export(root,args.export)
    (args.out/'checks'/'F8.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    assert report['source_sha256']==digest(source)
    assert packed['triangles']==report['editable']['triangles']
    assert {'Clear','Smoke','DarkTint','Lens'} <= set(packed['alpha'])
    print('F8', {k:v for k,v in packed.items() if k!='groups'})
