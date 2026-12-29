"""Right-side boarding wells and stowed mobility lift, in rear axle coordinates."""
from geo import *


def _rail(g, y, side, base_x):
    # One bent tube per side, with sections normal to the tangent at each bend.
    # The rail ends on the cheek plates; the walking line stays unobstructed.
    path = [(base_x,1.171),(base_x,1.964),(base_x+.015,2.008),
            (base_x+.050,2.026),(base_x+.087,2.012),
            (1.042,1.397),(1.065,1.365),(1.071,1.324),(1.071,.874)]
    rings = []
    for i,(x,z) in enumerate(path):
        x0,z0 = path[max(0,i-1)]
        x1,z1 = path[min(i+1,len(path)-1)]
        normal = V((z1-z0,0,x0-x1)).normalized()
        rings.append([V((x,y,z))+.018*(normal*cos(tau*k/10)+V((0,1,0))*sin(tau*k/10))
                      for k in range(10)])
    loft(g,'BoardingRail','Laurel',rings)
    for x,z in [(base_x,1.185),(1.071,.893)]:
        rod(g,'HandrailFerrule','Steel',(x,y,z-.027),(x,y,z+.031),.023,10)
        rod(g,'HandrailClamp','Grip',(x,y,z),(x,y+side*.059,z),.017,8)
        rod(g,'HandrailRosette','Steel',(x,y+side*.048,z),(x,y+side*.060,z),.033,10)


def _well(g,inner,a,b):
    # Four equal rises from the first step to the saloon deck. A single
    # folded stair pan closes the underside, leaving the longitudinal rail clear.
    outer = 1.179
    run = (outer-inner-.031)/4
    rise = (1.212-.330)/4
    y = (a+b)/2
    width = b-a-.044
    section = [(outer,.287)]
    for i in range(4):
        x,z = outer-i*run,.330+i*rise
        section.extend([(x,z-.005),(x-run,z-.005)])
        box(g,'StepGrip','Grip',(x-run/2-.014,y,z-.003),
            (run-.044,width-.014,.006),.0014)
        # A continuous yellow L-section wraps from the tread onto the riser.
        nosing = [(x-.034,z),(x+.006,z),(x+.006,z-.029),
                  (x-.002,z-.029),(x-.002,z-.004),(x-.034,z-.004)]
        slab(g,'SafetyNosing','BoardingYellow',nosing,a+.025,b-.025,1)
        for k in range(3):
            box(g,'StepRib','RubberEdge',(x-.064-.042*k,y,z+.0009),
                (.009,width-.026,.0026))
    section.extend([(inner+.031,1.207),(inner+.0005,1.207),
                    (inner+.0005,.900),(outer-run-.032,.287)])
    slab(g,'StairPan','Charcoal',section,a+.021,b-.021,1)
    edge = [(inner+.0002,1.212),(inner+.036,1.212),(inner+.036,1.183),
            (inner+.030,1.183),(inner+.030,1.206),(inner+.0002,1.206)]
    slab(g,'LandingEdge','BoardingYellow',edge,a+.023,b-.023,1)
    box(g,'Threshold','Steel',(1.188,y,.307),(.010,width,.035),.002)
    for side,wall in [(-1,a),(1,b)]:
        cheek = [(inner+.001,.625),(inner+.345,.292),(outer,.292),
                 (outer,1.21),(inner+.001,1.21)]
        slab(g,'WellCheek','Dash',cheek,wall-side*.002,wall-side*.0215,1)
        # Leave turning room beside the driver's screen at the rear edge
        # of the front well, where passengers turn toward the aisle.
        stop = .695 if a > 7 and side == -1 else inner+.086
        _rail(g,wall-side*.075,side,stop)
        # Recessed step lights, inset from the door and passenger path.
        for j in (0,2):
            x,z = outer-run*(j+.5),.330+rise*j+.077
            box(g,'CourtesyBezel','Seal',(x,wall-side*.023,z),(.095,.006,.034),.002)
            box(g,'StepLamp','Lit',(x,wall-side*.027,z),(.073,.004,.014),.001)


def _mobility(g):
    # Folded up against the forward cheek of the centre stairwell.
    # The parent pivot follows the lower hinge pin, parallel to the X axis.
    frame = group('PMR_LiftFolded',g,(.752,2.776,1.264))
    box(frame,'LiftPlinth','Grip',(0,.017,-.028),(.804,.118,.049),.007)
    rod(frame,'LiftPivot','Steel',(-.401,0,0),(.401,0,0),.023,12)
    for y in (-.023,.022):
        box(frame,'FoldedPlate','Steel',(0,y,.307),(.708,.035,.583),.007)
        for s in (-1,1):
            box(frame,'LiftEdge','BoardingYellow',(s*.344,y,.304),(.026,.037,.572),.004)
    box(frame,'PlatformGrip','Grip',(0,.041,.309),(.649,.006,.532),.002)
    for s in (-1,1):
        x = s*.379
        box(frame,'LiftUpright','Seal',(x,.014,.249),(.034,.079,.53),.005)
        rod(frame,'LiftCylinder','Steel',(x,.054,.061),(x,.054,.435),.022,10)
        rod(frame,'LiftRam','Chrome',(x,.054,.428),(x,.032,.570),.014,8)
        rod(frame,'FoldingHinge','Steel',(s*.239,0,.588),(s*.39,0,.588),.029,10)
        box(frame,'LiftCatch','BoardingYellow',(s*.221,.045,.505),(.052,.018,.048),.005)
    # Painted floor pictogram between the pack and the first fold-up seats.
    spot = group('PMR_FloorMark',g,(.735,3.124,1.213))
    slab(spot,'BayMark','Blue',rect(0,0,.398,.398,.034),0,.001,2)
    angles = [radians(114+i*21) for i in range(11)]
    arc = [(-.042+r*cos(t),-.047+r*sin(t))
           for r,seq in ((.112,angles),(.086,angles[::-1])) for t in seq]
    slab(spot,'BayWheel','Porcelain',arc,.0013,.0023,2)
    rod(spot,'BayHead','Porcelain',(-.045,.139,.0013),(-.045,.139,.0023),.032,12)
    slab(spot,'BaySeat','Porcelain',[(-.06,.095),(-.026,.095),(-.022,.059),
        (.038,.059),(.038,.031),(-.019,.031),(-.017,.012),(.063,.012),
        (.119,-.087),(.144,-.076),(.154,-.102),(.103,-.126),(.044,-.018),
        (-.037,-.018)],.0013,.0023,2)


def build(root):
    mat('BoardingYellow','F8BD19',.54)
    g = group('PassengerAccess',root)
    _well(group('FrontSteps',g),.270,7.480,8.420)
    _well(group('CentreSteps',g),.291,1.380,2.670)
    _mobility(g)
    return g
