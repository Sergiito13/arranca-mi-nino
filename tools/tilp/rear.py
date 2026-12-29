"""Rear hatch, integral bumper and light clusters. Dimensions in metres."""
from geo import *
from shell import back


def skin(x, z):
    # Interpolate the actual facets of EngineHatch and the two D returns.
    # A continuous quadratic would bury the reveal lines between stations.
    t = (z - .28) / 1.67
    w = 1.11 - .02*t
    edges = [(w*f, (1-t)*back(1.11*f,.28) + t*back(1.09*f,1.95))
             for f in (0, .43, .82, 1)]
    edges += [(1.254, (edges[-1][1]-3.095)*.5), (1.273,-3.095)]
    for (a,y), (b,v) in zip(edges, edges[1:]):
        if abs(x) <= b:
            return y + (v-y)*(abs(x)-a)/(b-a)
    raise ValueError('outside rear return')


def ribbon(g, name, material, sections, rise, depth=.004):
    # Each vertical section specifies x, lower lip, upper lip.
    rings = []
    for x,low,high in sections:
        rings.append([(x,skin(x,z)-rise+d,z) for z,d in
                      ((low,0),(high,0),(high,depth),(low,depth))])
    return loft(g,name,material,rings)


def cluster(parent, s):
    g = group('RearLamp_R' if s>0 else 'RearLamp_L', parent)

    def face(x,z):
        return -3.300 + .21*(x-1.01) + .007*(z-1)

    def optic(n,m,outline,offset,depth):
        rings = [[(s*x,face(x,z)-offset+d,z) for x,z in outline] for d in (0,depth)]
        return loft(g,n,m,rings)

    # The taper follows the access hatch. The carrier returns into the
    # corner casting, while the separate reflector cups face aft and out.
    optic('TailGasket','Ink',[(.907,.673),(1.051,1.474),(1.19,1.382),
          (1.227,1.261),(1.244,.881),(1.148,.785),(1.025,.714)],0,.065)
    optic('TailCarrier','Red',[(.925,.701),(1.062,1.436),(1.178,1.356),
          (1.211,1.248),(1.225,.889),(1.132,.792),(1.017,.73)],.004,.008)
    optic('StopSocket','Seal',[(1.026,1.172),(1.066,1.413),(1.165,1.343),
          (1.198,1.225),(1.197,1.112)],.008,.007)
    optic('StopPrism','Red',[(1.039,1.189),(1.068,1.388),(1.157,1.321),
          (1.183,1.229),(1.186,1.143)],.013,.009)
    optic('Indicator','Amber',[(1.052,1.237),(1.058,1.269),
          (1.184,1.218),(1.187,1.182)],.015,.005)
    optic('PositionSocket','Seal',[(.995,1.011),(1.019,1.151),
          (1.198,1.089),(1.211,.957),(1.135,.997),(1.056,1.027)],.007,.006)
    optic('PositionPrism','Red',[(1.009,1.027),(1.029,1.129),(1.185,1.079),
          (1.199,.982),(1.129,1.014),(1.058,1.041)],.012,.008)
    for i in range(3):
        z = 1.068 + .019*i
        optic('PrismaticFlute','Red',[(1.031,z),(1.174,z-.047),
              (1.174,z-.039),(1.031,z+.008)],.017,.007)
    optic('ReverseBacking','Steel',[(.962,.778),(.997,1.006),
          (1.053,1.021),(1.143,.987),(1.214,.924),
          (1.199,.869),(1.13,.813),(1.031,.761)],.008,.009)
    center = V((s*1.078,face(1.078,.899)-.009,.899))
    axis = V((s*.21,-1,.007)).normalized()
    lathe(g,'ReverseCup','Chrome',center,axis,
          [(-.005,.098),(.008,.102),(.014,.092),(.009,.077),
           (.003,.048),(.002,.021),(-.006,.021)],14)
    lathe(g,'ReverseFlute','Steel',center,axis,
          [(.004,.045),(.008,.058),(.011,.057),(.007,.042)],14)
    rod(g,'ReverseBulb','Porcelain',center,center+axis*.015,.028,10,.019)
    rod(g,'ReverseCover','Lens',center+axis*.015,center+axis*.019,.099,14,.082)
    # High-level outline lamp at the edge of the green cap.
    x,z = .942,2.935
    y = back(x,z)
    for n,m,dy,r in [('MarkerSeal','Ink',.013,.053),('MarkerLens','Red',.021,.042)]:
        rod(g,n,m,(s*x,y+.003,z),(s*x,y-dy,z),r,8,r*.85)


def build(root):
    g = group('RearFittings',root)
    hatch = group('EngineAccess',g)
    bumper = group('RearBumper',g)
    # Shadowed horizontal outlet and folded lower edge below the name.
    ribbon(hatch,'AirOutlet','Ink',[(-.830,1.729,1.742),(-.701,1.664,1.742),
           (-.47,1.656,1.742),(0,1.651,1.742),(.47,1.656,1.742),
           (.701,1.664,1.742),(.830,1.729,1.742)],.006,.012)
    for i in range(2):
        h = 1.679+.029*i
        ribbon(hatch,'OutletVane','Charcoal',[(x,h,h+.009) for x in
               (-.703,-.47,0,.47,.703)],.011,.008)
    ribbon(hatch,'HatchLip','Skirt',[(-.71,1.632,1.663),(-.47,1.601,1.653),
           (0,1.587,1.648),(.47,1.601,1.653),(.71,1.632,1.663)],.004)
    label(hatch,'RearDestination','Laurel','TILP',(0,-3.32750,1.844),.357,.123,(0,-1,0))
    # The latch sits above the bumper. The lower registration plate is blank.
    ribbon(hatch,'PullRecess','Skirt',[(-.535,.890,.897),(-.319,.741,.897),
           (0,.736,.897),(.319,.741,.897),(.535,.890,.897)],.003)
    box(hatch,'HandlePocket','Ink',(0,-3.33450,.868),(.387,.008,.049),.003)
    box(hatch,'HatchPull','Porcelain',(0,-3.33550,.816),(.372,.008,.084),.003)
    columns = (-1.25,-1.11,-.91,-.47,0,.47,.91,1.11,1.25)
    ribbon(bumper,'BumperJoint','Seal',[(x,.608+.060*x*x,.617+.060*x*x)
           for x in columns],.005,.008)
    ribbon(bumper,'Apron','Porcelain',[(x,.297+.017*x*x,.607+.060*x*x)
           for x in columns],.004,.024)
    ribbon(bumper,'LowerReturn','Ink',[(x,.281,.296+.017*x*x)
           for x in columns],.0045,.048)
    ribbon(bumper,'PlateWell','Skirt',[(-.506,.538,.548),(-.401,.361,.548),
           (0,.357,.548),(.401,.361,.548),(.506,.538,.548)],.0035,.006)
    box(bumper,'PlateFrame','Steel',(0,-3.33750,.451),(.539,.002,.131))
    box(bumper,'RegistrationPlate','Porcelain',(0,-3.33920,.451),(.52,.0016,.11))
    for s in (-1,1):
        ribbon(hatch,'HatchStripe','Laurel',[(s*x,a,b) for x,a,b in
               [(.529,.639,.645),(.899,.673,.929),(.97,.697,.991)]],.006,.009)
        ribbon(g,'CornerStripe','Laurel',[(s*x,a,b) for x,a,b in
               [(1.139,.658,1.282),(1.206,.539,1.298),(1.253,.572,1.307),
                (1.272,.593,1.313)]],.006,.018)
        seam = [(.826,1.74),(1.053,1.606),(1.034,1.417),(.893,.667),(.795,.321)]
        bars(hatch,'HatchJoint','Charcoal',[(s*x,skin(x,z)-.003,z) for x,z in seam],.004,6)
        ribbon(bumper,'ReflexSeal','Seal',[(s*.947,.446,.481),(s*.987,.445,.543),
               (s*1.067,.458,.553),(s*1.078,.469,.476)],.010,.012)
        ribbon(bumper,'ReflexLens','Red',[(s*.958,.454,.474),(s*.994,.453,.535),
               (s*1.064,.464,.543)],.015,.007)
        cluster(g,s)
    return g
