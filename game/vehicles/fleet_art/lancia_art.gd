extends RefCounted
const Art = preload("res://game/vehicles/fleet_art/fleet_wheel_art.gd").Bodywork
const Builder = preload("res://game/vehicles/truck_mesh_builder.gd")
const CREAM := Color("#fff9eb")
const RED := Color("#e30613")
const GOLD := Color("#bd8635")
const INK := Color("#16171b")
const STEEL := Color("#c9c4bb")
const BLUE := Color("#113662")
const F := Vector3.FORWARD
const B := Vector3.BACK
var a: Art
var windows := Builder.new()

func build(parent: Node3D) -> void:
	a = Art.new(parent)
	var bottom := a.section(0.337,0.841,-1.521,1.497,-1.501,1.49,0.107)
	var rail := a.section(0.935,0.841,-1.538,1.519,-1.501,1.49,0.107)
	a.join(bottom,rail,CREAM,true)
	a.trim.bevel_box(Vector3(0,0.326,0),Vector3(1.096,0.115,3.012),0.039,INK)
	a.trim.box(Vector3(0,0.924,0.039),Vector3(1.593,0.042,2.822),INK)
	for s: float in [-1,1]:
		a.arches(s,0.841,-1.501,1.49,0.337,0.935,[-0.99,0.99],0.42,0.037,0.04,0.298,CREAM,Color("#fffdf8"))
		_side(s)
		_seat(s)
	_deck()
	_cockpit()
	_front()
	_tail()
	_wing()
	a.finish()
	var pane := MeshInstance3D.new()
	pane.name = "RallyGlass"
	pane.mesh = windows.mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.18
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1,1,1,0.36)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pane.material_override = mat
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pane)

func _side(s: float) -> void:
	var n := Vector3.RIGHT*s
	a.body.box(Vector3(s*0.762,0.368,0),Vector3(0.163,0.108,0.963),Color("#d4c7b9"))
	a.body.box(Vector3(s*0.841,0.901,0),Vector3(0.012,0.018,0.98),GOLD)
	for i: int in range(4):
		a.body.box(Vector3(s*0.844,0.466+0.107*i,0),Vector3(0.005,0.009,0.974),GOLD)
	a.line(a.trim,a.plane(n,s*0.845,[-0.474,0.934,-0.431,0.409,0.316,0.409,0.388,0.937]),0.004,Color("#827363"))
	a.body.box(Vector3(0.847*s,0.669,-0.326),Vector3(0.006,0.469,0.255),CREAM)
	a.label("3",Vector3(s*0.854,0.646,-0.326),n,0.157,0.303,INK)
	a.label("LUCKY STRIKE",Vector3(s*0.854,0.465,-0.326),n,0.232,0.035,INK)
	a.label("RALLY",Vector3(s*0.854,0.858,-0.297),n,0.131,0.036,BLUE)
	for i: int in range(3):
		var pos := Vector3(s*0.852,0.859,-0.423+i*0.021)
		a.body.rod(pos-Vector3.UP*0.018,pos+Vector3(0,0.021,0.019),0.007,BLUE)
	a.label("LUCKY",Vector3(s*0.853,0.779,0.057),n,0.452,0.152,INK)
	a.label("STRIKE",Vector3(s*0.853,0.569,0.057),n,0.452,0.153,INK)
	a.label("SACHS",Vector3(s*0.853,0.468,0.397),n,0.157,0.042,INK)
	var logo := Vector3(0.852*s,0.657,0.401)
	a.hoop(a.trim,logo,B*0.071,Vector3.UP*0.121,0.009,INK)
	a.line(a.trim,[logo+B*0.037+Vector3.UP*0.067,logo+F*0.027+Vector3.UP*0.054,logo+B*0.027-Vector3.UP*0.041,logo+F*0.029-Vector3.UP*0.077],0.015,INK)
	a.trim.box(Vector3(s*0.846,0.915,0.29),Vector3(0.016,0.048,0.116),INK)
	a.metal.box(Vector3(s*0.857,0.913,0.29),Vector3(0.009,0.014,0.091),STEEL)
	for z: float in [-1.477,1.468]:
		a.metal.box(Vector3(0.844*s,0.886,z),Vector3(0.008,0.058,0.03),STEEL)
	var m := Vector3(s*0.907,1.052,-0.493)
	a.trim.rod(Vector3(s*0.754,1.013,-0.462),m,0.028,INK)
	a.trim.bevel_box(m,Vector3(0.169,0.105,0.129),0.032,INK)
	a.glass.bevel_box(m+B*0.065,Vector3(0.118,0.072,0.01),0.004,Color("#8198ab"))

func _seat(s: float) -> void:
	var center := Vector3(s*0.326,1.122,0.214)
	a.trim.bevel_box(center,Vector3(0.458,0.389,0.162),0.061,Color("#ad1020"))
	a.trim.bevel_box(center+Vector3(0,0.197,0.036),Vector3(0.309,0.191,0.155),0.05,RED)
	for k: float in [-1,1]:
		a.trim.bevel_box(center+Vector3(0.186*k,0,-0.084),Vector3(0.112,0.308,0.166),0.047,RED)
		a.trim.bevel_box(center+Vector3(0.081*k,0.133,-0.079),Vector3(0.093,0.059,0.025),0.011,INK)
		a.trim.rod(center+Vector3(k*0.077,0.133,-0.101),center+Vector3(k*0.045,-0.137,-0.145),0.019,Color("#393134"))
	if s<0:
		var wheel := Vector3(-0.334,1.073,-0.342)
		a.hoop(a.trim,wheel,Vector3.RIGHT*0.163,Vector3(0,0.137,-0.085),0.018,INK)
		a.trim.rod(wheel,wheel+Vector3(0,-0.075,-0.19),0.038,INK)
		a.metal.rod(wheel-Vector3.RIGHT*0.147,wheel+Vector3.RIGHT*0.147,0.011,STEEL)

func _deck() -> void:
	# Two red shoulder ribbons run along the rolled tops of all four wings.
	var rows := [[-1.501,0.951],[-1.28,1.016],[-0.758,1.064],[-0.631,1.069],
		[0.593,1.078],[1.149,1.085],[1.49,1.085]]
	for s: float in [-1,1]:
		var last := PackedVector3Array()
		for i: int in range(rows.size()):
			var z: float = rows[i][0]
			var y: float = rows[i][1]
			var p := PackedVector3Array([Vector3(0,y,z),Vector3(0.682*s,y,z),
				Vector3(0.749*s,y-0.007,z),Vector3(0.81*s,y-0.021,z),
				Vector3(0.841*s,0.968 if i>0 else 0.947,z),Vector3(0.841*s,0.935,z)])
			if i>0:
				if i != 4:
					a.body.quad(last[0],last[1],p[1],p[0],CREAM,Vector3.UP)
				for k: int in range(1,5):
					var color := CREAM if k==1 else (GOLD if k==4 else RED)
					a.body.quad(last[k],last[k+1],p[k+1],p[k],color,Vector3.UP+Vector3.RIGHT*s)
			if i==0 or i==6:
				var end := -1.538 if i==0 else 1.519
				var n := F if i==0 else B
				var edge := Vector3(0.734*s,0.935,end)
				a.body.quad(Vector3(0,0.935,end),edge,p[1],p[0],CREAM,n)
				a.body.tri(edge,p[1],p[2],CREAM,n)
				a.body.tri(edge,p[2],p[3],RED,n)
				a.body.tri(edge,p[3],p[4],RED,n)
				a.body.tri(edge,p[4],p[5],GOLD,n)
			last = p
		a.line(a.trim,[Vector3(s*0.451,1.007,-1.312),Vector3(s*0.457,1.064,-0.78)],0.004,Color("#a59a89"))
		a.trim.bevel_box(Vector3(0.297*s,1.065,-0.822),Vector3(0.224,0.021,0.069),0.008,INK)
		a.metal.rod(Vector3(0.573*s,1.024,-1.142),Vector3(0.573*s,1.041,-1.142),0.026,INK,8)
		a.metal.box(Vector3(0.571*s,1.044,-1.142),Vector3(0.062,0.009,0.012),STEEL)
	a.trim.box(Vector3(0,1.065,-0.822),Vector3(0.172,0.016,0.067),INK)
	var up := Vector3(0,1,-0.092).normalized()
	var p := Vector3(0,1.043,-1.083)
	for i: int in range(4):
		var r: float = [0.196,0.183,0.164,0.147][i]
		a.body.rod(p,p+up*0.004,r,[INK,GOLD,CREAM,RED][i],24)
		p += up*0.005
	a.label("LUCKY",p+Vector3(0,0.006,0.039),up,0.198,0.058,CREAM)
	a.label("STRIKE",p-Vector3(0,0.002,0.039),up,0.216,0.058,CREAM)
	a.label("LUCKY STRIKE",Vector3(0,0.997,-1.376),Vector3(0,1,-0.294),0.824,0.084,INK)
	# Recessed engine glass between the buttresses.
	a.trim.bevel_box(Vector3(0,1.09,0.897),Vector3(1.064,0.027,0.511),0.013,INK)
	a.glass.bevel_box(Vector3(0,1.104,0.897),Vector3(0.997,0.014,0.452),0.006,Color("#26303b"))
	for j: int in range(5):
		a.glass.box(Vector3(0,1.113,0.733+j*0.081),Vector3(0.887,0.006,0.016),Color("#313c46"))

func _cockpit() -> void:
	var smoke := Color("#30435a")
	a.trim.bevel_box(Vector3(0,1.016,-0.535),Vector3(1.321,0.135,0.206),0.041,INK)
	var windshield := PackedVector3Array([Vector3(-0.664,1.065,-0.695),Vector3(0.664,1.065,-0.695),
		Vector3(0.534,1.465,-0.129),Vector3(-0.534,1.465,-0.129)])
	windows.face(windshield,smoke,F)
	a.trim.rod(windshield[0],windshield[1],0.017,INK)
	a.trim.rod(windshield[2],windshield[3],0.015,INK)
	a.trim.quad(windshield[0].lerp(windshield[3],0.758)+F*0.006,windshield[1].lerp(windshield[2],0.758)+F*0.006,windshield[2]+F*0.006,windshield[3]+F*0.006,Color("#13223a"),F)
	a.label("BLAUPUNKT",Vector3(0,1.431,-0.207),Vector3(0,1,-0.707),0.828,0.097,CREAM)
	a.trim.rod(Vector3(-0.482,1.069,-0.719),Vector3(-0.061,1.131,-0.62),0.013,INK)
	a.trim.rod(Vector3(-0.364,1.141,-0.609),Vector3(0.271,1.139,-0.61),0.011,INK)
	var roof := a.section(1.465,0.581,-0.129,0.516,-0.061,0.449,0.047)
	var cap := a.section(1.51,0.533,-0.079,0.468,-0.024,0.413,0.058)
	a.join(roof,cap,CREAM)
	a.body.face(cap,CREAM,Vector3.UP)
	a.trim.face(roof,INK,Vector3.DOWN)
	a.body.bevel_box(Vector3(0,1.529,0.131),Vector3(0.31,0.042,0.361),0.019,CREAM)
	a.trim.box(Vector3(0,1.531,-0.053),Vector3(0.229,0.024,0.012),INK)
	a.body.box(Vector3(0,1.533,-0.061),Vector3(0.058,0.026,0.007),RED)
	for s: float in [-1,1]:
		var n := Vector3.RIGHT*s
		var sill := Vector3(0.746*s,1.058,-0.574)
		var rear := Vector3(0.745*s,1.071,0.597)
		var upper := Vector3(0.581*s,1.465,-0.061)
		var lower := Vector3(0.664*s,1.065,-0.695)
		var top := Vector3(0.534*s,1.465,-0.129)
		var corner := Vector3(0.581*s,1.465,0.449)
		a.body.quad(lower,top,upper,sill,CREAM,n+F)
		a.trim.rod(lower,top,0.021,INK)
		a.body.rod(upper,sill,0.025,CREAM,5)
		a.body.quad(lower,sill,Vector3(s*0.682,1.069,-0.631),Vector3(s*0.664,1.069,-0.631),CREAM,Vector3.UP)
		windows.quad(sill,upper,corner,rear,smoke,n)
		a.line(a.trim,[sill,upper,corner,rear,sill],0.015,INK)
		a.body.rod(upper,corner,0.022,CREAM)
		var post := sill.lerp(rear,0.625)
		var head := upper.lerp(corner,0.526)
		a.trim.rod(post,head,0.027,INK)
		a.body.rod(post+n*0.019,head+n*0.019,0.019,CREAM)
		a.trim.rod(sill.lerp(rear,0.134),head.lerp(upper,0.782),0.01,INK)
		a.body.rod(corner,rear,0.033,CREAM)
		a.body.quad(sill,rear,Vector3(0.682*s,1.078,0.593),Vector3(0.682*s,1.069,-0.631),CREAM,Vector3.UP)
		a.body.tri(corner,rear,Vector3(s*0.732,1.079,1.196),CREAM,n)
		a.body.quad(Vector3(0.534*s,1.465,0.516),corner,Vector3(0.732*s,1.079,1.196),Vector3(0.528*s,1.089,1.155),CREAM,Vector3.UP)
		a.glass.quad(corner.lerp(rear,0.15)+n*0.011,corner.lerp(rear,0.859)+n*0.011,
			rear.lerp(Vector3(0.732*s,1.079,1.196),0.44)+Vector3(0.012*s,0.05,0),
			corner.lerp(Vector3(0.732*s,1.079,1.196),0.253)+n*0.016,Color("#37404a"),n)
		a.trim.rod(Vector3(s*0.586,1.431,0.45),Vector3(s*0.73,1.089,1.175),0.008,INK)
		# Interior cross braces behind the headrests.
		a.metal.rod(Vector3(s*0.56,0.966,0.508),Vector3(-s*0.483,1.412,0.44),0.016,STEEL)
	windows.quad(Vector3(-0.687,1.068,0.598),Vector3(0.687,1.068,0.598),Vector3(0.531,1.465,0.516),Vector3(-0.531,1.465,0.516),smoke,B)

func _front() -> void:
	a.body.bevel_box(Vector3(0,0.482,-1.538),Vector3(1.618,0.29,0.099),0.031,CREAM)
	a.trim.box(Vector3(0,0.339,-1.535),Vector3(1.449,0.039,0.084),INK)
	a.patch(a.trim,F,-1.551,[-0.772,0.626,0.772,0.626,0.79,0.857,0.721,0.9,-0.721,0.9,-0.79,0.857],Color("#514d46"))
	for s: float in [-1,1]:
		a.patch(a.body,F,-1.559,[0,0.627,s*0.283,0.627,s*0.383,0.906,0,0.906],CREAM)
		a.patch(a.trim,F,-1.564,[s*0.019,0.653,s*0.261,0.653,s*0.33,0.859,s*0.024,0.859],INK)
		for j: int in range(6):
			var x := 0.045+j*0.04
			a.trim.box(Vector3(s*x,0.756,-1.567),Vector3(0.008,0.191,0.005),Color("#363639"))
		for i: int in range(2):
			var p := Vector3(s*(0.453+i*0.223),0.765,-1.537)
			a.trim.rod(p,p+F*0.027,0.122,INK,16)
			a.metal.rod(p+F*0.024,p+F*0.038,0.113,STEEL,16)
			a.lamps.tube([p+F*0.039,p+F*0.054,p+F*0.059],[0.103,0.076,0.048],Color("#f7e5c4"),16)
			a.lamps.rod(p+F*0.058,p+F*0.062,0.042,Color("#fffdf2"),12)
			for k: int in [-2,-1,1,2]:
				var q := p+Vector3(k*0.028,0,-0.055)
				a.lamps.rod(q-Vector3.UP*0.064,q+Vector3.UP*0.064,0.003,Color("#fffae9"),4)
		a.label("F L I C K",Vector3(s*0.568,0.569,-1.594),F,0.228,0.055,Color("#b01013"))
		a.label("MICHELIN",Vector3(s*0.493,0.385,-1.596),F,0.377,0.054,INK)
		a.trim.box(Vector3(0.551*s,0.484,-1.591),Vector3(0.234,0.083,0.006),INK)
		a.lamps.box(Vector3(0.634*s,0.484,-1.596),Vector3(0.059,0.072,0.006),Color("#f38c16"))
		a.lamps.box(Vector3(0.569*s,0.484,-1.596),Vector3(0.059,0.072,0.006),STEEL)
	a.patch(a.metal,F,-1.573,[-0.06,0.871,0,0.898,0.06,0.871,0.042,0.805,0,0.772,-0.042,0.805],STEEL)
	a.patch(a.trim,F,-1.579,[-0.045,0.862,0,0.883,0.045,0.862,0.032,0.817,0,0.789,-0.032,0.817],BLUE)
	a.line(a.metal,[Vector3(-0.031,0.85,-1.582),Vector3(0,0.82,-1.582),Vector3(0.031,0.85,-1.582)],0.006,CREAM)
	a.patch(a.trim,F,-1.59,[-0.423,0.602,0.423,0.602,0.359,0.438,-0.359,0.438],Color("#aa9880"))
	a.label("F L I C K",Vector3(0,0.52,-1.596),F,0.521,0.111,INK)
	a.body.tri(Vector3(-0.318,0.571,-1.598),Vector3(-0.249,0.565,-1.598),Vector3(-0.274,0.485,-1.598),Color("#f09320"),F)

func _tail() -> void:
	a.body.bevel_box(Vector3(0,0.519,1.52),Vector3(1.634,0.279,0.104),0.032,CREAM)
	a.trim.bevel_box(Vector3(0,0.784,1.524),Vector3(1.492,0.243,0.058),0.021,INK)
	for i: int in range(7):
		a.trim.box(Vector3(0,0.693+0.03*i,1.556),Vector3(1.025,0.009,0.011),Color("#343338"))
	a.trim.box(Vector3(0,0.788,1.564),Vector3(0.018,0.228,0.011),INK)
	a.body.box(Vector3(0,1.014,1.509),Vector3(1.566,0.143,0.048),RED)
	a.body.box(Vector3(0,0.941,1.513),Vector3(1.571,0.024,0.049),GOLD)
	a.body.box(Vector3(0,1.081,1.509),Vector3(1.552,0.023,0.049),CREAM)
	for s: float in [-1,1]:
		a.lamps.bevel_box(Vector3(0.631*s,0.785,1.559),Vector3(0.211,0.192,0.043),0.017,Color("#b61019"))
		a.lamps.box(Vector3(0.697*s,0.785,1.582),Vector3(0.051,0.154,0.009),Color("#ef5323"))
		for j: int in range(4):
			a.lamps.box(Vector3(0.598*s,0.733+j*0.033,1.582),Vector3(0.104,0.009,0.009),Color("#dc1e1b"))
		a.trim.box(Vector3(0.784*s,0.42,1.458),Vector3(0.108,0.21,0.132),INK)
		a.metal.rod(Vector3(0.363+s*0.053,0.351,1.397),Vector3(0.363+s*0.053,0.351,1.591),0.047,STEEL,10)
		a.trim.rod(Vector3(0.363+s*0.053,0.351,1.586),Vector3(0.363+s*0.053,0.351,1.595),0.037,INK,10)
	a.label("LUCKY STRIKE",Vector3(-0.49,0.536,1.578),B,0.404,0.055,INK)
	a.trim.box(Vector3(0,0.421,1.569),Vector3(0.315,0.188,0.027),INK)
	a.body.box(Vector3(0,0.421,1.585),Vector3(0.288,0.165,0.014),CREAM)
	a.label("3",Vector3(0,0.421,1.598),B,0.082,0.131,INK)

func _wing() -> void:
	# Sloping top plane and steep rear face, with separate lettering for each view.
	var toe := Vector3(0,1.087,1.112)
	var crest := Vector3(0,1.53,1.481)
	var heel := Vector3(0,1.087,1.547)
	var u := Vector3.RIGHT*0.696
	var v := Vector3.RIGHT*0.76
	var top_normal := Vector3(0,0.369,-0.443).normalized()
	var back_normal := Vector3(0,0.066,0.443).normalized()
	a.body.quad(toe-u,toe+u,crest+v,crest-v,CREAM,top_normal)
	a.body.quad(heel-u,heel+u,crest+v,crest-v,CREAM,back_normal)
	a.body.quad(toe-u,toe+u,heel+u,heel-u,CREAM,Vector3.DOWN)
	for s: float in [-1,1]:
		var inner := toe+u*s
		var point := crest+v*s
		var anchor := heel+u*s
		a.body.tri(inner,point,anchor,CREAM,Vector3.RIGHT*s)
		a.body.rod(inner,point,0.02,CREAM,5)
		a.body.rod(point,anchor,0.019,CREAM,5)
	a.label("LANCIA",(toe+crest)*0.5+top_normal*0.011,top_normal,1.144,0.246,INK)
	a.label("LANCIA",(heel+crest)*0.5+back_normal*0.011,back_normal,1.11,0.211,INK)
