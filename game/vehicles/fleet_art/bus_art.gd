extends RefCounted
const Art = preload("res://game/vehicles/fleet_art/fleet_wheel_art.gd").Bodywork
const GREEN := Color("#287c36")
const INK := Color("#14773c")
const WHITE := Color("#f7f7f5")
const BLACK := Color("#171a21")
const BLUE := Color("#1b2c40")
const SILVER := Color("#deddd5")
const F := Vector3.FORWARD
const B := Vector3.BACK
var a: Art

func build(parent: Node3D) -> void:
	a = Art.new(parent)
	var bottom := a.section(0.35,1.19,-2.16,2.14,-2.092,2.044,0.218)
	var belt := a.section(1.47,1.19,-2.19,2.188,-2.092,2.044,0.218)
	var header := a.section(3.061,1.147,-2.026,2.113,-1.936,1.988,0.205)
	var crown := a.section(3.206,1.073,-1.976,2.048,-1.854,1.912,0.176)
	var roof := a.section(3.245,0.965,-1.856,1.937,-1.761,1.846,0.124)
	a.join(bottom,belt,WHITE,true)
	a.join(belt,header,GREEN)
	a.join(header,crown,GREEN)
	a.join(crown,roof,Color("#389c42"))
	a.body.face(roof,GREEN,Vector3.UP)
	a.trim.bevel_box(Vector3(0,0.395,0),Vector3(1.618,0.162,4.217),0.041,BLACK)
	for s: float in [-1.0,1.0]:
		a.arches(s,1.19,-2.092,2.044,0.35,1.47,[-1.05,0.95],0.60,0.049,0.072,0.395,WHITE,Color("#ece9df"))
		_side(s)
		_mirror(s)
	_front()
	_rear()
	_climate()
	a.finish()

func _climate() -> void:
	a.trim.bevel_box(Vector3(0,3.257,0.145),Vector3(1.424,0.052,1.423),0.02,BLACK)
	a.body.bevel_box(Vector3(0,3.323,0.145),Vector3(1.532,0.154,1.526),0.069,WHITE)
	for s: float in [-1.0,1.0]:
		for i: int in range(7):
			a.trim.box(Vector3(s*0.762,3.324,0.121+i*0.075),Vector3(0.011,0.035,0.041),Color("#848a8c"))
		a.body.box(Vector3(s*0.573,3.398,0.14),Vector3(0.013,0.004,1.36),SILVER)
	a.body.box(Vector3(0,3.398,-0.05),Vector3(1.381,0.004,0.011),SILVER)

func _side(s: float) -> void:
	var n := Vector3.RIGHT*s
	var slope := -s*0.027
	a.patch(a.trim,n,s*1.193,[-2.028,1.749,1.894,1.749,1.842,2.933,1.786,2.996,-1.836,2.996,-1.916,2.924],BLACK,slope,1.47)
	var divisions := [-1.91,-1.417,-0.479,0.316,1.032,1.858]
	for i: int in range(5):
		var l: float = divisions[i]+0.032
		var r: float = divisions[i+1]-0.03
		var shift := 0.091 if i==0 else 0.0
		a.patch(a.glass,n,s*1.199,[l,1.783,r,1.783,r,2.954,l+shift,2.954],BLUE.lightened(0.016*(i%2)),slope,1.47)
		a.patch(a.glass,n,s*1.202,[l+shift,2.94,r,2.94,r,2.81,l+shift,2.865],Color("#263b50"),slope,1.47)
		if i in [1,3,4]:
			a.patch(a.glass,n,s*1.204,[l+0.016,1.798,l+0.193,1.798,r-0.058,2.772,r-0.238,2.79],Color("#22344a"),slope,1.47)
	# White belt and the green sweep on the engine compartment.
	a.patch(a.body,n,1.197*s,[-2.021,1.466,2.035,1.466,2.012,1.746,-1.986,1.746],WHITE,slope,1.47)
	a.patch(a.body,n,1.198*s,[1.181,1.741,2.014,1.741,2.036,1.536,1.652,1.593,1.082,1.487],GREEN,slope,1.47)
	a.patch(a.body,n,1.195*s,[1.464,1.433,1.821,1.496,2.036,1.48,2.036,0.793,1.901,1.123],GREEN)
	for z: float in [-0.314,0.215,1.733]:
		a.line(a.trim,a.plane(n,s*1.192,[z,0.375,z,1.462]),0.005,Color("#928f86"))
	for z: float in [-0.231,1.914]:
		a.metal.box(Vector3(1.194*s,0.664,z),Vector3(0.012,0.072,0.132),SILVER)
		a.lamps.box(Vector3(1.203*s,0.664,z),Vector3(0.011,0.045,0.104),Color("#ec7717"))
	a.line(a.trim,a.plane(n,s*1.196,[-0.318,1.392,1.974,1.392]),0.005,Color("#b2aca3"))
	_brand(n,Vector3(1.206*s,1.574,-0.562),1.0)
	if s > 0:
		_door(s)
	else:
		a.patch(a.glass,n,-1.201,[-1.983,1.42,-1.493,1.42,-1.493,1.828,-1.951,1.828],BLUE,slope,1.47)
		for j: int in range(5):
			a.trim.box(Vector3(-1.194,0.75+j*0.069,1.842),Vector3(0.009,0.027,0.3),BLACK)

func _door(s: float) -> void:
	var n := Vector3.RIGHT*s
	# Forward leaf steps in around the front tyre. The second door ends
	# above the rear wheel, with its shut lines continuing down the skirt.
	a.patch(a.trim,n,1.199,[-2.072,0.443,-1.784,0.443,-1.784,0.88,-1.669,1.113,-1.443,1.297,-1.443,1.78,-2.016,1.78],BLACK)
	a.patch(a.trim,n,1.2,[-2.025,1.48,-1.443,1.48,-1.443,2.59,-1.957,2.59],BLACK,-0.027,1.48)
	a.patch(a.glass,n,1.207,[-1.985,1.379,-1.501,1.379,-1.501,2.515,-1.897,2.515],Color("#344d63"),-0.027,1.48)
	a.patch(a.glass,n,1.205,[-2.018,0.538,-1.838,0.538,-1.835,0.939,-1.685,1.239,-1.995,1.239],Color("#263f58"))
	a.line(a.trim,a.plane(n,1.211,[-1.779,1.391,-1.724,2.521],-0.027,1.48),0.012,BLACK)
	a.patch(a.trim,n,1.202,[0.325,1.463,1.024,1.463,1.024,2.59,0.325,2.59],BLACK,-0.027,1.47)
	a.patch(a.glass,n,1.207,[0.39,1.784,0.959,1.784,0.959,2.517,0.39,2.517],BLUE,-0.027,1.47)
	a.patch(a.body,n,1.21,[0.34,1.466,1.012,1.466,1.012,1.744,0.34,1.744],WHITE,-0.027,1.47)
	a.line(a.trim,a.plane(n,1.196,[0.327,1.022,0.327,1.468]),0.006,BLACK)
	var p := Vector3(1.216,1.309,-1.619)
	a.trim.rod(p,p+n*0.011,0.089,Color("#086fae"),16)
	p.x += 0.014
	a.hoop(a.body,p+Vector3(0,-0.019,0.012),B*0.036,Vector3.UP*0.036,0.005,WHITE)
	a.body.rod(p+Vector3(0,0.05,0.022),p+Vector3(0.005,0.05,0.022),0.012,WHITE,8)
	a.line(a.body,[p+Vector3(0,0.036,0.021),p+Vector3(0,0,0.012),p+Vector3(0,0,-0.029),p+Vector3(0,-0.04,-0.052)],0.006,WHITE)

func _brand(n: Vector3, p: Vector3, factor: float) -> void:
	var u := Vector3.UP.cross(n)*factor
	var v := Vector3.UP*factor
	a.label("TRANSPORTES",p+v*0.068,n,0.925*factor,0.134*factor,INK)
	a.label("CABILDO DE LA PALMA",p-v*0.063,n,0.929*factor,0.083*factor,INK)
	var tip := p-u*0.637
	a.line(a.body,[tip-u*0.121+v*0.128,tip+u*0.113+v*0.128,tip-v*0.146],0.021*factor,INK)
	a.body.tri(tip-u*0.086+v*0.069,tip+u*0.046+v*0.069,tip-v*0.067,INK,n)
	for q: Vector3 in [tip-u*0.121+v*0.128,tip-v*0.146]:
		a.body.rod(q,q+n*0.008,0.031*factor,INK,8)
	var palm := p+u*0.611
	a.line(a.body,[palm-u*0.082+v*0.069,palm-u*0.082-v*0.096,palm-v*0.139,palm+u*0.082-v*0.096,palm+u*0.082+v*0.069],0.011*factor,INK)
	a.body.rod(palm-v*0.066,palm+v*0.147,0.012*factor,INK)
	for k: int in [-1,1]:
		a.line(a.body,[palm+v*0.048,palm+v*0.121+u*0.048*k,palm+v*0.091+u*0.095*k],0.011*factor,INK)
	a.body.rod(palm-u*0.058-v*0.062,palm+u*0.058-v*0.062,0.009*factor,INK)

func _mirror(s: float) -> void:
	a.line(a.trim,[Vector3(1.096*s,2.706,-1.972),Vector3(1.338*s,2.723,-2.021),Vector3(1.389*s,2.654,-2.065),Vector3(1.389*s,2.394,-2.069)],0.056,BLACK)
	var m := Vector3(1.385*s,2.318,-2.083)
	a.trim.bevel_box(m,Vector3(0.249,0.611,0.182),0.058,BLACK)
	a.body.bevel_box(m+F*0.047,Vector3(0.253,0.594,0.142),0.044,Color("#fff2db"))
	a.glass.bevel_box(m+B*0.095,Vector3(0.199,0.535,0.024),0.01,Color("#93afbe"))

func _front() -> void:
	a.patch(a.body,F,-2.208,[-1.001,1.469,-1.001,0.986,-0.632,0.782,0,0.707,0.632,0.782,1.001,0.986,1.001,1.469],GREEN)
	a.patch(a.trim,F,-2.209,[-0.994,1.431,0.994,1.431,0.951,2.978,0.85,3.019,-0.85,3.019,-0.951,2.978],BLACK,0.102,1.431)
	# Five bowed panes share a single continuous gasket.
	var xs := [-1.122,-0.933,-0.592,0.592,0.933,1.122]
	var zs := [-2.149,-2.214,-2.242,-2.242,-2.214,-2.149]
	for i: int in range(5):
		var p := Vector3(xs[i],1.45,zs[i])
		var q := Vector3(xs[i+1],1.45,zs[i+1])
		var u := Vector3(0,1.157,0.123)
		var top_p := p+u-Vector3.RIGHT*p.x*0.042
		var top_q := q+u-Vector3.RIGHT*q.x*0.042
		a.glass.quad(p,q,top_q,top_p,Color("#29425a").lightened(0.018*absi(i-2)),F)
		a.glass.quad(p.lerp(top_p,0.77)+F*0.003,q.lerp(top_q,0.77)+F*0.003,top_q+F*0.003,top_p+F*0.003,Color("#385771"),F)
		a.trim.rod(p+B*0.014,q+B*0.014,0.021,BLACK)
		a.trim.rod(top_p,top_q,0.021,BLACK)
		if i==0:
			a.trim.rod(p,top_p,0.025,BLACK)
		if i==4:
			a.trim.rod(q,top_q,0.025,BLACK)
	a.patch(a.trim,F,-2.111,[-0.843,2.622,0.843,2.622,0.843,2.991,-0.843,2.991],Color("#0c0d0f"),0.102,2.622)
	var n := Vector3(0,0.102,-1)
	a.label("500 AEROPUERTO",Vector3(0,2.853,-2.096),n,1.381,0.147,Color("#fff6e2"))
	a.label("POR LOS CANCAJOS",Vector3(0,2.697,-2.112),n,0.909,0.071,WHITE)
	a.body.bevel_box(Vector3(0,0.528,-2.155),Vector3(2.186,0.343,0.151),0.065,WHITE)
	a.patch(a.body,F,-2.235,[-0.347,0.372,0.347,0.372,0.274,0.586,-0.274,0.586],Color("#dfdfdb"))
	for s: float in [-1,1]:
		var pivot := Vector3(0.871*s,1.343,-2.22)
		a.trim.rod(pivot,Vector3(0.392*s,1.574,-2.235),0.018,BLACK)
		a.line(a.trim,[Vector3(0.914*s,1.52,-2.222),Vector3(0.399*s,1.572,-2.235),Vector3(0.039*s,1.566,-2.236)],0.014,BLACK)
		a.patch(a.metal,F,-2.214,[0.61*s,0.773,0.719*s,1.019,1.118*s,1.079,1.105*s,0.884,0.975*s,0.797],SILVER)
		for j: int in range(2):
			var p := Vector3(s*(0.788+0.171*j),0.897+0.032*j,-2.213)
			a.trim.rod(p,p+F*0.011,0.095,Color("#66574b"),12)
			a.lamps.rod(p+F*0.012,p+F*0.026,0.079,Color("#ffe6af"),12)
			a.lamps.rod(p+F*0.027,p+F*0.03,0.055,Color("#fffdf0"),12)
		a.lamps.rod(Vector3(s*1.063,0.98,-2.215),Vector3(s*1.063,0.98,-2.23),0.035,Color("#ff9629"),8)
		a.metal.rod(Vector3(s*0.852,0.55,-2.226),Vector3(s*0.852,0.55,-2.238),0.063,SILVER,10)
		a.trim.rod(Vector3(s*0.852,0.55,-2.239),Vector3(s*0.852,0.55,-2.241),0.048,Color("#8d9496"),10)
	for j: int in range(2):
		var y := 0.891+0.19*j
		a.line(a.trim,[Vector3(-0.585,y+0.031,-2.211),Vector3(0,y,-2.211),Vector3(0.585,y+0.031,-2.211)],0.011,Color("#0c612f"))
	var hub := Vector3(0,0.948,-2.218)
	a.hoop(a.metal,hub,Vector3.RIGHT*0.161,Vector3.UP*0.147,0.014,SILVER)
	for v: Vector3 in [Vector3(0,0.142,0),Vector3(0.147,-0.071,0),Vector3(-0.147,-0.071,0)]:
		a.metal.tube([hub,hub+v],[0.031,0.008],SILVER,5)
	a.metal.rod(hub+Vector3(-0.204,-0.078,-0.007),hub+Vector3(0.204,-0.078,-0.007),0.013,SILVER)

func _rear() -> void:
	a.patch(a.body,B,2.197,[-0.999,1.376,0.999,1.376,0.999,1.486,-0.999,1.486],GREEN)
	a.patch(a.trim,B,2.199,[-0.926,1.781,-0.776,1.659,0.776,1.659,0.926,1.781,0.916,2.538,-0.916,2.538],BLACK,-0.047,1.47)
	a.patch(a.glass,B,2.204,[-0.869,1.804,-0.738,1.707,0.738,1.707,0.869,1.804,0.863,2.483,-0.863,2.483],BLUE,-0.047,1.47)
	a.line(a.trim,[Vector3(-0.087,1.603,2.218),Vector3(0.238,1.798,2.212),Vector3(0.711,1.786,2.212)],0.017,BLACK)
	a.body.bevel_box(Vector3(0,0.951,2.18),Vector3(1.71,0.836,0.086),0.041,WHITE)
	for i: int in range(3):
		var y := 1.271+i*0.078
		var w := 0.636+0.028*i
		a.patch(a.trim,B,2.228,[-w,y,w,y,w+0.039,y+0.038,-w-0.039,y+0.038],BLACK)
	_brand(B,Vector3(0,0.952,2.234),0.959)
	a.metal.bevel_box(Vector3(0,0.644,2.229),Vector3(0.286,0.065,0.028),0.01,SILVER)
	for s: float in [-1,1]:
		for i: int in range(3):
			var y := 2.612+i*0.092
			a.patch(a.trim,B,2.199,[s*0.323,y,s*0.819,y-0.039,s*0.819,y+0.012,s*0.329,y+0.05],BLACK,-0.047,1.47)
		a.patch(a.trim,B,2.198,[s*0.852,0.587,s*0.865,1.238,s*1.086,1.084,s*1.071,0.638],BLACK)
		a.patch(a.lamps,B,2.203,[s*0.873,0.61,s*0.884,1.214,s*1.068,1.072,s*1.051,0.659],Color("#be161b"))
		for j: int in range(5):
			a.lamps.box(Vector3(s*0.981,0.806+j*0.058,2.209),Vector3(0.118,0.019,0.011),Color("#fb3b20"))
		a.lamps.box(Vector3(s*0.968,0.727,2.209),Vector3(0.126,0.057,0.012),WHITE)
		a.lamps.bevel_box(Vector3(s*1.142,0.932,2.06),Vector3(0.107,0.448,0.126),0.034,Color("#c6201c"))
	a.body.bevel_box(Vector3(0,0.464,2.159),Vector3(2.197,0.227,0.15),0.047,WHITE)
	a.trim.box(Vector3(0,0.464,2.236),Vector3(0.487,0.192,0.009),INK)
	a.body.box(Vector3(0,0.464,2.242),Vector3(0.453,0.15,0.005),WHITE)
	a.label("500",Vector3(0,0.464,2.248),B,0.27,0.118,INK)
