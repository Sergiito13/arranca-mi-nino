class_name HudDial
extends Control

const NAVY: Color = Color(0.025, 0.13, 0.19, 0.96)
const CREAM: Color = Color(1.0, 0.94, 0.78)
const GOLD: Color = Color(1.0, 0.82, 0.10)
const START_ANGLE: float = 143.0
const END_ANGLE: float = 397.0
var rpm: float = -1.0 # thousands of RPM
var scale_max: float = 6.0
var redline: float = 4.98
var _face: Control

func _ready() -> void:
	_face = Control.new()
	_face.name = "StaticDialFace"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.show_behind_parent = true
	add_child(_face)
	_face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	resized.connect(_refresh_face)
	theme_changed.connect(_refresh_face)
	_refresh_face()

func _refresh_face() -> void:
	if is_instance_valid(_face):
		_face.queue_redraw()
	queue_redraw()

func set_scale_range(maximum: float, warning: float) -> void:
	if maximum <= 0.0 or warning < 0.0 or warning > maximum:
		return
	if is_equal_approx(scale_max, maximum) and is_equal_approx(redline, warning):
		return
	scale_max = maximum
	redline = warning
	_refresh_face()

func set_rpm(value: float) -> void:
	if is_equal_approx(rpm, value):
		return
	rpm = value
	queue_redraw()

func _draw_face() -> void:
	var center: Vector2 = size / 2.0
	var radius: float = minf(size.x, size.y) / 2.0 - 4.0
	if radius < 45:
		return
	_face.draw_circle(center, radius + 1.0, CREAM, true, -1.0, true)
	_face.draw_circle(center, radius - 2.5, NAVY, true, -1.0, true)
	_face.draw_arc(center, radius - 10.0, deg_to_rad(START_ANGLE), deg_to_rad(END_ANGLE), 64, Color(0.35, 0.45, 0.46), 5.0, true)
	_face.draw_arc(center, radius - 10.0, deg_to_rad(START_ANGLE + (END_ANGLE - START_ANGLE) * redline / scale_max), deg_to_rad(END_ANGLE), 16, Color(0.91, 0.26, 0.21), 5.0, true)
	var font: Font = get_theme_default_font()
	var intervals: int = maxi(1, roundi(scale_max * 2.0))
	for index: int in range(intervals + 1):
		var angle: float = deg_to_rad(lerpf(START_ANGLE, END_ANGLE, float(index) / float(intervals)))
		var direction: Vector2 = Vector2.from_angle(angle)
		var major: bool = index % 2 == 0
		_face.draw_line(center + direction * (radius - (20.0 if major else 17.0)), center + direction * (radius - 12.0), CREAM, 3.0 if major else 1.5, true)
		if major:
			var text: String = str(index / 2)
			var anchor: Vector2 = center + direction * (radius - 33.0)
			var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			_face.draw_string(font, anchor + Vector2(-width / 2.0, 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, CREAM)

func _draw() -> void:
	var center: Vector2 = size / 2.0
	var radius: float = minf(size.x, size.y) / 2.0 - 4.0
	if radius < 45 or rpm < 0.0:
		return
	var current: float = lerpf(START_ANGLE, END_ANGLE, clampf(rpm / scale_max, 0.0, 1.0))
	draw_arc(center, radius - 10.0, deg_to_rad(current - 4.0), deg_to_rad(current + 4.0), 8, GOLD, 6.0, true)
	var intervals: int = maxi(1, roundi(scale_max * 2.0))
	# Only the one or two active ticks change, not the static face or text.
	for index: int in range(maxi(0, floori((rpm-0.35)*2.0)), mini(intervals, ceili((rpm+0.35)*2.0))+1):
		if absf(float(index)/2.0-rpm) >= 0.35:
			continue
		var angle: float = deg_to_rad(lerpf(START_ANGLE, END_ANGLE, float(index) / float(intervals)))
		var direction: Vector2 = Vector2.from_angle(angle)
		var major: bool = index % 2 == 0
		draw_line(center + direction * (radius - (20.0 if major else 17.0)), center + direction * (radius - 12.0), GOLD, 3.0 if major else 1.5, true)
