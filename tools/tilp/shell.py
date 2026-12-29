"""Phase 2. Openings are built into the panel outlines; there is no box under the skin."""
from geo import *

# Apertures in the unscaled rear-axle datum. Centre opening takes two leaves.
DOORS = ((1.38,2.67),(7.48,8.42))
SILL, EAVE = 1.68, 2.982
POSTS = [-3.045,-1.89,-.53,.61,1.34,2.71,4.14,5.63,7.44,8.46]

FASCIA_SETBACK = 0.0

def front(x,z):
    return 8.84 - FASCIA_SETBACK - .09*abs(x)**2 - max(0,z-1.22)*.092

def back(x,z):
    return -3.34 + (.0055 if FASCIA_SETBACK else 0) + .043*abs(x)**2 + max(0,z-1.65)*.049

def side(g,s):
    # Recessed load bay doors, with folded lower edge. Each aperture spans
    # a real wheel well and extends below the hub centre on both sides.
    spans = [(-3.10,-.635),(.635,5.445),(6.715,8.47)]
    if s > 0:
        spans = [spans[0],(.635,1.38),(2.67,5.445),(6.715,7.48)]
    for a,b in spans:
        wall = loft(g,'SillFold','Porcelain', [[(s*x,y,z) for x,z in
            [(1.203,.286),(1.246,.28),(1.274,.378),(1.274,SILL),(1.206,SILL)]] for y in (a,b)])
        if s < 0 and b == 8.47:
            # Fold down the last edge of the driver's sill into the cab.
            panel = wall
            for v in panel.data.vertices:
                p = v.co + panel.location
                if p.z > 1.65:
                    v.co.z -= .64*(p.y-a)/(b-a)
            panel.data.update()
    for y in (0,6.08):
        arc = [(y-.635*cos(i*pi/14),.522+.635*sin(i*pi/14)) for i in range(15)]
        outer = [(y-.677*cos(i*pi/14),.522+.677*sin(i*pi/14)) for i in range(15)]
        slab(g,'ArchCut','Porcelain',arc+[(y+.635,SILL),(y-.635,SILL)],s*1.206,s*1.274)
        # Recessed black well and a paint return, open on the outboard side.
        inner = [(y-.609*cos(i*pi/14),.522+.609*sin(i*pi/14)) for i in range(15)]
        slab(g,'ArchFlange','Skirt',arc+outer[::-1],s*1.272,s*1.275)
        slab(g,'SplashShield','Ink',inner+arc[::-1],s*.555,s*1.268)
        slab(g,'InnerArch','Seal',[(y-.635,.31)]+arc+[(y+.635,.31)],s*.53,s*.553)
    for i,y in enumerate(POSTS):
        w = .08 if i not in (0,len(POSTS)-1) else .076
        if s == 1 and i in (4,5,8,9):
            bottom = .31
            if i in (4,5,8):
                bottom = SILL
        else:
            bottom = SILL
        if s == -1 and y > 6.715:
            bottom = SILL - .64*(y-6.715)/(8.47-6.715)
        box(g,'Pillar','Ink',(s*1.238,y,(bottom+EAVE)/2),(.071,w,EAVE-bottom))
    # Driver's side has a real, deeper cab window, never a left entrance.
    if s == -1:
        slab(g,'CabQuarterSeal','Ink',[(6.715,1.68),(8.47,1.04),(8.47,1.07),(6.715,1.71)],-1.275,-1.206)
    for a,b in DOORS if s == 1 else []:
        for y in (a+.012,b-.012):
            box(g,'DoorReveal','Seal',(1.233,y,1.611),(.078,.024,2.642))
        box(g,'DoorLintel','Ink',(1.238,(a+b)*.5,2.958),(.066,b-a,.048))
    for a,b in zip(POSTS,POSTS[1:]):
        if s == 1 and (a,b) in [(1.34,2.71),(7.44,8.46)]:
            continue
        if s == -1 and b > 6.715:
            if a < 6.715:
                box(g,'CabTailSeal','Ink',(-1.24,(a+6.715)*.5,1.698),(.068,6.715-a,.036))
        else:
            box(g,'LowerSeal','Ink',(s*1.24,(a+b)*.5,1.698),(.068,b-a-.081,.036))
        box(g,'UpperSeal','Ink',(s*1.235,(a+b)*.5,2.958),(.068,b-a-.081,.048))

def end_band(g,name,material,fn,z0,z1,w0,w1,depth):
    # Faceted end wrap, hollow behind the thin front/rear header.
    sign = 1 if fn == front else -1
    rings = []
    for z,w in [(z0,w0),(z1,w1)]:
        row = [(w*f,fn(w*f,z),z) for f in (-1,-.82,-.43,0,.43,.82,1)]
        rings.append(row+[(x,y-sign*depth,z) for x,y,z in reversed(row)])
    loft(g,name,material,rings)

def build(root):
    g = group('Structure',root)
    for s in (-1,1):
        side(group('RightSide' if s==1 else 'LeftSide',g),s)
        for nose in (True,False):
            fn = front if nose else back
            y = 8.465 if nose else -3.095
            mid = 1.235 if nose else 1.95
            widths = [1.13,1.161,1.126,1.066] if nose else [1.11,1.09,1.045,1.03]
            levels = [.28,mid,2.64,3.027]
            rings = []
            for z,w in zip(levels,widths):
                j = 1 if nose else -1
                end = fn(w,z)
                rings.append([(s*x,v,z) for x,v in [(1.273,y),(1.254,(y+end)*.5),
                    (w,end),(w-.022,end-j*.064),(1.167,y-j*.016)]])
            loft(g,'A_Post' if nose else 'D_Post','Laurel' if nose else 'Porcelain',rings)
    end_band(g,'FrontApron','Porcelain',front,.28,.67,1.13,1.157,.13)
    end_band(g,'FrontCowl','Laurel',front,.67,1.235,1.157,1.161,.105)
    end_band(g,'DestinationBox','Ink',front,2.64,3.035,1.126,1.06,.135)
    end_band(g,'EngineHatch','Porcelain',back,.28,1.95,1.11,1.09,.106)
    end_band(g,'RearCap','Laurel',back,2.835,3.035,1.044,1.03,.095)
    # Continuous roof rail, crowned panel and rounded AC fairing.
    def roofring(width,y0,y1,b,z):
        return [(x,y,z) for x,y in rect(0,(y0+y1)/2,2*width,y1-y0,b)]
    loft(g,'CantRail','Laurel',[roofring(*row) for row in [
        (1.273,-3.248,8.678,.205,2.982),(1.268,-3.249,8.673,.215,3.052),
        (1.219,-3.203,8.616,.183,3.103),(1.105,-3.15,8.567,.134,3.135)]])
    box(g,'WhiteRoof','Porcelain',(0,2.71,3.135),(1.966,11.38,.014),.006)
    loft(g,'AC_Pod','Porcelain',[roofring(*row) for row in [
        (.874,.045,3.574,.072,3.143),(.892,.028,3.587,.09,3.233),
        (.819,.139,3.476,.144,3.328),(.688,.287,3.326,.203,3.37)]])
    box(g,'Ceiling','Liner',(0,2.716,2.974),(2.393,11.50,.017))
    # Floor has genuine stepwell cut-outs at both right-hand portals.
    outline = [(-1.207,-3.217),(1.207,-3.217),(1.207,1.38),(.291,1.38),
        (.291,2.67),(1.207,2.67),(1.207,7.48),(.27,7.48),(.27,8.435),
        (1.17,8.435),(1.12,8.64),(-1.12,8.64),(-1.207,8.435)]
    slab(g,'SaloonDeck','Charcoal',outline,1.17,1.212,2)
    return g
