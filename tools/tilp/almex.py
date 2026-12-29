"""ALMEX fare console, with a fixed sample display from the cab reference."""
from geo import *


def _display(g):
    # All display pieces share the tilted face frame. Negative Y faces the driver.
    def tile(name, material, x, z, width, height, depth, cut=.001):
        slab(g, 'Almex'+name, material, rect(x,z,width,height,cut),
             -depth, -depth+.0007, axis=1)

    def line(name, text, x, z, width, height, depth):
        label(g,'Almex'+name,'Lit',text,(x,-depth,z),width,height,(0,-1,0))

    # Black surround and pale LCD with two green work areas and status strip.
    tile('Bezel','Ink',0,.014,.327,.198,.001,.010)
    tile('LCD','Porcelain',0,.010,.257,.153,.002,.003)
    tile('Header','Laurel',0,.074,.252,.021,.003)
    tile('Selector','Laurel',-.062,.026,.128,.062,.003)
    tile('Ticket','Laurel',-.062,-.023,.128,.031,.003)
    tile('Sale','Laurel',.066,.009,.120,.096,.003)
    tile('Current','Porcelain',-.066,.041,.108,.015,.004)
    tile('Origin','Blue',-.112,.041,.011,.011,.005)
    tile('Stop','Steel',-.066,.041,.065,.003,.005,0)
    for i,w in enumerate((.072,.043)):
        tile('Detail','Liner',-.108+w*.5,.020-i*.009,w,.003,.004,0)
    for i,w in enumerate((.063,.044,.058)):
        tile('FareDetail','Liner',.014+w*.5,.044-i*.011,w,.003,.004,0)
    for i,m in enumerate(('Steel','Laurel','Laurel','Blue','Laurel')):
        tile('SoftKey',m,(i-2)*.051,-.052,.046,.017,.003)
    for i in range(3):
        h = .004+i*.003
        tile('Signal','Lit',.094+i*.007,.068+h*.5,.004,h,.004,0)
    line('Brand','ALMEX',.091,.100,.071,.012,.0017)
    line('Operator','TILP',-.098,.074,.041,.012,.0042)
    line('Amount','2,60 EUR',.066,-.017,.096,.017,.0042)
    # Low-profile physical keys below the bezel.
    for x,indicator in ((-.102,'Red'),(.102,'Laurel')):
        tile('KeyWell','Rubber',x,-.102,.058,.027,.0015,.004)
        slab(g,'AlmexKey','Charcoal',rect(x,-.102,.052,.022,.003),
             -.006,-.0017,axis=1,bevel=.0007)
        tile('KeyLight',indicator,x,-.101,.023,.004,.0069,0)


def build(root):
    # Origin at the mounting plate. Width and depth in the swivel frame.
    g = group('ALMEX',root,(-.135,8.390,1.960))
    g.rotation_euler.z = radians(-27)
    box(g,'AlmexFoot','Rubber',(0,0,.006),(.306,.180,.012),.003)
    box(g,'AlmexMount','Charcoal',(0,.003,.020),(.277,.149,.019),.004)
    for x in (-.109,.109):
        box(g,'AlmexSupport','Steel',(x,.004,.031),(.032,.122,.021),.003)

    tilt = radians(20)
    def front(z):
        return (-.060+sin(tilt)*z,.161+cos(tilt)*z)

    outline = [front(-.120),(-.090,.040),(.083,.040),(.110,.066),
               (.110,.252),(.088,.281),(.071,.287),(-.007,.287),front(.120)]
    slab(g,'AlmexHousing','Charcoal',outline,-.1725,.1705,bevel=.004)
    face = group('AlmexDisplay',g,(0,-.060,.161))
    face.rotation_euler.x = -tilt
    _display(face)

    # Scanner lid and transverse ticket outlet.
    slab(g,'AlmexLid','Seal',rect(0,.033,.286,.069,.009),.2865,.292,axis=2)
    slab(g,'AlmexReader','Steel',rect(-.033,.033,.157,.052,.004),.2915,.294,axis=2)
    box(g,'AlmexSlot','Ink',(.094,.032,.293),(.065,.009,.0025))
    # Small service insert on the outboard side.
    slab(g,'AlmexInsert','Seal',rect(.049,.135,.071,.103,.007),.170,.1715)
    rod(g,'AlmexStatus','Laurel',(.1713,.047,.149),(.1725,.047,.149),.009,10)
    return g
