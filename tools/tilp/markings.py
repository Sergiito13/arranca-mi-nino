"""Phase 3 side graphics and fittings. Y forward, Z up, dimensions in metres."""
from geo import *


def _foil(g,s,name,material,path,layer=0):
    # Relief in millimetres. Offset each stack to avoid coplanar caps.
    inner = 1.275 + .0013*layer
    return slab(g,name,material,path,s*inner,s*(inner+.001))


def _disc(y,z,r,n=12):
    return [(y+r*cos(tau*i/n),z+r*sin(tau*i/n)) for i in range(n)]


def _identity(g,s):
    # The driver's quarter window slopes down. Keep the entire inscription
    # below its sill. Both letterforms and emblems read from outside.
    y = 6.035 if s == 1 else 5.660
    for text,part,z,h in [('TRANSPORTES','Transportes',1.486,.119),
                          ('CABILDO DE LA PALMA','Cabildo',1.351,.094)]:
        label(g,part,'Laurel',text,(s*1.277,y,z),1.467,h,(s,0,0))

    def green(n,points,level=0):
        _foil(g,s,n,'Laurel',[(y+s*u,z) for u,z in points],level)

    # Triangular seven with the two round terminals of the printed mark.
    green('SevenStem',[(-1.177,1.596),(-.773,1.596),(-.766,1.571),
          (-.947,1.259),(-.985,1.278),(-.823,1.556),(-1.177,1.556)])
    green('SevenWedge',[(-1.15,1.529),(-.874,1.529),(-1.013,1.294)])
    green('SevenStart',_disc(-1.181,1.576,.042),1)
    green('SevenEnd',_disc(-.969,1.265,.038),1)

    # Simple open shield, central stem, two leaves and basal strokes.
    u = .916
    rim = [(-.129,.119),(-.129,-.053),(-.113,-.103),(-.073,-.139),
           (0,-.165),(.073,-.139),(.113,-.103),(.129,-.053),(.129,.119),
           (.109,.119),(.109,-.049),(.096,-.09),(.062,-.122),
           (0,-.143),(-.062,-.122),(-.096,-.09),(-.109,-.049),(-.109,.119)]
    green('CrestBorder',[(u+a,1.413+b) for a,b in rim])
    green('CrestPalm',[(u+a,1.413+b) for a,b in [
        (-.074,-.06),(.074,-.06),(.074,-.041),(.012,-.041),
        (.012,.173),(-.012,.173),(-.012,-.041),(-.074,-.041)]])
    for side in (-1,1):
        green('CrestFrond',[(u+side*a,1.413+b) for a,b in [
            (.031,.077),(.031,.122),(.06,.156),(.115,.16),
            (.115,.143),(.072,.138),(.052,.111),(.052,.077)]])
    green('CrestBase',rect(u,1.32,.132,.017))


def _access(g,s):
    y,z = 3.295,1.301
    _foil(g,s,'AccessBlue','Blue',rect(y,z,.125,.133,.008))

    def white(n,points):
        _foil(g,s,n,'Porcelain',[(y+s*a,z+b) for a,b in points],1)

    angles = [radians(114+i*21) for i in range(11)]
    white('AccessWheel',[(-.012+r*cos(a),-.019+r*sin(a))
                         for r,arc in [(.036,angles),(.028,angles[::-1])] for a in arc])
    white('AccessHead',_disc(-.014,.042,.011,10))
    white('AccessSeat',[(-.018,.027),(-.008,.027),(-.006,.016),(.013,.016),
                        (.013,.007),(-.005,.007),(-.003,0),(.022,0),
                        (.038,-.030),(.045,-.027),(.049,-.035),(.033,-.042),
                        (.016,-.010),(-.012,-.010)])


def _panels(g,s):
    # Split the rubbing strips and panel joints at every actual opening.
    joins = [(-3.088,1.376),(2.674,7.476)] if s == 1 else [(-3.088,7.935)]
    for a,b in joins:
        _foil(g,s,'LockerTop','Charcoal',rect((a+b)*.5,1.209,b-a,.008),1)
    for y in (-1.77,-.693,.693,2.699,4.14,5.386,6.775,7.458):
        _foil(g,s,'LockerJoint','Charcoal',rect(y,.792,.007,.816),2)
    spans = [(-3.085,-.641),(.641,5.439),(6.721,8.454)]
    if s == 1:
        spans = [spans[0],(.641,1.373),(2.677,5.439),(6.721,7.472)]
    for a,b in spans:
        _foil(g,s,'SillLip','Skirt',rect((a+b)*.5,.409,b-a,.052))

    _foil(g,s,'AccessPanelSeal','Steel',rect(7.107,1.022,.343,.215,.013))
    _foil(g,s,'AccessPanel','Porcelain',rect(7.107,1.022,.328,.200,.010),1)
    _foil(g,s,'AccessRecess','Charcoal',rect(6.99,1.023,.047,.064,.006),2)
    _foil(g,s,'AccessLatch','Chrome',rect(6.997,1.027,.023,.049,.004),3)

    for y in (-1.276,1.102,3.257,4.686,7.126):
        framed = y in (-1.276,3.257,4.686)
        if framed:
            _foil(g,s,'RepeaterBezel','Seal',rect(y,.711,.157,.090,.010))
        _foil(g,s,'SideMarker','Amber',rect(y,.719,.124 if framed else .105,.046,.006),1)
        _foil(g,s,'MarkerGlint','Lit',rect(y-.018,.732,.048,.006),2)

    # Service release and identification pads alongside the right-hand
    # apertures and in the matching service zones on the opposite side.
    for y,z in [(1.246,1.405),(7.292,1.344)]:
        _foil(g,s,'ServicePatch','Laurel',rect(y-.100,z,.078,.079,.003))
        _foil(g,s,'ServiceStripe','Blue',rect(y-.113,z,.017,.067),1)
        _foil(g,s,'ReleasePlate','Steel',rect(y,z+.072,.093,.045,.006))
        _foil(g,s,'ReleaseButton','Red',_disc(y,z,.037),1)
        _foil(g,s,'ReleaseIndicator','Laurel',rect(y,z-.074,.073,.060,.003))
    _access(g,s)


def build(root):
    g = group('SideMarkings',root)
    for s in (-1,1):
        side = group('GraphicsRight' if s == 1 else 'GraphicsLeft',g)
        # Painted wedges always point forward, unlike the handed wordmarks.
        _foil(side,s,'RearField','Laurel',[(-3.092,.609),(-2.307,.690),
              (-1.876,1.017),(-1.583,1.273),(-2.118,1.354),(-3.092,1.319)])
        _foil(side,s,'RearSweep','Laurel',[(-3.092,1.660),(-3.092,1.678),
              (-2.126,1.678),(-.652,1.232),(-2.118,1.507)])
        _foil(side,s,'RearAccent','Laurel',[(-1.032,1.678),(-.819,1.678),(.019,1.285)])
        _identity(side,s)
        _panels(side,s)
    return g
