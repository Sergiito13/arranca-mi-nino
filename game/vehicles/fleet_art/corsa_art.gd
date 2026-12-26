extends RefCounted
const Art = preload("res://game/vehicles/fleet_art/fleet_wheel_art.gd").Bodywork
const YELLOW := Color("#eabc06")
const GOLD := Color("#d8a111")
const DARK := Color("#14161a")
const BLACK := Color("#101115")
const GLASS := Color("#293039")
const SILVER := Color("#d2d7dc")
const LED := Color("#effaff")
const AMBER := Color("#ed7617")
const SEAM := Color("#926b15")
const F := Vector3.FORWARD
const B := Vector3.BACK
var a: Art

func build(parent: Node3D) -> void:
	a = Art.new(parent)
	var low := a.section(0.221,0.856,-1.496,1.486,-1.372,1.372,0.198)
	var mid := a.section(0.823,0.856,-1.492,1.482,-1.372,1.372,0.198)
	var belt := a.section(0.955,0.822,-1.412,1.431,-1.283,1.322,0.183)
	a.join(low,mid,YELLOW,true)
	a.join(mid,belt,YELLOW)
	a.trim.bevel_box(Vector3(0,0.229,0),Vector3(1.195,0.077,2.911),0.028,DARK)
	for s: float in [-1,1]:
		a.arches(s,0.856,-1.372,1.372,0.221,0.823,[-0.93,0.93],0.36,0.028,0.042,0.276,YELLOW,Color("#f7c20d"))
		_side(s)
		_mirror(s)
	_greenhouse()
	_front()
	_rear()
	a.finish()

func _greenhouse() -> void:
	# Two longitudinal creases turn the bonnet into the black A posts.
	var rows := [
		[-1.412,0.955,0.639,0.955,0.639],[-1.283,0.999,0.631,0.955,0.822],
		[-0.712,1.083,0.621,0.971,0.812],[-0.631,1.098,0.628,0.977,0.808],
		[-0.172,1.477,0.549,1.413,0.667],[-0.039,1.527,0.532,1.477,0.643],
		[0.252,1.55,0.529,1.498,0.635],[0.751,1.528,0.518,1.469,0.641],
		[0.979,1.469,0.524,1.409,0.66],[1.317,1.092,0.611,1.056,0.774],
		[1.431,0.955,0.639,0.955,0.639]]
	for s: float in [-1,1]:
		var last := PackedVector3Array()
		for i: int in range(rows.size()):
			var r: Array = rows[i]
			var p := PackedVector3Array([Vector3(0,r[1],r[0]),Vector3(s*r[2],r[1]-0.013,r[0]),Vector3(s*r[4],r[3],r[0])])
			if i in [0,10]:
				p[1].y = r[1]
			if i>0:
				var skin := a.body
				var tint := YELLOW
				if i in [4,9]:
					skin = a.glass
					tint = GLASS
				elif i in [3,5,6,7,8]:
					tint = DARK
				skin.quad(last[0],last[1],p[1],p[0],tint,Vector3.UP)
				a.body.quad(last[1],last[2],p[2],p[1],BLACK if i in [3,4,5,6,7,8,9] else YELLOW,Vector3.UP)
				if i in [4,9]:
					a.trim.rod(last[1],p[1],0.012,BLACK)
				if i in [1,2]:
					a.body.rod(last[1],p[1],0.008,Color("#ffe659"))
			last = p
		a.body.tri(Vector3(0.639*s,0.955,-1.412),Vector3(0.76344*s,0.955,-1.37201),Vector3(0.822*s,0.955,-1.283),YELLOW,Vector3.UP)
		a.body.tri(Vector3(0.639*s,0.955,1.431),Vector3(0.76344*s,0.955,1.39721),Vector3(0.822*s,0.955,1.322),YELLOW,Vector3.UP)
		a.body.tri(Vector3(0.822*s,0.955,-1.283),Vector3(0.812*s,0.971,-0.712),Vector3(0.822*s,0.955,-0.712),YELLOW,Vector3.RIGHT*s)
		a.trim.rod(Vector3(s*0.584,1.098,-0.624),Vector3(s*0.062,1.113,-0.603),0.008,DARK)
		a.trim.rod(Vector3(0,1.476,-0.171),Vector3(s*0.546,1.464,-0.171),0.01,BLACK)
		a.trim.rod(Vector3(s*0.446,1.127,1.295),Vector3(-0.02,1.144,1.284),0.009,BLACK)
	# Roof spoiler and inset central stop lamp.
	a.body.bevel_box(Vector3(0,1.452,1.009),Vector3(1.295,0.069,0.233),0.03,DARK)
	a.lamps.box(Vector3(0,1.451,1.127),Vector3(0.391,0.021,0.009),Color("#c3201c"))

func _side(s: float) -> void:
	var n := Vector3.RIGHT*s
	var pitch := -0.355*s
	# The black window surround sits between folded yellow shoulders.
	var edge := PackedVector3Array([Vector3(0.822*s,0.955,-0.712),Vector3(0.812*s,0.971,-0.712),
		Vector3(0.808*s,0.977,-0.631),Vector3(0.667*s,1.413,-0.172),Vector3(0.643*s,1.477,-0.039),
		Vector3(0.635*s,1.498,0.252),Vector3(0.641*s,1.469,0.751),Vector3(0.66*s,1.409,0.979),
		Vector3(0.774*s,1.056,1.317),Vector3(0.639*s,0.955,1.431),Vector3(0.822*s,0.955,1.322)])
	a.body.polygon(edge,n,YELLOW)
	# Return from the outer window plane to the roof rail.
	var outline := [-0.633,0.969,-0.187,1.396,-0.039,1.473,0.249,1.493,0.727,1.463,0.929,1.414,0.865,1.369,0.79,1.354,0.856,1.121,0.629,1.034]
	a.patch(a.trim,n,0.839*s,outline,BLACK,pitch,0.955)
	a.patch(a.glass,n,0.844*s,[-0.527,1.005,-0.154,1.365,-0.021,1.427,0.233,1.445,0.182,1.039],Color("#35404a"),pitch,0.955)
	a.patch(a.glass,n,0.844*s,[0.327,1.05,0.356,1.443,0.658,1.418,0.718,1.122,0.596,1.072],GLASS,pitch,0.955)
	a.patch(a.glass,n,0.844*s,[0.748,1.145,0.704,1.402,0.817,1.149],Color("#46505a"),pitch,0.955)
	a.patch(a.glass,n,0.847*s,[-0.365,1.197,-0.144,1.36,-0.022,1.415,0.133,1.43,-0.063,1.355],Color("#485460"),pitch,0.955)
	a.line(a.metal,a.plane(n,0.843*s,[-0.624,0.971,0.605,1.038,0.853,1.123],pitch,0.955),0.007,Color("#817a58"))
	# Crease, door shut lines, handles and the rising rear sill.
	a.patch(a.body,n,0.859*s,[-0.943,0.812,0.831,0.819,0.441,0.782,-0.613,0.771],GOLD)
	a.line(a.trim,a.plane(n,s*0.858,[-0.476,0.821,-0.449,0.652,-0.396,0.328,-0.329,0.304,0.267,0.304,0.373,0.346,0.519,0.704,0.597,0.823]),0.0044,SEAM)
	a.line(a.trim,a.plane(n,s*0.858,[0.203,0.304,0.24,0.819]),0.004,SEAM)
	for z: float in [-0.476,0.24,0.597]:
		a.line(a.trim,a.plane(n,s*0.858,[z,0.823,z+0.013,0.955],-0.257*s,0.823),0.004,SEAM)
	for z: float in [0.087,0.498]:
		var y := 0.864 if z<0.2 else 0.901
		var x := 0.857-(y-0.823)*0.257
		a.trim.bevel_box(Vector3(x*s,y,z),Vector3(0.018,0.049,0.181),0.008,SEAM)
		a.body.bevel_box(Vector3((x+0.01)*s,y+0.006,z),Vector3(0.018,0.033,0.166),0.008,YELLOW)
	a.body.bevel_box(Vector3(0.785*s,0.262,0),Vector3(0.155,0.083,0.991),0.026,GOLD)
	a.trim.box(Vector3(0.784*s,0.213,0),Vector3(0.147,0.023,1.005),DARK)
	if s<0:
		a.line(a.trim,a.plane(n,-0.86,[0.823,0.824,0.882,0.932,1.012,0.932,1.064,0.884,1.051,0.824,0.823,0.824],0.257,0.823),0.004,SEAM)
	_islands(s)

func _islands(s: float) -> void:
	var n := Vector3.RIGHT*s
	var u := Vector3.UP.cross(n)
	var p := Vector3(s*0.861,0.477,-0.023)
	var blue := Color("#057795")
	a.label("Islas",p-u*0.025+Vector3.UP*0.054,n,0.234,0.096,blue)
	a.label("Canarias",p-u*0.102-Vector3.UP*0.054,n,0.391,0.095,blue)
	var center := p+u*0.211
	for i: int in range(8):
		var angle := TAU*i/8
		var ray := u*cos(angle)+Vector3.UP*sin(angle)
		var crosswise := n.cross(ray)*0.019
		a.body.quad(center+ray*0.012,center+ray*0.072+crosswise,center+ray*0.109,center+ray*0.072-crosswise,AMBER,n)
	a.body.rod(center,center+n*0.003,0.015,Color("#f19512"),8)

func _mirror(s: float) -> void:
	a.trim.rod(Vector3(0.801*s,1.014,-0.468),Vector3(0.914*s,1.069,-0.469),0.032,BLACK)
	var p := Vector3(0.953*s,1.095,-0.491)
	a.trim.bevel_box(p,Vector3(0.227,0.126,0.157),0.047,DARK)
	a.body.bevel_box(p+Vector3.UP*0.028,Vector3(0.232,0.087,0.16),0.037,Color("#25282e"))
	a.glass.bevel_box(p+B*0.079,Vector3(0.165,0.081,0.012),0.005,Color("#8094a0"))
	a.metal.box(p+F*0.079,Vector3(0.164,0.01,0.006),SILVER)

func _badge(p: Vector3, n: Vector3, r: float) -> void:
	var u := Vector3.RIGHT*r
	var v := Vector3.UP*r
	a.hoop(a.metal,p,u,v,0.008,SILVER)
	a.metal.rod(p-u*1.35,p+u*1.35,0.008,SILVER)
	a.metal.tri(p-u*0.66,p+v*0.64,p+u*0.36,SILVER,n)
	a.metal.tri(p+u*0.66,p-v*0.47,p-u*0.31,SILVER,n)

func _plate(n: Vector3, z: float, y: float) -> void:
	var p := Vector3(0,y,z)
	var u := Vector3.UP.cross(n)
	a.trim.bevel_box(p,Vector3(0.544,0.153,0.023),0.008,DARK)
	a.body.box(p+n*0.013,Vector3(0.527,0.138,0.008),Color("#fffdf4"))
	a.label("CICAR",p+n*0.022+u*0.067+Vector3.UP*0.015,n,0.287,0.075,DARK)
	a.label("Canary Islands",p+n*0.023+u*0.07-Vector3.UP*0.039,n,0.215,0.022,DARK)
	var mark := p-u*0.151+n*0.021
	a.trim.rod(mark+Vector3.UP*0.032,mark+Vector3.UP*0.032+n*0.004,0.017,DARK,8)
	a.line(a.trim,[mark-u*0.075,mark-u*0.012+Vector3.UP*0.009,mark+u*0.062+Vector3.UP*0.043],0.007,DARK)
	a.line(a.trim,[mark+u*0.02+Vector3.UP*0.021,mark-u*0.019-Vector3.UP*0.021,mark+u*0.074-Vector3.UP*0.031],0.008,DARK)

func _front() -> void:
	a.body.bevel_box(Vector3(0,0.367,-1.483),Vector3(1.362,0.319,0.088),0.038,YELLOW)
	a.patch(a.trim,F,-1.533,[-0.648,0.259,-0.51,0.397,-0.409,0.429,0.409,0.429,0.51,0.397,0.648,0.259],BLACK)
	for j: int in range(5):
		a.trim.box(Vector3(0,0.273+0.03*j,-1.536),Vector3(1.184-0.09*j,0.009,0.011),Color("#353638"))
	a.trim.bevel_box(Vector3(0,0.218,-1.515),Vector3(1.401,0.034,0.07),0.015,BLACK)
	a.patch(a.trim,F,-1.502,[-0.477,0.806,-0.388,0.691,-0.286,0.668,0.286,0.668,0.388,0.691,0.477,0.806,0.434,0.834,-0.434,0.834],BLACK)
	for j: int in range(3):
		for i: int in range(-7-j,8+j):
			var x := 0.044*i
			var y := 0.697+0.045*j
			a.trim.tri(Vector3(x-0.019,y,-1.504),Vector3(x,y+0.017,-1.512),Vector3(x+0.019,y,-1.504),Color("#343539"),F)
	a.metal.rod(Vector3(-0.433,0.784,-1.517),Vector3(0.433,0.784,-1.517),0.009,SILVER)
	_badge(Vector3(0,0.758,-1.526),F,0.065)
	for s: float in [-1,1]:
		# Swept optics wrap around the chamfer onto the fender.
		var p := Vector3(0.444*s,0.837,-1.503)
		var q := Vector3(0.79*s,0.916,-1.429)
		var r := Vector3(0.815*s,0.763,-1.456)
		var t := Vector3(0.538*s,0.741,-1.509)
		a.trim.quad(p,q,r,t,BLACK,F)
		a.body.quad(q,r,r+B*0.095,q+B*0.11,YELLOW,Vector3.RIGHT*s)
		a.body.quad(p,q,q+B*0.11,p+B*0.038,YELLOW,Vector3.UP)
		a.body.quad(t,r,r+B*0.095,t+B*0.035,GOLD,Vector3.DOWN)
		a.glass.quad(p.lerp(t,0.17)+F*0.006,q.lerp(r,0.14)+F*0.008,r.lerp(q,0.17)+F*0.011,t.lerp(p,0.17)+F*0.011,Color("#39404b"),F)
		a.line(a.lamps,[t+Vector3(0,0.023,-0.021),r+Vector3(-0.041*s,0.014,-0.035),q+Vector3(-0.021*s,-0.029,-0.026)],0.014,LED)
		a.line(a.lamps,[p+Vector3(0.076*s,0,-0.018),q+Vector3(-0.024*s,-0.022,-0.028)],0.009,LED)
		var bulb := Vector3(0.667*s,0.812,-1.49)
		a.metal.rod(bulb,bulb+F*0.013,0.043,SILVER,10)
		a.glass.rod(bulb+F*0.014,bulb+F*0.016,0.031,Color("#6f8294"),10)
		a.patch(a.trim,F,-1.488,[s*0.67,0.481,s*0.716,0.605,s*0.789,0.492,s*0.764,0.285,s*0.693,0.359],DARK)
		a.lamps.box(Vector3(0.73*s,0.447,-1.493),Vector3(0.049,0.019,0.006),SILVER)
	_plate(F,-1.526,0.518)

func _rear() -> void:
	a.body.bevel_box(Vector3(0,0.409,1.472),Vector3(1.339,0.367,0.104),0.047,YELLOW)
	a.trim.bevel_box(Vector3(0,0.259,1.474),Vector3(1.249,0.143,0.113),0.049,DARK)
	a.lamps.bevel_box(Vector3(0,0.281,1.534),Vector3(0.316,0.031,0.022),0.009,Color("#a61718"))
	a.line(a.trim,a.plane(B,1.49,[-0.574,0.817,-0.522,0.643,-0.432,0.601,0.432,0.601,0.522,0.643,0.574,0.817]),0.006,SEAM)
	a.patch(a.trim,B,1.445,[-0.753,0.97,-0.665,1.115,0.665,1.115,0.753,0.97],BLACK,-0.98,0.97)
	_badge(Vector3(0,0.856,1.491),B,0.062)
	a.label("C O R S A",Vector3(0,0.703,1.5),B,0.371,0.038,DARK)
	_plate(B,1.526,0.433)
	for s: float in [-1,1]:
		a.body.quad(Vector3(0.747*s,0.931,1.49),Vector3(0.824*s,0.834,1.49),Vector3(0.853*s,0.826,1.353),Vector3(0.831*s,0.925,1.313),YELLOW,Vector3.RIGHT*s)
		a.lamps.quad(Vector3(0.824*s,0.834,1.49),Vector3(0.775*s,0.765,1.49),Vector3(0.855*s,0.787,1.36),Vector3(0.853*s,0.826,1.353),Color("#ae111b"),Vector3.RIGHT*s)
		a.patch(a.trim,B,1.49,[s*0.39,0.912,s*0.747,0.931,s*0.824,0.834,s*0.775,0.765,s*0.533,0.779],BLACK)
		a.patch(a.lamps,B,1.496,[s*0.436,0.891,s*0.738,0.909,s*0.803,0.837,s*0.76,0.787,s*0.674,0.795,s*0.662,0.859,s*0.483,0.852],Color("#c61521"))
		a.lamps.box(Vector3(s*0.582,0.821,1.498),Vector3(0.129,0.036,0.008),Color("#c7c1af"))
		a.patch(a.lamps,Vector3.RIGHT*s,0.861*s,[1.073,0.911,1.149,0.936,1.346,0.896,1.369,0.787,1.203,0.822],Color("#a91b25"),-s*0.269,0.823)
		a.patch(a.trim,B,1.475,[s*0.692,0.64,s*0.793,0.511,s*0.776,0.347,s*0.703,0.413],DARK)
		a.lamps.box(Vector3(s*0.747,0.477,1.482),Vector3(0.035,0.121,0.012),Color("#bc1320"))
