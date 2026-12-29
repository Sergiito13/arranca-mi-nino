"""TILP • metric Blender tools. X right, Y forward, Z up. Datum at rear axle."""
import bpy, bmesh, math
from math import sin, cos, pi, tau, radians
from mathutils import Vector as V, Matrix

materials = {}
def color(value):
    def linear(c):
        return c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4
    return tuple(linear(n/255) for n in bytes.fromhex(value)) + (1.,)

def mat(name, rgb, rough=.54, metal=0, alpha=1, glow=0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    rgba = color(rgb)
    p.inputs['Base Color'].default_value = rgba
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = rough
    p.inputs['Alpha'].default_value = alpha
    if glow:
        p.inputs['Emission Color'].default_value = rgba
        p.inputs['Emission Strength'].default_value = glow
    if alpha < 1:
        m.surface_render_method = 'BLENDED'
    m.diffuse_color = (*rgba[:3], alpha)
    materials[name] = m
    return m

def base_materials():
    mat('Porcelain','F4F1E9', .37)
    mat('Laurel','11963F', .38)
    mat('Ink','101920', .45)
    mat('Seal','20242A', .72)
    mat('Liner','D7D5CE')
    mat('Smoke','233849',.22,.07,.29)
    mat('Clear','A4D7DC',.17,0,.085)
    mat('Skirt','D4D3CD',.42)
    mat('Charcoal','404650',.68)

def obj(name, data, parent, pos=(0,0,0)):
    o = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.location = pos
    if data is None:
        o.empty_display_type = 'PLAIN_AXES'
        o.empty_display_size = .08
    return o

def group(name, parent=None, pos=(0,0,0)):
    return obj(name, None, parent, pos)

def mesh(g, name, material, points, faces, bevel=0, origin=None, closed=True):
    points = [V(p) for p in points]
    pivot = V(origin) if origin is not None else sum(points, V((0,0,0)))/len(points)
    data = bpy.data.meshes.new(name)
    data.from_pydata([v-pivot for v in points], [], faces)
    data.materials.append(materials[material])
    if closed or bevel:
        bm = bmesh.new()
        bm.from_mesh(data)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bevel:
            bm.normal_update()
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
        bm.to_mesh(data)
        bm.free()
    data.update()
    return obj(name, data, g, pivot)

def loft(g, n, m, rings, bevel=0, origin=None):
    k = len(rings[0])
    assert k >= 3 and all(len(r) == k for r in rings)
    end = k * (len(rings)-1)
    faces = [list(reversed(range(k))), list(range(end,end+k))]
    for j in range(0,end,k):
        for i in range(k):
            a,b = j+i,j+(i+1)%k
            faces.append((a,b,b+k,a+k))
    return mesh(g,n,m,[v for r in rings for v in r],faces,bevel,origin)

def rect(x,y,w,d,b=0):
    l,r,a,t = x-w/2,x+w/2,y-d/2,y+d/2
    if not b:
        return [(l,a),(r,a),(r,t),(l,t)]
    return [(l+b,a),(r-b,a),(r,a+b),(r,t-b),(r-b,t),(l+b,t),(l,t-b),(l,a+b)]

def box(g,n,m,c,size,b=0):
    x,y,z = c
    w,d,h = size
    return loft(g,n,m,[[(u,v,j) for u,v in rect(x,y,w,d)] for j in (z-h/2,z+h/2)],b,c)

def slab(g,n,m,poly,a,b,axis=0,bevel=0):
    def point(u,v,k):
        return ((k,u,v),(u,k,v),(u,v,k))[axis]
    return loft(g,n,m,[[point(u,v,k) for u,v in poly] for k in (a,b)],bevel)

def rod(g,n,m,a,b,r,k=8,r2=None):
    a,b = V(a),V(b)
    normal = (b-a).normalized()
    x = normal.orthogonal().normalized()
    y = normal.cross(x)
    ring = [x*cos(tau*i/k)+y*sin(tau*i/k) for i in range(k)]
    return loft(g,n,m,[[c+radius*v for v in ring] for c,radius in ((a,r),(b,r if r2 is None else r2))])

def bars(g,n,m,points,r,k=8):
    for i,(a,b) in enumerate(zip(points,points[1:])):
        rod(g,n+str(i),m,a,b,r,k)

def lathe(g,n,m,center,axis,profile,k=24):
    # Closed revolved section: no stacked coplanar caps.
    axis = V(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rings = [u*cos(tau*i/k)+v*sin(tau*i/k) for i in range(k)]
    pts = [V(center)+axis*t+r*a for t,r in profile for a in rings]
    faces = []
    for j in range(len(profile)):
        l,h = k*j,k*((j+1)%len(profile))
        for i in range(k):
            q = (i+1)%k
            faces.append((l+i,l+q,h+q,h+i))
    return mesh(g,n,m,pts,faces,origin=center)

def pane(g,n,m,verts):
    return mesh(g,'Glass_'+n,m,verts,[tuple(range(len(verts)))],closed=False)

def label(g,n,m,text,pos,width,height,normal,up=(0,0,1)):
    """Editable planar lettering. Bake the evaluated glyphs only at export."""
    font = bpy.data.curves.new(n,'FONT')
    font.body = text
    font.align_x = 'CENTER'
    font.align_y = 'CENTER'
    font.resolution_u = 3
    font.materials.append(materials[m])
    o = obj('Label_'+n,font,g,pos)
    x = V(up).cross(normal).normalized()
    z = V(normal).normalized()
    o.rotation_euler = Matrix([x,z.cross(x),z]).transposed().to_euler()
    bpy.context.view_layer.update()
    bound = [V(v) for v in o.bound_box]
    measures = [max(p[i] for p in bound) - min(p[i] for p in bound) for i in range(2)]
    o.scale = (width/max(.00001,measures[0]),height/max(.00001,measures[1]),1)
    return o

def badge(g,x,y,z,r):
    # Three swept spokes, no roundel. A separate raised foot bar.
    for i in range(3):
        a = i*tau/3
        poly = [(x+r*(u*cos(a)-v*sin(a)),z+r*(u*sin(a)+v*cos(a)))
                for u,v in [(-.126,.04),(0,1),(.126,.04),(0,-.045)]]
        slab(g,'StarSpoke','Chrome',poly,y,y+.009,1)
    box(g,'StarFoot','Chrome',(x,y+.004,z-.746*r),(1.54*r,.013,.124*r),.002)
