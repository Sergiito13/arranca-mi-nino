"""Phase 7. Single-sided sheet geometry with two-sided, alpha-blended glass."""
from geo import *

def tune(name,rgb,rough,metal=0,alpha=1,coat=0,glow=0):
    m = materials[name]
    bs = m.node_tree.nodes.get('Principled BSDF')
    hue = color(rgb)
    for k,v in [('Base Color',hue),('Roughness',rough),('Metallic',metal),
                ('Alpha',alpha),('Coat Weight',coat),('Coat Roughness',.23),
                ('Emission Color',hue),('Emission Strength',glow)]:
        bs.inputs[k].default_value = v
    m.diffuse_color = (*hue[:3],alpha)
    m.use_backface_culling = False
    if alpha<1:
        m.surface_render_method = 'BLENDED'
    return m

def build(root):
    tune('Porcelain','F7F2E9',.33,.047,coat=.18)
    tune('Skirt','B8B8AD',.43,.2,coat=.1)
    tune('Laurel','00852B',.34,.04,coat=.26)
    tune('Chrome','E6E7E4',.184,.91)
    tune('Steel','717B85',.39,.68)
    tune('SatinAlloy','BEBEBC',.41,.63)
    tune('DarkTint','112635',.16,.19,.41,coat=.25)
    tune('Clear','8EC7D0',.126,0,.068,coat=.23)
    tune('Smoke','35505C',.19,.09,.26,coat=.16)
    tune('Lens','ACD2E0',.09,.04,.155,coat=.48)
    tune('Ink','0C151E',.47,.07)
    tune('Red','AF100D',.26,.14,coat=.44,glow=.06)
    tune('Amber','EC640C',.23,.17,coat=.54,glow=.09)
    tune('Upholstery','203964',.91)
    tune('Dash','39424F',.64)
    tune('Grip','222631',.81)
    tune('WarmTube','FFEED9',.43,glow=4)
    mat('RouteInk','006226',.53)
    mat('GrabRail','21A944',.44,.05)
    mat('BrightReflector','7B8287',.18,.88)
    mat('Backlit','36AA6E',.4,0,1,.48)
    for o in root.children_recursive:
        if o.type not in ('MESH','FONT'):
            continue
        if o.name.startswith(('Label_Cabildo','Label_Transportes','Label_RearDestination','Crest','Seven')):
            o.data.materials[0] = materials['RouteInk']
        elif o.name.startswith(('LampCup','LampCore','LampRing')) and o.data.materials[0].name=='Steel':
            o.data.materials[0] = materials['BrightReflector']
        elif o.name.startswith('Almex') and o.data.materials[0].name=='Laurel':
            o.data.materials[0] = materials['Backlit']
        elif o.parent and o.parent.name in ('Rails','Cockpit','CentreSteps','FrontSteps') and o.data.materials[0].name=='Laurel':
            o.data.materials[0] = materials['GrabRail']
        if o.type=='MESH':
            for face in o.data.polygons:
                face.use_smooth = False

def studio(stage):
    # A lit passenger compartment for Cycles inspection. These studio lamps
    # are not exported. The vehicle has its own emissive strips for Godot.
    for index,y in enumerate([-1.9,.45,2.77,5.04,7.26,8.29]):
        lamp = bpy.data.lights.new('Cabin softbox','AREA')
        lamp.shape = 'RECTANGLE'
        lamp.size,lamp.size_y = 1.22,1.93 if index<5 else .43
        lamp.energy = 22 if index<5 else 7
        lamp.color = (1,.905,.815)
        obj('Softbox',lamp,stage,(0,y,2.695 if index<5 else 2.635))

    # Infinity cove visible in the studio cameras only, never on the map.
    points, faces = [],[]
    for i in range(49):
        a = tau*i/48
        for radius,z in ((22,-.003),(23,.07),(24,.32),(25,.88),(26,2),(26.3,4),(26.3,16)):
            points.append((cos(a)*radius,2.7+sin(a)*radius,z))
    for j in range(48):
        for k in range(6):
            i = j*7+k
            faces.append((i,i+7,i+8,i+1))
    cove = mesh(stage,'Cyclorama','Backdrop',points,faces,closed=False)
    cove.visible_shadow = False
    cove.visible_diffuse = False
    for face in cove.data.polygons:
        face.use_smooth = True
