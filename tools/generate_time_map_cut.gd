extends RefCounted
## Bake cuts as closed, grounded solids. A station profile belongs to a run,
## not to a two-station quad, so both adjacent sections share the same vertices.
const Route = preload("res://tools/generate_time_map_route.gd")
const Ground = preload("res://tools/generate_time_map_terrain.gd")
const Meshes = preload("res://tools/generate_time_map_mesh.gd")
const U := Vector3.UP
const BASALT := Color("4a4945")
const BACK_GAP := 6.1
const BLEND_M := 7.0
var route: Route
var dem: Ground
var profiles := {}
var segments := {}
var runs: Array[Vector3i] = [] # x=start station, y=end station, z=side

func prepare(r: Route, terrain: Ground) -> void:
	route = r
	dem = terrain
	profiles.clear()
	segments.clear()
	runs.clear()
	for side: int in [-1, 1]:
		var start := -1
		for i: int in range(r.centres.size()):
			var active := i < r.centres.size()-1 and _eligible(i, side)
			if active and start < 0:
				start = i
			elif not active and start >= 0:
				_build_run(start, i, side)
				start = -1

# Preserve the original observed cut locations, including the two local
# bridge approach notches. Their shape is approximate, not a terrain survey.
func _eligible(i: int, side: int) -> bool:
	var midpoint := (route.stations[i]+route.stations[i+1])*0.5
	var key := Vector2i(i, side)
	if route.entries.has(key) or route.bridge_at(midpoint) >= 0:
		return false
	var note := route.observation(midpoint)
	var tags: Array = note.get("left" if side < 0 else "right", [])
	var photo_notch := (midpoint >= 1251.0 and midpoint <= 1277.0) or (side < 0 and midpoint >= 1951.0 and midpoint < 1965.9)
	if not ("rock_cut" in tags or photo_notch):
		return false
	var ref := 21 if midpoint >= 1251.0 and midpoint <= 1277.0 else 34 if photo_notch else int(note.index)
	var rail := route.rails.has(key) or "metal_guardrail" in tags
	if ref not in [17,19,20,21,34]:
		for j: int in [i,i+1]:
			var p := route.edge(j,side,1.22 if rail else 0.82,-0.34)
			var back := dem.ground(Route.plan(route.edge(j,side,BACK_GAP)),-0.12)
			if back.y-p.y < 1.3:
				return false
	return true

func _rail(i: int, side: int) -> bool:
	var note := route.observation((route.stations[i]+route.stations[i+1])*0.5)
	return route.rails.has(Vector2i(i,side)) or "metal_guardrail" in note.get("left" if side < 0 else "right", [])

func _build_run(start: int, finish: int, side: int) -> void:
	runs.append(Vector3i(start, finish, side))
	var length := route.stations[finish]-route.stations[start]
	for j: int in range(start, finish+1):
		var rail := (j > start and _rail(j-1,side)) or (j < finish and _rail(j,side))
		var span := minf(route.stations[j]-route.stations[start], route.stations[finish]-route.stations[j])
		# Taper all ends into the DEM, including discontinuities at barriers,
		# junctions and bridges; excessively short runs do not become high fins.
		var strength := smoothstep(0.0, BLEND_M, span)
		if length < 2.0*BLEND_M:
			strength = minf(strength, length/(2.0*BLEND_M))
		profiles[Vector2i(j,side)] = _profile(j, side, rail, strength)
		if j < finish:
			segments[Vector2i(j,side)] = Vector2i(start,finish)

func _observed_rise(station: float, side: int) -> float:
	# Gentle local corrections where a 5 m terrain sample smooths out an
	# observed cut. Never impose the old unconditional 6.1 m minimum.
	var pipe := (1.0-smoothstep(20.0,60.0,absf(station-987.2))) * (3.0 if side < 0 else 5.5)
	var notch := (1.0-smoothstep(13.0,38.0,absf(station-1253.0))) * (3.7 if side < 0 else 4.4)
	var bridge := (1.0-smoothstep(5.0,14.0,absf(station-1958.0))) * (3.3 if side < 0 else 0.0)
	return maxf(pipe,maxf(notch,bridge))

func _profile(j: int, side: int, rail: bool, strength: float) -> PackedVector3Array:
	var station := route.stations[j]
	var gap := 1.22 if rail else 0.82
	var outside := route.rights[j]*side
	var foot := route.edge(j,side,gap,-0.34)
	foot.y = minf(foot.y,dem.height(Route.plan(foot))-0.32)
	var back := dem.ground(Route.plan(route.edge(j,side,BACK_GAP)),-0.42)
	var jitter := sin(station*0.34+side*0.81)
	var ledge := foot+outside*(0.30+0.07*jitter)
	var crown := foot+outside*(0.98+0.11*jitter)
	var shoulder := route.edge(j,side,3.75)
	var support := maxf(dem.height(Route.plan(shoulder)),maxf(back.y+0.42,
		dem.height(Route.plan(route.edge(j,side,2.4)))))
	var natural := maxf(0.0,support-foot.y)
	var observed := _observed_rise(station,side)
	var rise := clampf(maxf(natural*0.89,observed)+0.15*jitter,0.2,13.0)
	# Limited inferred relief near the photographs. Where the real DEM falls
	# away, the top is low and broad rather than a detached tall plane.
	rise = minf(rise,natural+(2.2 if observed > 0.0 else 0.65))
	if side < 0:
		var pipe_strength := 1.0-smoothstep(16.0,42.0,absf(station-987.2))
		rise = lerpf(rise,minf(rise,4.1),pipe_strength)
	var crown_y := foot.y+rise
	ledge.y = lerpf(dem.height(Route.plan(ledge))-0.38,foot.y+rise*0.43,strength)
	crown.y = lerpf(dem.height(Route.plan(crown))-0.38,crown_y,strength)
	shoulder.y = lerpf(dem.height(Route.plan(shoulder))-0.38,
		lerpf(crown_y,back.y,0.64),strength)
	# The back is sunk into the terrain; an enclosing underside stays below
	# every cross-section sample. End caps actually close the solid volume.
	var bottom := minf(minf(foot.y,ledge.y),minf(crown.y,minf(shoulder.y,back.y)))
	for d: float in [gap,2.4,3.75,4.8,BACK_GAP]:
		bottom = minf(bottom,dem.height(Route.plan(route.edge(j,side,d))))
	bottom -= 0.75
	return PackedVector3Array([foot,ledge,crown,shoulder,back,
		Vector3(back.x,bottom,back.z),Vector3(foot.x,bottom,foot.z)])

func append_segment(i: int, side: int, visual: Meshes, collision: Meshes) -> void:
	var key := Vector2i(i,side)
	if not segments.has(key):
		return
	var limits: Vector2i = segments[key]
	var a: PackedVector3Array = profiles[key]
	var b: PackedVector3Array = profiles[Vector2i(i+1,side)]
	var out := (route.rights[i]+route.rights[i+1]).normalized()*side
	for k: int in range(a.size()):
		var n := (k+1)%a.size()
		var outward: Vector3 = [-out,-out,U,U,out,-U,-out][k]
		var color := BASALT.lightened(0.055+0.055*sin(route.stations[i]*0.55+k*1.72+side))
		for mesh: Meshes in [visual,collision]:
			mesh.quad(a[k],b[k],b[n],a[n],color,outward)
	if i == limits.x:
		_cap(i,side,a,-U.cross(route.rights[i]),visual,collision)
	if i+1 == limits.y:
		_cap(i+1,side,b,U.cross(route.rights[i+1]),visual,collision)

func _cap(j: int, side: int, points: PackedVector3Array, outward: Vector3, visual: Meshes, collision: Meshes) -> void:
	var poly := PackedVector2Array()
	var origin := route.centres[j]
	var axis := route.rights[j]*side
	for p: Vector3 in points:
		poly.append(Vector2((p-origin).dot(axis),p.y-origin.y))
	var ids := Geometry2D.triangulate_polygon(poly)
	for k: int in range(0,ids.size(),3):
		for mesh: Meshes in [visual,collision]:
			mesh.triangle(points[ids[k]],points[ids[k+1]],points[ids[k+2]],BASALT,outward)
