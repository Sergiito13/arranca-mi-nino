"""Underfloor layout from the underside view. X positive on the door side."""
from geo import *


def frame(g):
    # The right rail doglegs inboard around both stair wells. Each rail
    # has a continuous web and two flanges, including through the bends.
    left = [(-.478,-3.16),(-.478,8.58)]
    right = [(.478,-3.16),(.478,.97),(.207,1.32),(.207,2.73),
             (.478,3.06),(.478,7.03),(.207,7.405),(.207,8.58)]
    for path in (left,right):
        for n,m,w,a,b in [('RailWeb','Seal',.049,.453,.71),
                          ('LowerFlange','Charcoal',.092,.423,.466),
                          ('UpperFlange','Charcoal',.088,.702,.743)]:
            loft(g,n,m,[[(x+dx,y,z) for dx,z in
                         [(-w/2,a),(w/2,a),(w/2,b),(-w/2,b)]] for x,y in path])
    for y in (-3.095,-.893,.911,1.311,2.739,3.54,5.222,7.034,7.414,8.514):
        box(g,'Crossmember','Charcoal',(0,y,.775),(2.374,.086,.173),.008)
        if y in (-.893,.911,3.54,5.222,7.034):
            for s in (-1,1):
                box(g,'RailCleat','LED',(s*.478,y,.589),(.118,.108,.352),.008)
                for dy in (-.027,.027):
                    rod(g,'CleatBolt','Steel',(s*.478,y+dy,.419),(s*.478,y+dy,.401),.014,6)
    # Floor stiffeners stop at the entrance portals.
    for y in (-2.98,-1.92,-.82,.821,1.297,2.805,3.61,4.545,5.33,6.81,7.342,8.475):
        box(g,'FloorJoist','Seal',(0,y,1.106),(2.405,.074,.139),.006)
    for y in (-2.957,-.83,.905,3.541,5.196,7.013):
        for s in (-1,1):
            bars(g,'FloorTruss','Charcoal',[(s*.469,y,.595),(s*1.151,y,1.076)],.042,6)


def cases(g):
    # Rolled corners and a shallow folded bottom are part of each casing.
    def case(name,x,y,w,d,base,top,finish='Seal'):
        rings = [[(u,v,z) for u,v in rect(x,y,w-k,d-k,b)]
                 for z,k,b in [(base,.088,.035),(base+.044,0,.048),
                               (top-.024,0,.048),(top,.045,.032)]]
        loft(g,name,finish,rings)
        for sign in (-1,1):
            box(g,'CaseBand','Charcoal',(x,y+sign*d*.293,(base+top)/2),
                (w+.017,.042,top-base+.032),.009)
    # The two door wells on the right stay open down to the road.
    for s in (-1,1):
        case('RearServiceBay',s*.858,-1.982,.618,2.05,.51,1.055,'LED')
        case('LuggageCase',s*.859,4.397,.608,1.51,.435,1.049)
    case('LongServiceBay',-.854,2.43,.606,1.944,.429,1.05)
    case('ElectricalCase',.86,3.136,.613,.675,.46,1.044)
    case('AuxiliaryCase',.854,1.116,.61,.298,.492,1.04)
    case('FrontEquipment',-.848,7.794,.609,1.284,.497,1.057,'LED')
    case('FrontShroud',-.131,7.804,.57,1.296,.48,1.061,'LED')
    case('RearPanel',0,-2.004,.813,1.973,.539,1.052,'LED')
    for i in range(5):
        box(g,'CoolingLouvre','Charcoal',(0,-2.69+i*.071,.52),(.656,.037,.058),.009)
    # Air reservoirs mounted across the short service bay behind the steps.
    for x in (-.922,-.65):
        rod(g,'AirBottle','Charcoal',(x,.975,.58),(x,1.323,.58),.12,12)
        for y in (1.035,1.27):
            rod(g,'BottleClamp','Steel',(x,y,.58),(x,y+.026,.58),.126,12)


def fuel(g):
    # Nominal outer volume of the chamfered prism, no fuel simulation.
    w,h,b = .34,.59,.055
    length = .340 / (w*h-2*b*b)
    x,y,z = -.257,2.284,.68
    def section(t,extra):
        return [(u,t,v) for u,v in rect(x,z,w+extra,h+extra,b)]
    tank = loft(g,'Tank_340L','Steel',[section(y+k*length,0) for k in (-.5,.5)])
    tank['nominal_litres'] = 340
    for t in (y-.589,y+.589):
        loft(g,'TankStrap','Seal',[section(t+dy,.021) for dy in (-.03,.03)])
        box(g,'TankCradle','Charcoal',(x,t,1.012),(.402,.053,.08),.005)
    bars(g,'FillerNeck','Charcoal',[(x,1.501,.824),(-.37,1.21,.933),
         (-.755,.858,.956),(-1.199,.857,.896)],.043,10)
    rod(g,'Drain','LED',(x,2.542,.395),(x,2.542,.366),.019,6)


def axles(parent):
    for y in (0,6.08):
        front = y > 0
        g = group('SteeringAxle' if front else 'DrivenAxle',parent)
        span = .899 if front else .665
        rod(g,'AxleBeam','Charcoal',(-span,y,.522),(span,y,.522),.069 if front else .094,10)
        if front:
            rod(g,'TrackRod','Steel',(-.819,y-.202,.508),(.819,y-.202,.508),.023)
        for s in (-1,1):
            rod(g,'SpindleBoss','LED',(s*(span-.093),y,.522),
                (s*(span+.034),y,.522),.123,12,.152)
            # Triangulated trailing links, steering arm and damper.
            if front:
                rod(g,'SteeringArm','Charcoal',(s*.862,y,.521),(s*.811,y-.207,.51),.038)
                rod(g,'Kingpin','Steel',(s*.827,y,.381),(s*.827,y,.652),.046,10)
            for j in (-1,1):
                a = (s*(span-.071),y+j*.05,.525)
                b = (s*.475,y+j*.834,.603)
                rod(g,'RadiusLink','Charcoal',a,b,.039,8,.03)
                rod(g,'LinkBush','Seal',(b[0]-.064,b[1],b[2]),(b[0]+.064,b[1],b[2]),.072,10)
            x = s*(.68 if front else .62)
            rod(g,'SpringSeat','Charcoal',(x,y,.568),(x,y,.685),.131,10)
            for i in range(3):
                a = .67+i*.119
                rod(g,'AirSpring','Seal',(x,y,a),(x,y,a+.124),.113,12,.128)
            rod(g,'BellowsCap','Charcoal',(x,y,1.026),(x,y,1.112),.136,10)
            rod(g,'DamperBody','Charcoal',(s*.571,y-.117,.52),(s*.49,y-.277,.896),.045)
            rod(g,'DamperRod','Steel',(s*.502,y-.254,.842),(s*.448,y-.35,1.113),.023)
            w = .396 if front else .603
            x = s*(1.008 if front else .923)
            box(g,'FlapBracket','Charcoal',(x,y-.605,.714),(w+.014,.049,.063),.008)
            slab(g,'MudFlap','Seal',rect(x,.493,w,.415,.018),y-.619,y-.598,1)
            for k in (-1,0,1):
                box(g,'FlapRib','Ink',(x+k*w*.29,y-.62,.456),(.009,.005,.261))


def power(g):
    # Longitudinal engine and transmission as in view 08, with the
    # propeller shaft terminating at the driven rear axle.
    rod(g,'Differential','Seal',(0,-.183,.525),(0,.184,.525),.219,12,.201)
    rod(g,'DiffCover','Charcoal',(0,-.198,.525),(0,-.162,.525),.189,12)
    rod(g,'Pinion','Charcoal',(0,.139,.525),(0,.342,.525),.15,10,.087)
    rod(g,'PropellerShaft','Steel',(0,.269,.525),(0,4.265,.604),.053,12)
    for t in (.318,.801,3.644,4.152):
        z = .525+(t-.269)*.079/3.996
        rod(g,'UniversalJoint','Charcoal',(0,t-.039,z),(0,t+.041,z),.084,10)
        rod(g,'JointBand','Steel',(0,t-.013,z),(0,t+.018,z),.089,10)
    rod(g,'Gearcase','Charcoal',(0,4.151,.613),(0,4.705,.641),.119,12,.274)
    for i in range(5):
        t = 4.231+i*.108
        z = .617+i*.0054
        rod(g,'CasingRib','LED',(0,t,z),(0,t+.025,z),.164+i*.03,12)
    rod(g,'BellHousing','Steel',(0,4.679,.645),(0,4.776,.645),.296,12)
    box(g,'EngineBlock','Charcoal',(0,5.264,.725),(.726,1.091,.63),.064)
    loft(g,'Sump','Seal',[[(u,v,z) for u,v in rect(0,5.217,w,d,b)]
         for z,w,d,b in [(.288,.37,.681,.051),(.348,.432,.762,.058),(.477,.576,.877,.074)]])
    for i in range(6):
        t = 4.926+i*.137
        box(g,'BlockRib','LED',(0,t,.69),(.751,.041,.533),.01)
        box(g,'SumpRib','Charcoal',(0,t-.051,.344),(.431,.019,.101),.006)
    rod(g,'OilPlug','Steel',(0,5.132,.307),(0,5.132,.281),.027,6)
    box(g,'Radiator','Seal',(0,6.469,.71),(.823,.195,.627),.043)
    for i in range(11):
        box(g,'RadiatorFin','Charcoal',((i-5)*.064,6.474,.431),(.021,.18,.082),.004)
    bars(g,'Exhaust','Steel',[(-.336,5.618,.634),(-.398,5.273,.426),
         (-.393,3.8,.397),(-.288,3.578,.455),(-.253,3.488,.53)],.047,10)
    rod(g,'Silencer','Charcoal',(-.253,3.606,.547),(-.253,3.224,.547),.137,12)
    bars(g,'ExhaustOutlet','Steel',[(-.253,3.282,.546),(-.452,3.027,.36),
         (-1.184,3.024,.355)],.042,10)
    lathe(g,'OutletRim','Steel',(-1.169,3.024,.355),(-1,0,0),
          [(0,.048),(.058,.048),(.058,.039),(0,.039)],10)


def build(root):
    g = group('Chassis',root)
    frame(group('LadderFrame',g))
    cases(group('ServiceBays',g))
    fuel(group('FuelSystem',g))
    axles(g)
    power(group('Driveline',g))
    return g
