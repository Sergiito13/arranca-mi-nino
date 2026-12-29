"""Phase 3: front end, fittings, hinged leaves, glazing and graphics."""
from geo import *
from shell import front, back, DOORS, SILL, EAVE, POSTS
import rear, markings

def fittings():
    mat('Chrome','DBE1DF',.23,.83)
    mat('Steel','879097',.38,.67)
    mat('Amber','FF7917',.3,.22,1,.12)
    mat('Red','AF151A',.28,.15)
    mat('Blue','175DAB')
    mat('Lit','FFFBED',.31,0,1,2.4)
    mat('Lens','C4D3D7',.15,.25,.135)
    mat('Mirror','7E959E',.14,.85)
    mat('LED','202222',.4)
    mat('DarkTint','112432',.21,.1,.56)

def windows(g):
    for s in (-1,1):
        for i,(a,b) in enumerate(zip(POSTS,POSTS[1:])):
            if s==1 and i in (4,8):
                continue
            x = s*1.271
            a,b = a+.034,b-.034
            base = [(a,1.701),(b,1.701)]
            if s<0 and b>6.715:
                base = [(a,1.701)] + ([(6.715,1.701)] if a<6.715 else [])
                if a>6.715:
                    base = [(a,1.7-.64*(a-6.715)/1.755)]
                base.append((b,1.7-.64*(b-6.715)/1.755))
            poly = base+[(b,2.971),(a,2.971)]
            pane(g,'Side','DarkTint' if i<8 else 'Smoke',[(x,y,z) for y,z in poly[::s]])
            if i<8:
                box(g,'Slider','Ink',(x-s*.007,(a+b)*.5,2.408),(.017,b-a,.026))
        # Black ceramic mask on the corner, below the driver's quarter lights.
        slab(g,'SideFlash','Ink',[(6.64,1.682),(7.473,1.682),(7.473,1.40)],s*1.271,s*1.275)
    for fn,j,z0,z1,w0,w1 in ((front,1,1.235,2.64,1.161,1.126),(back,-1,1.95,2.835,1.09,1.04)):
        def edge(f,z,w):
            return (f*w,fn(f*w,z)-j*.004,z)
        stops = [-1,-.82,-.43,0,.43,.82,1]
        for a,b in zip(stops,stops[1:]):
            p = [edge(a,z0,w0),edge(b,z0,w0),edge(b,z1,w1),edge(a,z1,w1)]
            pane(g,'Windscreen' if j==1 else 'Rear','Clear' if j==1 else 'DarkTint',p[::-j])
            for i,h in [(0,z0),(2,z1)]:
                rod(g,'Rubber','Ink',p[i],p[i+1],.017,6)
        for a in [-1,1]:
            rod(g,'SideGasket','Ink',edge(a,z0,w0),edge(a,z1,w1),.023)

def leaf(root,n,pivot,w,front_door=False):
    # Local +Y/-Y spans the opening from the hinge. Animation at this root.
    g = group(n,root,(1.242,pivot,.304))
    direction = 1 if w>0 else -1
    half = w*.5
    width = abs(w)
    h = 2.612
    for v in (0,w):
        box(g,'EdgeSeal','Seal',(0,v,h/2),(.061,.045,h),.004)
        box(g,'EdgeTrim','Steel',(.031,v,h/2),(.005,.011,h-.014))
    for z in (.035,h-.036):
        box(g,'Transom','Ink',(0,half,z),(.062,width-.043,.069))
    if front_door:
        box(g,'Header','Ink',(0,half,h-.184),(.059,width-.044,.257))
        slab(g,'EntryApron','Porcelain',[(.02,.068),(w-.02,.068),(w-.02,.74),(.02,1.085)],-.025,.03)
        base = [(.02,1.085),(w-.02,.74)]
        top = h-.30
    else:
        box(g,'Kickplate','Seal',(0,half,.126),(.061,width-.045,.114))
        base = [(.022*direction,.182),(w-.022*direction,.182)]
        top = h-.066
    poly = base+[(base[-1][0],top),(base[0][0],top)]
    pane(g,'Door','Smoke',[(.021,y,z) for y,z in poly[::direction]])
    bars(g,'Reveal','Ink',[(.015,y,z) for y,z in poly+[poly[0]]],.021)
    for z in (.28,h-.28):
        rod(g,'Hinge','Steel',(-.02,0,z-.06),(-.02,0,z+.06),.033)
    return g

def front_trim(g):
    # Raised sign housing, sheltered from the glass.
    box(g,'SignFrame','Ink',(0,8.666,2.831),(1.54,.114,.354),.039)
    box(g,'SignFace','LED',(0,8.726,2.831),(1.426,.015,.279),.007)
    label(g,'Destination','Lit','TILP',(0,8.736,2.839),.676,.193,(0,1,0))
    # Shallow, faceted green apron tapering to the centre badge.
    for s in (-1,1):
        def panel(n,m,outline,shift=.0,depth=.009):
            rings = [[(s*x,front(x,z)+dy,z) for x,z in outline] for dy in (shift-depth,shift)]
            return loft(g,n,m,rings)
        panel('NoseFacet','Laurel',[(.001,.68),(.62,.694),(.82,1.0),(1.155,1.06),(1.15,1.233),(.001,1.15)],.009)
        panel('GrilleWing','Chrome',[(.145,.871),(.67,.907),(.607,.846),(.145,.815)],.022)
        panel('LampBezel','Seal',[(.637,.677),(.788,.952),(1.212,1.020),(1.199,.83),(1.14,.765)],.018,.034)
        panel('Brightwork','Chrome',[(.663,.695),(.80,.933),(1.195,.998),(1.186,.844),(1.126,.783)],.022)
        for i,(x,z,r) in enumerate([(.838,.82,.078),(.992,.856,.072),(1.129,.894,.046)]):
            y = front(x,z)
            rod(g,'LampCup','Steel',(s*x,y+.013,z),(s*x,y+.04,z),r,12,r*.84)
            rod(g,'LampCore','Amber' if i==2 else 'Porcelain',(s*x,y+.041,z),(s*x,y+.048,z),r*.69,10,r*.54)
            lathe(g,'LampRing','Chrome',(s*x,y+.046,z),(0,1,0),[(-.009,.72*r),(.002,.66*r),(.005,.83*r),(-.005,.94*r)],12)
        panel('HeadlampCover','Lens',[(.67,.708),(.808,.932),(1.192,.995),(1.179,.847),(1.12,.789)],.064,.003)
        panel('BumperCorner','Porcelain',[(.61,.305),(1.09,.314),(1.239,.41),(1.23,.83),(.638,.665)],.026,.092)
        panel('FogRecess','Skirt',[(.749,.408),(.93,.44),(1.058,.566),(.82,.53)],.033)
        panel('FogGlass','Chrome',[(.799,.43),(.925,.451),(1.015,.544),(.85,.51)],.036)
        panel('RoofMarker','Chrome',[(.94,3.027),(1.046,3.014),(1.02,3.064),(.93,3.078)],.031)
        # Paired pantograph arms and flat blades, bowed around the windscreen.
        def pos(x,z,d=.025):
            return (s*x,front(x,z)+d,z)
        for a in (.79,.824):
            rod(g,'WiperArm','Seal',pos(a,1.202),pos(.416,1.382),.012,7)
        rod(g,'WiperBoss','Ink',pos(.806,1.201,.014),pos(.806,1.201,.038),.039)
        bars(g,'Wiper','Ink',[pos(x,1.392,.032) for x in (.035,.425,.819)],.014,6)
        bars(g,'MirrorBracket','Ink',[(s*1.185,8.454,2.581),(s*1.39,8.476,2.581),
            (s*1.475,8.554,2.507),(s*1.475,8.57,2.428)],.052,8)
        box(g,'MirrorShell','Ink',(s*1.468,8.561,2.256),(.196,.136,.477),.028)
        box(g,'MirrorCap','Porcelain',(s*1.468,8.601,2.266),(.189,.098,.437),.026)
        box(g,'MirrorFace','Mirror',(s*1.468,8.489,2.258),(.155,.012,.421),.005)
    badge(g,0,8.822,.874,.143)
    box(g,'PlateRecess','Skirt',(0,8.805,.472),(.56,.036,.14),.01)
    box(g,'FrontPlate','Porcelain',(0,8.828,.473),(.517,.012,.111),.003)
    box(g,'BumperLip','Skirt',(0,8.789,.328),(1.42,.102,.063),.025)

def build(root):
    fittings()
    g = group('Exterior',root)
    windows(group('Windows',g))
    front_trim(group('Nose',g))
    for n,p,w in [('Door_F',7.534,.832),('Door_M1',1.435,.563),('Door_M2',2.615,-.563)]:
        leaf(root,n,p,w,n=='Door_F')
    rear.build(root)
    markings.build(root)
