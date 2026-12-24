class_name MenuOption
extends Button

const CREAM: Color = Color(1.0, 0.94, 0.78)
const NAVY: Color = Color(0.02, 0.12, 0.19)
@export var plain_style: StyleBox
@export var selected_style: StyleBox
@export var show_arrow: bool = true

@onready var _arrow: Label = $Arrow
var highlighted: bool = false

func set_highlighted(value: bool) -> void:
	highlighted = value
	for state: String in ["normal", "hover", "pressed"]:
		add_theme_stylebox_override(state, selected_style if value else plain_style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		add_theme_color_override(color_name, NAVY if value else CREAM)
	_arrow.visible = value and show_arrow
