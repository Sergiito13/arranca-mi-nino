"""Phase 6 • 51 linked seats plus driver. Right-hand stepwells remain open."""
from geo import *
import access

def prototype(root):
    # One editable cushion + back + frame mesh reused by all 51 positions.
    g = group('SeatParts',root)
    box(g,'Cushion','Upholstery',(0,.023,.404),(.403,.426,.104),.037)
    loft(g,'Back','Upholstery',[
        [(x,y,z) for x,y in rect(0,v,w,d,c)] for v,z,w,d,c in [
            (-.157,.405,.385,.098,.03),(-.191,.615,.399,.108,.038),
            (-.246,.953,.386,.119,.039),(-.259,1.016,.342,.102,.033),
            (-.263,1.047,.286,.088,.028)]])
    box(g,'BackPanel','BlueShell',(0,-.224,.697),(.365,.054,.524),.019).rotation_euler.x=.152
    box(g,'SeatPan','Grip',(0,.016,.335),(.362,.384,.052),.016)
    # Integral handle with a genuine opening. The hoop is repeated on
    # every shared copy. All parts stay flat-shaded.
    slab(g,'Handle','BlueShell',[(-.139,.992),(-.131,1.109),(-.094,1.15),(.094,1.15),
         (.131,1.109),(.139,.992),(.098,.992),(.092,1.093),(.076,1.108),(-.076,1.108),
         (-.092,1.093),(-.098,.992)],-.301,-.256,1)
    bpy.context.view_layer.update()
    pts,faces,slots,ids = [],[],[],[]
    for child in list(g.children):
        m = child.data
        offset = len(pts)
        pts.extend(child.matrix_local @ v.co for v in m.vertices)
        for f in m.polygons:
            faces.append([offset+i for i in f.vertices])
            mat_name = m.materials[f.material_index].name
            if mat_name not in slots:
                slots.append(mat_name)
            ids.append(slots.index(mat_name))
        bpy.data.objects.remove(child,do_unlink=True)
    bpy.data.objects.remove(g,do_unlink=True)
    data = bpy.data.meshes.new('TILP_Seat')
    data.from_pydata(pts,[],faces)
    for name in slots:
        data.materials.append(materials[name])
    for f,idx in zip(data.polygons,ids):
        f.material_index = idx
    data.update()
    return data

def seating(g):
    data = prototype(g)
    i = 0
    def add(x,y,z,fold=False):
        nonlocal i
        i += 1
        seat = obj('Seat_%02d'%i,data,g,(x,y,z))
        seat['tip_up_position'] = fold
        return seat
    for s,rows in [(-1,[-2.8+.703*i for i in range(14)]),
                   (1,[-2.8+.703*i for i in range(6)]+[3.60+.715*i for i in range(5)])]:
        for y in rows:
            folding = y==3.60
            raised = .098 if y < -2.0 else 0
            z = 1.212 + raised
            for x in [.527,.97]:
                add(x*s,y,z,folding)
            if folding:
                for x in (.46,1.048):
                    rod(g,'FoldPivot','Steel',(x-.057,y-.176,z+.355),(x+.057,y-.176,z+.355),.04)
                box(g,'FoldSupport','Charcoal',(.759,y-.167,z+.132),(.80,.051,.264))
            else:
                box(g,'Plinth','Charcoal',(s*.758,y,z+.142),(.46,.234,.284),.024)
            box(g,'SeatBeam','Seal',(s*.754,y,z+.291),(.81,.133,.036))
    add(0,-2.8,1.31)
    box(g,'BackPlinth','Charcoal',(0,-2.8,1.465),(.509,.299,.31))
    box(g,'RearRiser','Charcoal',(0,-2.774,1.261),(2.392,.794,.097))
    assert i==51

def rails(g):
    for s in (-1,1):
        x = .326*s
        rail = .465*s
        ys = [-2.27,-.157,1.262,3.187,4.553,6.716] if s<0 else [-2.27,-.157,1.178,3.996,5.403,6.716]
        rod(g,'OverheadRail','Laurel',(rail,-2.908,2.673),(rail,7.127,2.673),.018)
        for y in ys:
            rod(g,'Upright','Laurel',(x,y,1.219),(x,y,2.502),.019)
            bend = [(x,y,2.49),(x+s*.021,y,2.553),(rail,y,2.661),(rail,y,2.875)]
            rings = []
            for i,point in enumerate(bend):
                tangent = (V(bend[min(3,i+1)]) - V(bend[max(0,i-1)])).normalized()
                u = tangent.cross(V((0,1,0)))
                rings.append([V(point)+.019*(u*cos(tau*j/8)+V((0,1,0))*sin(tau*j/8)) for j in range(8)])
            loft(g,'RailCrank','Laurel',rings)
            for z in [1.223,2.667]:
                xx = x if z<2 else rail
                rod(g,'PoleFerrule','Steel',(xx,y,z-.01),(xx,y,z+.031),.026)
            if y>0:
                box(g,'StopHousing','Charcoal',(x,y,2.095),(.048,.055,.098),.01)
                rod(g,'StopKey','Red',(x,y+.026,2.101),(x,y+.034,2.101),.016)
        for y in [-1.52,2.016,4.217,5.849]:
            rod(g,'RoofStay','Laurel',(rail,y,2.671),(rail,y,2.916),.013)
    # Guard the two foremost pairs without obstructing the gangway.
    for s in (-1,1):
        bars(g,'FrontRail','Laurel',[(s*.327,6.716,1.966),(s*1.17,6.716,1.966),(s*1.17,6.716,1.218)],.017)
        box(g,'KneeBoard','BlueShell',(s*.756,6.717,1.62),(.812,.033,.462),.011)

def ceiling(g):
    for s in (-1,1):
        loft(g,'AirDuct','Liner',[[(s*x,y,z) for x,z in [
            (.425,2.971),(.517,2.833),(.855,2.777),(1.209,2.833),(1.21,2.976)]] for y in (-3.098,7.384)])
        box(g,'LightHousing','Skirt',(s*.82,2.04,2.769),(.135,10.044,.044),.015)
        box(g,'AisleLamp','WarmTube',(s*.82,2.04,2.744),(.095,10.026,.009))
        for i in range(13):
            y = -2.70+i*.787
            box(g,'AirRegister','Skirt',(s*1.047,y,2.803),(.185,.265,.022),.008)
            for j in range(3):
                box(g,'Vent','Charcoal',(s*(.997+j*.044),y,2.79),(.012,.175,.006))
    for y in (-1.56,5.778):
        box(g,'EscapeHatch','Skirt',(0,y,2.939),(.691,.701,.054),.019)
        box(g,'HatchPanel','Porcelain',(0,y,2.909),(.62,.635,.019),.008)
        box(g,'HatchRelease','Red',(0,y-.229,2.89),(.156,.03,.021),.006)

def build(root):
    mat('Upholstery','182F5C',.92)
    mat('BlueShell','38465D',.69)
    mat('WarmTube','FFF0D3',.36,0,1,2.5)
    g = group('Saloon',root)
    seating(group('Seats',g))
    rails(group('Rails',g))
    ceiling(group('Ducts',g))
    access.build(g)
