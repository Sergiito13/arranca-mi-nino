extends Control

@onready var _tabs: Array[MenuOption] = [%GameTab, %VideoTab, %AudioTab, %ControlsTab, %AccessTab]
@onready var _video: VBoxContainer = %VideoPage
@onready var _placeholder: VBoxContainer = %PlaceholderPage
@onready var _mode: VideoStepper = %Mode
@onready var _resolution: VideoStepper = %Resolution
@onready var _quality: VideoStepper = %Quality
@onready var _vsync: VideoStepper = %Vsync
@onready var _fps: VideoStepper = %Fps
@onready var _brightness: HSlider = %Brightness
@onready var _brightness_text: Label = %BrightnessValue
@onready var _status: Label = %Status
@onready var _apply: Button = %ApplyButton
@onready var _reset: Button = %ResetButton

var _draft: Dictionary
var _supported: Array[int]
var save_path: String = VideoPreferences.SAVE_PATH
var active_tab: int = 1

func _ready() -> void:
	_draft = VideoPreferences.normalized(VideoPreferences.current)
	_supported = VideoPreferences.supported_resolutions()
	var labels: Array[String] = [GameText.TAB_GAME, GameText.TAB_VIDEO, GameText.TAB_AUDIO, GameText.TAB_CONTROLS, GameText.TAB_ACCESS]
	for index: int in range(_tabs.size()):
		var tab: MenuOption = _tabs[index]
		tab.text = tr(labels[index])
		tab.focus_neighbor_top = tab.get_path_to(_tabs[posmod(index - 1, _tabs.size())])
		tab.focus_neighbor_bottom = tab.get_path_to(_tabs[(index + 1) % _tabs.size()])
		tab.focus_neighbor_right = tab.get_path_to(_mode)
		tab.pressed.connect(_select_tab.bind(index))
		tab.focus_entered.connect(_select_tab.bind(index))
	%Heading.text = tr(GameText.SETTINGS)
	%ModeLabel.text = tr(GameText.VIDEO_MODE)
	%ResolutionLabel.text = tr(GameText.VIDEO_RESOLUTION)
	%QualityLabel.text = tr(GameText.VIDEO_QUALITY)
	%VsyncLabel.text = tr(GameText.VIDEO_VSYNC)
	%FpsLabel.text = tr(GameText.VIDEO_FPS)
	%BrightnessLabel.text = tr(GameText.VIDEO_BRIGHTNESS)
	_apply.text = tr(GameText.APPLY_SETTINGS)
	_reset.text = tr(GameText.RESET_SETTINGS)
	%PlaceholderText.text = tr(GameText.TAB_PENDING)
	%NavigateHelp.text = tr(GameText.NAVIGATE_HELP)
	%ChangeHelp.text = tr(GameText.CHANGE_HELP)
	%BackHelp.text = tr(GameText.BACK_HELP)
	_mode.changed.connect(func(value: int) -> void: _draft["mode"] = value; _changed())
	_resolution.changed.connect(func(value: int) -> void: _draft["resolution"] = _supported[value]; _changed())
	_quality.changed.connect(func(value: int) -> void: _draft["quality"] = value; _changed())
	_vsync.changed.connect(func(value: int) -> void: _draft["vsync"] = value == 1; _changed())
	_fps.changed.connect(func(value: int) -> void: _draft["fps"] = VideoConfig.FPS_LIMITS[value]; _changed())
	_brightness.value_changed.connect(func(value: float) -> void: _draft["brightness"] = int(value); _changed())
	_apply.pressed.connect(_on_apply)
	_reset.pressed.connect(_on_reset)
	_select_tab(1)
	_tabs[1].grab_focus()
	_refresh()

func _select_tab(index: int) -> void:
	active_tab = index
	for i: int in range(_tabs.size()):
		_tabs[i].set_highlighted(i == index)
	_video.visible = index == 1
	_placeholder.visible = index != 1
	%PlaceholderTitle.text = _tabs[index].text

func _resolution_label(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]

func _refresh() -> void:
	_mode.setup([tr(GameText.WINDOWED), tr(GameText.FULLSCREEN)], int(_draft["mode"]))
	var resolutions: Array[String] = []
	for index: int in _supported:
		resolutions.append(_resolution_label(VideoConfig.RESOLUTIONS[index]))
	if int(_draft["mode"]) == 1:
		_resolution.setup([_resolution_label(VideoPreferences.native_resolution()) + " · " + tr(GameText.NATIVE_RESOLUTION)], 0, false)
	else:
		_resolution.setup(resolutions, _supported.find(int(_draft["resolution"])))
	_quality.setup([tr(GameText.QUALITY_LOW), tr(GameText.QUALITY_MEDIUM), tr(GameText.QUALITY_HIGH)], int(_draft["quality"]))
	_vsync.setup([tr(GameText.OFF), tr(GameText.ON)], 1 if _draft["vsync"] else 0)
	_fps.setup(["30", "60", "120", tr(GameText.UNLIMITED)], VideoConfig.FPS_LIMITS.find(int(_draft["fps"])))
	_brightness.set_value_no_signal(float(_draft["brightness"]))
	_brightness_text.text = "%d%%" % int(_draft["brightness"])
	_wire_focus()

func _wire_focus() -> void:
	var controls: Array[Control] = [_mode]
	if _resolution.focus_mode != Control.FOCUS_NONE:
		controls.append(_resolution)
	controls.append_array([_quality, _vsync, _fps, _brightness, _apply])
	for index: int in range(controls.size()):
		var node: Control = controls[index]
		node.focus_neighbor_top = node.get_path_to(_tabs[1] if index == 0 else controls[index - 1])
		node.focus_neighbor_bottom = node.get_path_to(_tabs[1] if index == controls.size() - 1 else controls[index + 1])
	_apply.focus_neighbor_right = _apply.get_path_to(_reset)
	_reset.focus_neighbor_left = _reset.get_path_to(_apply)

func _changed() -> void:
	_refresh()
	_status.text = tr(GameText.UNSAVED_SETTINGS)

func _on_apply() -> void:
	var error: Error = VideoPreferences.apply_and_save(_draft, save_path)
	if error != OK:
		_status.text = tr(GameText.SETTINGS_ERROR)
		return
	_draft = VideoPreferences.current.duplicate()
	_refresh()
	_status.text = tr(GameText.SETTINGS_APPLIED)

func _on_reset() -> void:
	_draft = VideoPreferences.normalized(VideoConfig.defaults())
	_refresh()
	_status.text = tr(GameText.SETTINGS_RESET_DRAFT)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneLoader.return_to_menu()
