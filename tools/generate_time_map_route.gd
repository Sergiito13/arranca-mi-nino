extends RefCounted
## Plan coordinates inside the baker are (east, -north). Stations always refer
## to the original horizontal OSM polyline, even after centring the pavement.
const CELL := 21.0
const MAX_GRADE := 0.145
var stations := PackedFloat32Array()
var centres := PackedVector3Array()
var rights := PackedVector3Array()
var widths := PackedFloat32Array()
var offsets := PackedFloat32Array()
var extra := PackedVector2Array() # positive lengths left and right
var spans: Array
var photos: Array
var survey: Array
var origin: float
var buckets := {}
var raw := PackedVector3Array()
var chain := PackedFloat32Array()
var notes := {}
var widenings: Array[Vector4] = []
var bridge_indices := PackedInt32Array()
var rails := {}
var walls := {}
var signs: Array[Dictionary] = []
var entries := {}
var connections: Array[Dictionary] = []

func build(data: Dictionary, profile: Dictionary, observations: Array, features: Array) -> void:
	origin = data.origin.elevation_m
	spans = data.route.bridges
	photos = observations
	survey = profile.get("measurements", [])
	for i: int in range(data.road_points.size()):
		var p: Array = data.road_points[i]
		raw.append(Vector3(p[0], float(p[2]) - origin, -float(p[1])))
		chain.append(data.route.road_samples[i].chainage_m)
	var anchors: Array[float] = [0.0, chain[-1]]
	for br: Dictionary in spans:
		if br.start_m > 0.0:
			anchors.append(br.start_m)
		anchors.append(br.end_m)
	for row: Dictionary in survey:
		anchors.append(row.chainage_m)
		if row.widening != null:
			var radius: float = 19.0 if row.chainage_m == 6100 else 15.0
			widenings.append(Vector4(row.chainage_m, radius, row.widening.extra_left_m, row.widening.extra_right_m))
	# Extra asphalt visible at 061, 063, 078, 090 and 100–101. These extents
	# are estimates, independent of lane width. The last is the viewpoint apron.
	widenings.append_array([Vector4(3188, 18, 0, 3.3), Vector4(3235, 12, 0, 2.2),
		Vector4(4216, 24, 0, 4.7), Vector4(5604, 12, 2.2, 0), Vector4(6066, 22, 8.6, 0)])
	anchors.sort()
	stations.append(0.0)
	for k: int in range(1, anchors.size()):
		var length: float = anchors[k] - anchors[k-1]
		var count := ceili(length / 2.0)
		for j: int in range(1, count+1):
			stations.append(anchors[k-1] + length * j / count)
	var axes := PackedVector3Array()
	for s: float in stations:
		var pair := section(s)
		widths.append(pair.y - pair.x)
		offsets.append((pair.y + pair.x) * 0.5)
		var plus := Vector2.ZERO
		for w: Vector4 in widenings:
			var strength := 1.0 - smoothstep(w.y * 0.33, w.y, absf(s - w.x))
			plus = plus.max(Vector2(w.z, w.w) * strength)
		extra.append(plus)
		# Symmetric binomial filter rounds digitised corners without moving
		# straight segments. Extrapolate at the two ends to preserve endpoints.
		var a := (sample(s-4) + 4*sample(s-2) + 6*sample(s) + 4*sample(s+2) + sample(s+4)) / 16.0
		a.y = profile_height(s)
		axes.append(a)
	for i: int in range(stations.size()):
		centres.append(axes[i] + right_at(axes, i) * offsets[i])
	smooth_grade()
	for i: int in range(stations.size()):
		rights.append(right_at(centres, i))
		bridge_indices.append(bridge_at(stations[i]))
		if i == 0:
			continue
		var cell := Vector2i((plan(centres[i-1]) / CELL).floor())
		for x: int in range(cell.x-1, cell.x+2):
			for y: int in range(cell.y-1, cell.y+2):
				var key := Vector2i(x, y)
				if not buckets.has(key):
					buckets[key] = []
				buckets[key].append(i-1)
	index_features(features, data.junctions)
	report(axes)

static func plan(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func xy(p: Array) -> Vector2:
	return Vector2(p[0], -float(p[1]))

static func right_at(points: PackedVector3Array, i: int) -> Vector3:
	var d := points[mini(i+1, points.size()-1)] - points[maxi(i-1, 0)]
	return Vector3(-d.z, 0.0, d.x).normalized()

func sample(s: float) -> Vector3:
	var i := clampi(chain.bsearch(s)-1, 0, chain.size()-2)
	return raw[i].lerp(raw[i+1], inverse_lerp(chain[i], chain[i+1], s))

func bridge_at(s: float) -> int:
	for i: int in range(spans.size()):
		if s >= spans[i].start_m - 0.001 and s <= spans[i].end_m + 0.001:
			return i
	return -1

func profile_height(s: float) -> float:
	for br: Dictionary in spans:
		if s >= br.approach0_chainage_m and s <= br.approach1_chainage_m:
			var f := inverse_lerp(br.approach0_chainage_m, br.approach1_chainage_m, s)
			return lerpf(br.approach0_elev_m, br.approach1_elev_m, f) - origin
	return sample(s).y

func smooth_grade() -> void:
	var before := centres.duplicate()
	for i: int in range(centres.size()):
		var sum := 0.0
		var weight := 0.0
		for j: int in range(maxi(0, i-24), mini(centres.size(), i+25)):
			var d := (stations[i] - stations[j]) / 12.0
			var w := exp(-0.5*d*d)
			sum += before[j].y * w
			weight += w
		centres[i].y = sum / weight
	# Project onto the admissible grade interval symmetrically. Work in
	# actual horizontal metres so a bend or an offset does not change grade.
	for iteration: int in range(36):
		var largest := 0.0
		for k: int in range(1, centres.size()):
			var i := k if iteration%2 == 0 else centres.size()-k
			var limit := MAX_GRADE * plan(centres[i]).distance_to(plan(centres[i-1]))
			var delta := centres[i].y - centres[i-1].y
			var adjust := (delta - clampf(delta, -limit, limit)) * 0.5
			centres[i].y -= adjust
			centres[i-1].y += adjust
			largest = maxf(largest, absf(adjust))
		if largest < 0.0001:
			break
	# Alternating local relaxation alone can leave a residual on long
	# slopes. Form upper/lower grade-limited envelopes in two linear scans.
	var upper := PackedFloat32Array()
	var lower := PackedFloat32Array()
	for p: Vector3 in centres:
		upper.append(p.y)
		lower.append(p.y)
	for step: int in [1,-1]:
		var begin := 1 if step == 1 else centres.size()-2
		var end := centres.size() if step == 1 else -1
		for i: int in range(begin,end,step):
			var limit := (MAX_GRADE-0.00005)*plan(centres[i]).distance_to(plan(centres[i-step]))
			upper[i] = maxf(upper[i],upper[i-step]-limit)
			lower[i] = minf(lower[i],lower[i-step]+limit)
	for i: int in range(centres.size()):
		centres[i].y = (upper[i]+lower[i])*0.5
	for iteration: int in range(3):
		before = centres.duplicate()
		for i: int in range(1, centres.size()-1):
			var a := before[i-1]
			var b := before[i+1]
			var l := plan(a).distance_to(plan(before[i]))
			centres[i].y = lerpf(before[i].y, lerpf(a.y, b.y, l/(l+plan(b).distance_to(plan(before[i])))), 0.5)

func section(s: float) -> Vector2:
	if survey.is_empty():
		return Vector2(-3.1, 3.1) # explicit estimate only for missing supplement
	var last: Dictionary = survey[0]
	for row: Dictionary in survey:
		if s <= row.chainage_m:
			var f := clampf((s - last.chainage_m) / maxf(row.chainage_m - last.chainage_m, 0.001), 0.0, 1.0)
			return Vector2(last.through_left_offset_m, last.through_right_offset_m).lerp(
				Vector2(row.through_left_offset_m, row.through_right_offset_m), f)
		last = row
	return Vector2(last.through_left_offset_m, last.through_right_offset_m)

func extent(i: int, side: int) -> float:
	return 0.5 * widths[i] + (extra[i].x if side < 0 else extra[i].y)

func edge(i: int, side: int, gap := 0.0, up := 0.0) -> Vector3:
	return centres[i] + rights[i] * side * (extent(i,side) + gap) + Vector3.UP*up

func index(s: float) -> int:
	var k := clampi(stations.bsearch(s), 1, stations.size()-1)
	return k-1 if s-stations[k-1] < stations[k]-s else k

## (distance, interval index, fraction, side). Search radius guaranteed to 13 m.
func nearest(q: Vector2) -> Vector4:
	var cell := Vector2i((q / CELL).floor())
	var best := Vector4(1e12, -1, 0, 1)
	if not buckets.has(cell):
		return best
	for j: int in buckets[cell]:
		var a := plan(centres[j])
		var ab := plan(centres[j+1]) - a
		var aq := q - a
		var f := clampf(aq.dot(ab) / ab.length_squared(), 0.0, 1.0)
		var ds := (aq - ab*f).length_squared()
		if ds < best.x:
			best = Vector4(ds, j, f, 1 if ab.cross(aq) >= 0.0 else -1)
	best.x = sqrt(best.x)
	return best

func margin(hit: Vector4) -> float:
	var j := int(hit.y)
	if j < 0:
		return INF
	return hit.x - lerpf(extent(j, int(hit.w)), extent(j+1, int(hit.w)), hit.z)

func index_features(features: Array, junctions: Array) -> void:
	var ways := {}
	for item: Dictionary in features:
		if item.tags.has("highway") and item.osm_type == "way":
			ways[int(item.osm_id)] = item.points_m
		if item.tags.has("traffic_sign") and item.osm_type == "node":
			var point := xy(item.points_m[0])
			var match_hit := nearest(point)
			if match_hit.x < 14:
				signs.append({"type":item.tags.traffic_sign, "point":point,
					"index":roundi(match_hit.y+match_hit.z)})
		var barrier: String = item.tags.get("barrier","")
		if barrier not in ["guard_rail","wall","retaining_wall"]:
			continue
		var line: Array = item.points_m
		for j: int in range(1, line.size()):
			var a := xy(line[j-1])
			var b := xy(line[j])
			var steps := ceili(a.distance_to(b))
			for k: int in range(steps+1):
				var hit := nearest(a.lerp(b, float(k)/maxi(1,steps)))
				if hit.x < 8.0 and hit.x > 1.0:
					var key := Vector2i(roundi(hit.y+hit.z), int(hit.w))
					if barrier == "guard_rail":
						rails[key] = true
					else:
						walls[key] = clampf(margin(hit),0.87,4.2)
	for link: Dictionary in junctions:
		if not ways.has(int(link.osm_way_id)):
			continue
		var points: Array = ways[int(link.osm_way_id)]
		var joint := Vector2(link.east_m, -float(link.north_m))
		var i := index(link.chainage_m)
		for k: int in range(points.size()):
			if xy(points[k]).distance_to(joint) > 0.02:
				continue
			for step: int in [-1,1]:
				if k+step < 0 or k+step >= points.size():
					continue
				var path := PackedVector2Array([joint])
				var at := k+step
				var length := 0.0
				while at >= 0 and at < points.size() and length < 30:
					var v := xy(points[at])
					length += v.distance_to(path[-1])
					path.append(v)
					at += step
				var side := 1 if (path[1]-joint).dot(plan(rights[i])) > 0 else -1
				connections.append({"path": path, "index": i, "side": side, "tags": link.tags})
				for n: int in range(maxi(0,i-2), mini(i+3, stations.size())):
					entries[Vector2i(n,side)] = true

func observation(s: float) -> Dictionary:
	if s < photos[0].chainage_m:
		return {}
	var last: Dictionary = photos[0]
	for row: Dictionary in photos:
		if row.chainage_m > s:
			if s - last.chainage_m < row.chainage_m - s:
				return last
			return row
		last = row
	return last

func report(axes: PackedVector3Array) -> void:
	var max_grade := 0.0
	var metres := 0.0
	var total := Vector3.ZERO
	var largest := Vector3.ZERO
	var max_y_s := 0.0
	for i: int in range(1, centres.size()):
		var length := plan(centres[i]).distance_to(plan(centres[i-1]))
		metres += length
		max_grade = maxf(max_grade, absf(centres[i].y-centres[i-1].y)/length)
	for k: int in range(raw.size()):
		var j := clampi(stations.bsearch(chain[k])-1, 0, stations.size()-2)
		var f := inverse_lerp(stations[j], stations[j+1], chain[k])
		var p := centres[j].lerp(centres[j+1], f)
		var a := axes[j].lerp(axes[j+1], f)
		var deviation := Vector3(plan(a).distance_to(plan(raw[k])), plan(p).distance_to(plan(raw[k])), absf(p.y-raw[k].y))
		if deviation.z > largest.z:
			max_y_s = chain[k]
		total += deviation
		largest = largest.max(deviation)
	notes = {"max_y_station_m": max_y_s, "path_samples": stations.size(), "horizontal_m": metres, "max_grade": max_grade,
		"mean_delta_m": [total.x/raw.size(),total.y/raw.size(),total.z/raw.size()],
		"max_delta_m": [largest.x, largest.y, largest.z], "width_stations": survey.size()}
	for span: Dictionary in spans:
		var a := index(span.start_m)
		var b := index(span.end_m)
		print("Deck ", int(span.way_id), " adjusted elevations: ", centres[a].y+origin," / ",centres[b].y+origin)
	print("Path: ", notes, "  Spawn / end elevations: ", centres[index(7)].y+origin, " / ", centres[-1].y+origin)
