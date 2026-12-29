"""Phase 5 • cockpit. Driver looks towards positive Y."""
from geo import *
import almex

def instrument(g,x,z):
    a,b = (x,8.514,z),(x,8.476,z)
    rod(g,'InstrumentCan','Seal',a,b,.081,24,.079)
    lathe(g,'Bezel','Chrome',b,(0,-1,0),[(-.01,.077),(.004,.076),(.005,.072),(-.003,.071)],24)
    rod(g,'Dial','Ink',b,(x,8.47,z),.072,24)
    for i in range(17):
        angle = radians(220-16*i)
        def tick(r,d):
            return (x+cos(angle)*r,8.466-d,z+sin(angle)*r)
        rod(g,'Graduation','Porcelain',tick(.051 if i%2==0 else .058,0),tick(.064,0),.0014,4)
        if i%4==0:
            label(g,'DialIndex','Skirt',str(i*5 if x>-.68 else i//4),tick(.044,.002),.012,.008,(0,-1,0))
    rod(g,'Needle','Amber',(x,8.459,z),(x-.048,8.459,z-.017),.0019,6)
    rod(g,'Pin','Steel',(x,8.46,z),(x,8.454,z),.007,8)

def wheel(g):
    wheel = group('Steering',g,(-.68,8.272,2.018))
    wheel.rotation_euler.x = -.52
    rim = [(.017*sin(tau*i/8),.215+.017*cos(tau*i/8)) for i in range(8)]
    lathe(wheel,'HandWheel','Grip',(0,0,0),(0,1,0),rim,32)
    for s in [-1,1]:
        slab(wheel,'Spoke','Dash',[(s*x,z) for x,z in [(.047,.054),(.199,.038),(.209,-.007),(.074,-.035)]],-.018,.015,1,.005)
        slab(wheel,'LowerSpoke','Grip',[(s*x,z) for x,z in [(.045,-.06),(.109,-.173),(.08,-.197),(.015,-.09)]],-.01,.018,1,.005)
        for k in range(3):
            box(wheel,'Key','Seal',(s*(.11+k*.022),-.022,.009),(.017,.01,.024),.003)
            box(wheel,'KeyMark','Skirt',(s*(.11+k*.022),-.0275,.009),(.009,.001,.002))
    slab(wheel,'Pad','Dash',[(-.095,.055),(-.047,.082),(.047,.082),(.095,.055),(.062,-.084),
         (0,-.102),(-.062,-.084)],-.04,.022,1,.012)
    icon = group('SteeringBadge',wheel,(0,-.041,.014))
    icon.rotation_euler.z = pi
    badge(icon,0,0,0,.033)
    rod(g,'Column','Dash',(-.68,8.311,2.016),(-.68,8.495,1.88),.063)
    for s in (-1,1):
        rod(g,'Stalk','Grip',(-.68,8.394,1.99),(-.68+s*.213,8.346,2.03),.009)
        rod(g,'Wand','Seal',(-.68+s*.178,8.352,2.022),(-.68+s*.221,8.342,2.037),.017,8)

def switches(g,x,y,z,n):
    box(g,'SwitchBank','Ink',(x,y,z),(.042*n+.011,.024,.059),.006)
    for i in range(n):
        xx = x+(i-(n-1)/2)*.042
        box(g,'Rocker','Red' if i==0 and n==5 else 'Dash',(xx,y-.015,z),(.035,.025,.048),.005)
        box(g,'KeyLegend','Skirt',(xx,y-.028,z+.006),(.012,.002,.006))

def console(g):
    mat('Dash','343B49',.61)
    mat('Grip','1D222B',.69)
    mat('Readout','A9DCA0',.32,0,1,.72)
    mat('Monitor','334A55',.3)
    mat('DriverCloth','18274C',.91)
    # Continuous sculpted wraparound moulding, one stepped section at a time.
    sections = [(-1.17,8.19,1.97),(-1.025,8.368,2.098),(-.91,8.455,2.163),
        (-.78,8.484,2.19),(-.583,8.484,2.19),(-.45,8.455,2.163),
        (-.348,8.355,2.09),(-.3,8.267,1.96),(.237,8.225,1.96)]
    rings = []
    for x,y,z in sections:
        rings.append([(x,b,c) for b,c in [(8.616,1.468),(8.616,z-.069),(y+.055,z),
            (y,z-.009),(y-.015,z-.044),(y+.074,1.75),(y+.153,1.495)]])
    loft(g,'Dashboard','Dash',rings)
    box(g,'Footwell','Grip',(-.49,8.518,1.477),(1.428,.226,.522),.045)
    box(g,'CentreStack','Dash',(-.071,8.336,1.664),(.573,.249,.46),.036)
    box(g,'DriverLedge','Dash',(-1.078,8.146,1.729),(.24,.545,.309),.023)
    for x in [-.76,-.596]:
        part = box(g,'Pedal','Grip',(x,8.334,1.348),(.09,.052,.134),.011)
        part.rotation_euler.x = -.55
    box(g,'Cluster','Seal',(-.68,8.476,2.043),(.509,.041,.197),.018)
    dials = group("ClusterFaces",g,(0,-.071,.009))
    for x in (-.826,-.534):
        instrument(dials,x,2.047)
    box(g,'LCD','Ink',(-.68,8.452,2.049),(.112,.014,.101),.006)
    label(g,'Trip','Readout','TILP',(-.68,8.444,2.071),.075,.021,(0,-1,0))
    for j in range(3):
        box(g,'GaugeLine','Readout',(-.68,8.442,2.037-j*.012),(.053-j*.009,.002,.004))
    for j in range(7):
        box(g,'Indicator',['Amber','Readout','Red'][j%3],(-.75+j*.023,8.435,2.131),(.012,.018,.008))
    for x,y in [(-1.045,8.319),(-.372,8.316)]:
        box(g,'Register','Ink',(x,y,1.995),(.094,.059,.074),.009)
        for j in range(4):
            box(g,'AirBlade','Charcoal',(x,y-.031,1.972+.016*j),(.08,.011,.006))
    switches(g,-.123,8.19,1.835,5)
    switches(g,.102,8.185,1.695,3)
    switches(g,-1.074,8.125,1.883,4)
    for i in range(3):
        rod(g,'HVAC','Seal',(-.226+.07*i,8.231,1.712),(-.226+.07*i,8.178,1.712),.029,12)
        rod(g,'HVACFace','Steel',(-.226+.07*i,8.177,1.712),(-.226+.07*i,8.171,1.712),.02,12)
    rod(g,'Gearstick','Grip',(-.327,8.281,1.642),(-.334,8.158,1.879),.019)
    box(g,'Knob','Seal',(-.334,8.155,1.881),(.056,.076,.084),.024)
    wheel(g)
    # Driver's seat, pedestal and armrests.
    box(g,'Pedestal','Seal',(-.68,7.815,1.407),(.44,.409,.384),.032)
    box(g,'Cushion','DriverCloth',(-.68,7.839,1.602),(.493,.496,.13),.04)
    box(g,'Backrest','DriverCloth',(-.68,7.553,1.977),(.49,.135,.817),.051).rotation_euler.x=.11
    for s in (-1,1):
        box(g,'Armrest','Grip',(-.68+s*.286,7.74,1.823),(.062,.36,.069),.02)

def fittings(g):
    # Door monitor is a separate surface for the live Godot viewport.
    screen = group('LeftMonitor',g,(-1.038,8.448,2.346))
    screen.rotation_euler.z = .56
    rod(g,'MonitorPost','Seal',(-1.19,8.456,2.517),(-1.038,8.467,2.36),.022)
    box(screen,'ScreenCase','Grip',(0,0,0),(.235,.035,.149),.009)
    box(screen,'CameraFeed','Monitor',(0,-.019,0),(.208,.004,.117))
    box(screen,'Power','Readout',(-.085,-.019,-.066),(.023,.003,.003))
    box(g,'UpperLocker','Liner',(-.359,8.352,2.845),(1.56,.48,.225),.056)
    box(g,'Visor','Skirt',(-.666,8.371,2.696),(.635,.173,.046),.014).rotation_euler.x = -.13
    box(g,'CabMirror','Seal',(-.116,8.436,2.707),(.312,.044,.102),.013)
    box(g,'MirrorPane','Mirror',(-.116,8.411,2.707),(.289,.008,.087))
    box(g,'CabDivider','Dash',(-.736,7.256,1.548),(.912,.073,.669),.022)
    pane(g,'Partition','Clear',[(-1.175,7.25,1.88),(-.275,7.25,1.88),(-.275,7.25,2.714),(-1.175,7.25,2.714)])
    pane(g,'CabGate','Clear',[(-.275,7.248,1.473),(-.275,8.027,1.473),(-.275,8.027,2.49),(-.275,7.248,2.49)])
    for x in (-1.171,-.275):
        rod(g,'CabPost','Laurel',(x,7.25,1.219),(x,7.25,2.938),.021)
    bars(g,'DividerRail','Laurel',[(-1.17,7.25,2.72),(-.275,7.25,2.72),(-.275,7.25,2.49),
        (-.275,8.028,2.49),(-.275,8.028,1.476),(-.275,7.25,1.476)],.018)
    rod(g,'CabCrossbar','Laurel',(-.275,7.25,1.772),(-.275,8.028,1.772),.019)
    box(g,'EmergencyHammer','Red',(-.26,8.033,2.299),(.034,.032,.136),.005)
    box(g,'RescueHead','Red',(-.26,8.033,2.377),(.047,.088,.034),.006)

def build(root):
    g = group('Cockpit',root)
    console(g)
    fittings(g)
    almex.build(g)
