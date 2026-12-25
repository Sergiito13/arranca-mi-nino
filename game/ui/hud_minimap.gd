class_name HudMinimap
extends Control

const NAVY: Color = Color(0.025, 0.13, 0.19)
const CREAM: Color = Color(1.0, 0.94, 0.78)
const GOLD: Color = Color(1.0, 0.82, 0.10)
const VIEW_RADIUS_M: float = 85.0
const MAX_ROUTE_POINTS: int = 512
const SEGMENT_CELL_M: float = 85.0

var _routes: Array[PackedVector2Array] = []
var _segments: Array[Vector4] = []
var _cells: Dictionary = {}
var _player: Vector2 = Vector2.ZERO
var heading: float = 0.0
var _preview: bool = false

func bind_map(map: MapRoot) -> void:
	_preview = false
	_routes.clear()
	_segments.clear()
	_cells.clear()
	var group: Node = map.get_node_or_null("TrafficRoutes") if map != null else null
	if group != null:
		for child: Node in group.get_children():
			var path: Path3D = child as Path3D
			if path == null or path.curve == null:
				continue
			var points: PackedVector2Array = PackedVector2Array()
			var count: int = mini(path.curve.point_count, MAX_ROUTE_POINTS)
			for index: int in range(count):
				var point_index: int = roundi(float(index) * float(path.curve.point_count - 1) / float(maxi(1, count - 1)))
				var world: Vector3 = path.to_global(path.curve.get_point_position(point_index))
				points.append(Vector2(world.x, world.z))
			if points.size() > 1:
				_routes.append(points)
	_index_segments()
	queue_redraw()

func route_point_count() -> int:
	var count: int = 0
	for route: PackedVector2Array in _routes:
		count += route.size()
	return count

func update_pose(pose: Transform3D) -> void:
	var position_xz: Vector2 = Vector2(pose.origin.x, pose.origin.z)
	var angle: float = HudGeometry.heading_deg(pose)
	if not position_xz.is_equal_approx(_player) or not is_equal_approx(heading, angle):
		_player = position_xz
		heading = angle
		queue_redraw()

func set_preview() -> void:
	_preview = true
	heading = 10.0
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = size / 2.0
	var radius: float = minf(size.x, size.y) / 2.0 - 4.0
	if radius < 34.0:
		return
	var inner: float = radius - 25.0
	draw_circle(center, radius + 1.0, CREAM, true, -1.0, true)
	draw_circle(center, radius - 2.0, NAVY, true, -1.0, true)
	draw_circle(center, inner, Color(0.20, 0.36, 0.17), true, -1.0, true)
	if _preview:
		_draw_sample_map(center, inner)
	else:
		_draw_live_routes(center, inner)
	draw_arc(center, inner, 0.0, TAU, 96, Color(0.20, 0.35, 0.33), 2.0, true)
	for index: int in range(12):
		if index % 3 == 0:
			continue
		var rad: float = index * TAU / 12.0 - PI / 2.0
		var direction: Vector2 = Vector2.from_angle(rad)
		draw_line(center + direction * (radius - 14.0), center + direction * (radius - 5.5), CREAM, 2.0, true)
	var cardinals: Array[String] = ["N", "E", "S", "O"]
	var font: Font = get_theme_default_font()
	for index: int in range(4):
		var direction: Vector2 = Vector2.from_angle(float(index) * PI / 2.0 - PI / 2.0)
		var anchor: Vector2 = center + direction * (radius - 13.0)
		var text: String = cardinals[index]
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		draw_string(font, anchor + Vector2(-width / 2.0, 7.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, GOLD if index == 0 else CREAM)
	_draw_arrow(center + (Vector2(0, inner * 0.48) if _preview else Vector2.ZERO))

func _draw_arrow(at: Vector2) -> void:
	var direction: Vector2 = Vector2.UP.rotated(deg_to_rad(heading))
	var side: Vector2 = direction.orthogonal()
	var points: PackedVector2Array = PackedVector2Array([at + direction * 16.0, at - direction * 10.0 + side * 11.0, at - direction * 5.0, at - direction * 10.0 - side * 11.0])
	draw_colored_polygon(points, CREAM)
	points.append(points[0])
	draw_polyline(points, NAVY, 2.8, true)

func _index_segments() -> void:
	for route: PackedVector2Array in _routes:
		for i: int in range(route.size()-1):
			var a: Vector2 = route[i]
			var b: Vector2 = route[i+1]
			var id: int = _segments.size()
			_segments.append(Vector4(a.x,a.y,b.x,b.y))
			var first := Vector2i((a.min(b)/SEGMENT_CELL_M).floor())
			var last := Vector2i((a.max(b)/SEGMENT_CELL_M).floor())
			for x: int in range(first.x,last.x+1):
				for y: int in range(first.y,last.y+1):
					var key := Vector2i(x,y)
					if not _cells.has(key):
						_cells[key] = PackedInt32Array()
					var bucket: PackedInt32Array = _cells[key]
					bucket.append(id)
					_cells[key] = bucket

func nearby_segments(position: Vector2) -> Array:
	var first := Vector2i(((position-Vector2.ONE*VIEW_RADIUS_M)/SEGMENT_CELL_M).floor())
	var last := Vector2i(((position+Vector2.ONE*VIEW_RADIUS_M)/SEGMENT_CELL_M).floor())
	var seen: Dictionary = {}
	for x: int in range(first.x,last.x+1):
		for y: int in range(first.y,last.y+1):
			for id: int in _cells.get(Vector2i(x,y),PackedInt32Array()):
				seen[id] = true
	var ids: Array = seen.keys()
	ids.sort() # Preserve original draw order for overlapping roads.
	return ids

func _draw_live_routes(center: Vector2, radius: float) -> void:
	var scale: float = radius / VIEW_RADIUS_M
	for id: int in nearby_segments(_player):
		var segment: Vector4 = _segments[id]
		var a: Vector2 = (Vector2(segment.x,segment.y) - _player) * scale
		var b: Vector2 = (Vector2(segment.z,segment.w) - _player) * scale
		var clipped: PackedVector2Array = HudGeometry.clip_segment(a, b, radius - 3.0)
		if clipped.size() == 2:
			draw_line(center + clipped[0], center + clipped[1], Color(0.08, 0.20, 0.14), 9.0, true)
			draw_line(center + clipped[0], center + clipped[1], GOLD, 4.5, true)

func _draw_sample_map(center: Vector2, radius: float) -> void:
	# Decorative sample only, not geographical data.
	var coast: PackedVector2Array = PackedVector2Array()
	for index: int in range(9):
		var angle: float = deg_to_rad(125.0 + 16.0 * index)
		coast.append(center + Vector2.from_angle(angle) * radius)
	for point: Vector2 in [Vector2(-0.2, -0.75), Vector2(-0.4, -0.35), Vector2(-0.35, 0.1), Vector2(-0.62, 0.45), Vector2(-0.49, 0.79)]:
		coast.append(center + point * radius)
	draw_colored_polygon(coast, Color(0.11, 0.48, 0.69))
	draw_circle(center + Vector2(radius * 0.27, -radius * 0.19), radius * 0.39, Color(0.35, 0.56, 0.19), true, -1.0, true)
	draw_circle(center + Vector2(radius * 0.49, radius * 0.34), radius * 0.25, Color(0.42, 0.60, 0.19), true, -1.0, true)
	var curve: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in [Vector2(-0.04, 0.91), Vector2(0.09, 0.62), Vector2(-0.22, 0.30), Vector2(-0.26, 0.13), Vector2(0.08, -0.11), Vector2(0.46, -0.26), Vector2(0.29, -0.45), Vector2(0.05, -0.55), Vector2(0.23, -0.74)]:
		curve.append(center + point * radius)
	draw_polyline(curve, Color(0.12, 0.24, 0.13), 12.0, true)
	draw_polyline(curve, GOLD, 7.0, true)
	var destination: Vector2 = curve[curve.size() - 1]
	draw_circle(destination, 8.0, GOLD, true, -1.0, true)
	draw_circle(destination, 3.0, NAVY, true, -1.0, true)
