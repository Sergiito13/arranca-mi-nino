"""Rebuild from source: blender -b -t 5 --factory-startup --python-exit-code 1 --python tools/tilp/build.py -- --out PATH --phase 2"""
import argparse, sys, json, importlib
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent))
sys.dont_write_bytecode = True
from geo import *
from audit import audit

args = argparse.ArgumentParser()
args.add_argument('--out',type=Path,required=True)
args.add_argument('--phase',type=int,default=2)
args.add_argument('--width',type=int,default=900)
args.add_argument('--views',default='hero,right')
args.add_argument('--samples',type=int,default=4)
args.add_argument('--export',type=Path)
opt = args.parse_args(sys.argv[sys.argv.index('--')+1:])
out = opt.out
for d in ['renders','art','checks']:
    (out/d).mkdir(parents=True,exist_ok=True)
tag = 'F'+str(opt.phase)
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.unit_settings.system = 'METRIC'
sc.unit_settings.scale_length = 1.0
bpy.context.preferences.filepaths.save_version = 0
base_materials()
root = group('TILP')
root['datum'] = 'Rear axle, ground. +Y forward, Z up. Metres.'
if opt.phase >= 3:
    import shell
    shell.FASCIA_SETBACK = .034
for i,stage in enumerate(['shell','exterior','running','cab','saloon','finish'],start=2):
    if i <= opt.phase:
        importlib.import_module(stage).build(root)
bpy.context.view_layer.update()
report = audit(root)
report['phase'] = opt.phase
def require_close(name,measured,expected,epsilon=.0001):
    if any(abs(a-b)>epsilon for a,b in zip(measured,expected)):
        report['ok'] = False
        report['details'][name] = {'observed':measured,'required':expected}
if opt.phase>=3:
    for name,y in [('Door_F',7.534),('Door_M1',1.435),('Door_M2',2.615)]:
        require_close(name,report['pivots'][name],(1.242,y,.304))
if opt.phase>=4:
    report['wheel_clearance'] = {}
    require_close('tyre_contact',report['bounds']['min'][2:],(0,))
    for side,s in [('L',-1),('R',1)]:
        for axle,x,y in [('F',1.04,6.08),('R',.93,0)]:
            name = 'Axle_'+axle+side
            require_close(name,report['pivots'][name],(s*x,y,.52175))
            tyres = [v for v in bpy.data.objects[name].children if v.name.startswith('Tyre')]
            assert len(tyres) == (1 if axle=='F' else 2)
            for tyre in tyres:
                require_close(tyre.name,list(tyre.dimensions),(.295,1.0435,1.0435))
            offsets = [round(s*v.location.x,5) for v in tyres]
            points = [v.co+part.location for part in tyres for v in part.data.vertices]
            span = max(v.x for v in points)-min(v.x for v in points)
            reach = max(math.hypot((Matrix.Rotation(radians(a),3,'Z') @ v).y,v.z)
                        for v in points for a in (range(44) if axle=='F' else [0]))
            report['wheel_clearance'][name] = dict(offsets=offsets, width=span,
                tyre_to_arch_m=.609-reach, outer_edge_m=x+max(offsets)+.1475)
            if reach>=.609:
                report['ok'] = False
if opt.phase>=6:
    seats = [v for v in root.children_recursive if v.name.startswith('Seat_')]
    assert len(seats)==51 and len({o.data.as_pointer() for o in seats})==1
    for seat in seats:
        # Keep the door stepwells clear of any seat and its handle.
        x,y,z = seat.location
        if x>0:
            assert not (1.38-.24 < y < 2.67+.31 or y>7.48-.24)
    gate = bpy.data.objects['Glass_CabGate']
    gate_x = max((gate.matrix_world @ v.co).x for v in gate.data.vertices)
    report['front_landing_m'] = .27 - gate_x
    assert report['front_landing_m'] > .52
    report['seating'] = dict(count=len(seats),unique_meshes=1,driver_separate=True,
        accessible_pair=[o.name for o in seats if o['tip_up_position']])
require_close('length_height',report['bounds']['max'][1:],(8.84,3.37))
require_close('tail',report['bounds']['min'][1:2],(-3.34,))
report['prior'] = f'F{opt.phase-1}' if opt.phase>2 else '9a7b48f'
report['shell'] = audit(bpy.data.objects['Structure'])['bounds']
report['views'] = opt.views.split(',')
report['blender'] = bpy.app.version_string
(out/'checks'/(tag+'.json')).write_text(json.dumps(report,indent=2),encoding='utf-8')
print('AUDIT',tag,report['mesh_objects'],report['triangles'],report['shell'],str(report['details'])[:480])
if opt.phase >= 7:
    assert all(materials[n].diffuse_color[3] < .5 for n in ('DarkTint','Smoke','Clear'))
    assert all(not f.use_smooth for o in root.children_recursive if o.type=='MESH' for f in o.data.polygons)
if opt.export:
    import package
    package.export(root,opt.export)
# Rendering aids are outside the vehicle, never part of the GLB.
stage = group('Studio')
mat('Backdrop','CCBDAE',.89)
box(stage,'Floor','Backdrop',(0,0,-.045),(490,490,.088))
world = bpy.data.worlds.new('Studio fill')
sc.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get('Background')
bg.inputs[0].default_value = (.77,.83,.94,1)
bg.inputs[1].default_value = .79

def light(n,pos,power,size,rgb):
    lamp = bpy.data.lights.new(n,'AREA')
    lamp.energy = power
    lamp.shape = 'DISK'
    lamp.size = size
    lamp.color = rgb
    o = obj(n,lamp,stage,pos)
    o.rotation_euler = (V((0,2.4,1.45))-o.location).to_track_quat('-Z','Y').to_euler()
light('Broad key',(4,8,10),1400,7,(1,.91,.77))
light('Rim',(-4,-2,7),1250,6,(1,.92,.80))
light('Nose',(1,12,4),380,5,(1,.98,.90))
light('Tail',(4,-4,4),410,5,(.95,.96,1))
if opt.phase>=7:
    import finish
    finish.studio(stage)
    bg.inputs[1].default_value = .51
    sc.cycles.use_adaptive_sampling = True
sc.render.engine = 'CYCLES'
sc.cycles.samples = opt.samples
sc.cycles.max_bounces = 5
sc.cycles.transparent_max_bounces = 12
sc.cycles.use_denoising = True
sc.render.resolution_percentage = 100
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGB'
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'AgX - Medium High Contrast'
if opt.phase>=7:
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.view_settings.exposure = -.28
sc.render.film_transparent = False
# Position, target, horizontal ortho span or negative lens, aspect.
views = {
    'hero':((11.48,15.05,2.04),(0,3.89,1.57),-46,1.82),
    'right':((18,2.75,1.69),(0,2.75,1.69),13.1,3.1),
    'left':((-18,2.75,1.69),(0,2.75,1.69),13.1,3.1),
    'top':((0,2.75,20),(0,2.75,0),13.1,3.1),
    'under':((0,2.75,-20),(0,2.75,0),13.1,3.1),
    'front':((0,19,1.69),(0,0,1.69),4.0,1),
    'rear':((0,-15,1.69),(0,0,1.69),4.0,1),
    'tail':((-10.5,-11.6,4.0),(0,1.8,1.60),-43,1.77),
    'driver':((-.68,7.84,2.5),(-.50,9.10,2.09),-15,1.5),
    'console':((.52,7.50,2.45),(-.48,8.36,1.97),-21,1.47),
    'landing':((.02,7.58,2.85),(.035,7.66,1.19),-15,1.54),
    'steps':((-.19,2.36,2.45),(.905,1.98,.96),-16,1.5),
    'aisle':((0,7.09,2.58),(0,1.2,2.04),-18,1.55),
    'saloon':((0,-2.58,2.66),(0,4.3,2.03),-18,1.55),
    'open':((7,11,5.25),(0,6,1.64),-38,1.6)}
for view in opt.views.split(','):
    if not view:
        continue
    loc,aim,lens,aspect = views[view]
    camera = bpy.data.cameras.new(view)
    cam = obj('View_'+view,camera,stage,loc)
    cam.rotation_euler = (V(aim)-V(loc)).to_track_quat('-Z','Y').to_euler()
    if view == 'top':
        cam.rotation_euler = (0,0,pi/2)
    if view == 'under':
        cam.rotation_euler = (pi,0,pi/2)
    if lens > 0:
        camera.type = 'ORTHO'
        camera.ortho_scale = lens
    else:
        camera.lens = -lens
    camera.clip_start = .016
    sc.camera = cam
    sc.render.resolution_x = opt.width
    sc.render.resolution_y = round(opt.width/aspect)
    bpy.data.objects['Floor'].hide_render = view == 'under'
    if opt.phase>=7:
        bpy.data.objects['Cyclorama'].hide_render = view in ('under','top')
    sc.render.filepath = str(out/'renders'/(tag+'_'+view+'.png'))
    bpy.ops.render.render(write_still=True)
bpy.data.objects['Floor'].hide_render = False
stage.hide_set(True)
for child in stage.children:
    child.hide_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'art'/('TILP_'+tag+'.blend')),compress=True)
if not report['ok']:
    raise RuntimeError('Topology or pivot inspection required')
