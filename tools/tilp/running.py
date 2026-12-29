"""Phase 4. Axle pivots correspond to the existing vehicle contract."""
from geo import *
from chassis import build as underframe

def rubber(g,s,dx):
    # 295/80 R22.5, 24 facets. Full width .295 m including the sidewalls.
    section = [(-.115,.282),(-.143,.317),(-.1475,.422),(-.139,.475),
               (-.112,.513),(-.090,.52175),(-.052,.52175),(-.048,.512),
               (-.044,.52175),(.044,.52175),(.048,.512),(.052,.52175),
               (.090,.52175),(.112,.513),(.139,.475),(.1475,.422),
               (.143,.317),(.115,.282)]
    lathe(g,'Tyre','Rubber',(s*dx,0,0),(s,0,0),section,24)
    lathe(g,'Sidewall','RubberEdge',(s*dx,0,0),(s,0,0),
          [(.144,.372),(.149,.376),(.149,.392),(.144,.395)],24)
    lathe(g,'WheelBarrel','Steel',(s*dx,0,0),(s,0,0),
          [(-.129,.198),(-.121,.295),(.141,.295),(.144,.203)],20)

def hub(g,s,d):
    p = V((s*d,0,0))
    axis = V((s,0,0))
    lathe(g,'Rim','Chrome',p,axis,[(.115,.204),(.132,.299),(.155,.308),
        (.163,.294),(.158,.278),(.148,.263),(.151,.215)],24)
    # Dished pressed cover and an inset ring around the centre.
    rod(g,'RimBase','Steel',p+axis*.117,p+axis*.154,.226,20,.239)
    lathe(g,'BrightCap','SatinAlloy',p,axis,[(.145,.068),(.15,.256),
         (.168,.248),(.192,.199),(.196,.094),(.188,.071)],16)
    rod(g,'HubDisc','Skirt',p+axis*.141,p+axis*.195,.076,16,.061)
    for i in range(10):
        a = tau*i/10
        centre = p + V((0,.268*cos(a),.268*sin(a)))
        vent = box(g,'RimSlot','Seal',centre+axis*.153,(.008,.022,.053),.003)
        vent.rotation_euler.x = a
        if i%2 == 0:
            stud = p+V((0,.116*cos(a),.116*sin(a)))
            rod(g,'CapRivet','Chrome',stud+axis*.194,stud+axis*.201,.012,6,.01)

def build(root):
    mat('Rubber','16181B',.84)
    mat('RubberEdge','25282C',.71)
    mat('SatinAlloy','D6D5CF',.31,.53)
    for s,side in [(-1,'L'),(1,'R')]:
        for front in (True,False):
            loc = (s*(1.04 if front else .93),6.08 if front else 0,.52175)
            g = group('Axle_'+('F' if front else 'R')+side,root,loc)
            for dx in ([0] if front else [-.159,.159]):
                rubber(g,s,dx)
            cover = group('HubCover',g,(s*(0 if front else .159),0,0))
            hub(cover,s,0)
            if not front:
                # Shallow rear centre dish between the two wheelhouse lips.
                for part in cover.children:
                    for vert in part.data.vertices:
                        depth = s*(vert.co.x+part.location.x)
                        if depth > .16:
                            vert.co.x -= s*(depth-.16)*.65
                    part.data.update()
    underframe(root)
