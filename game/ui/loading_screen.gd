extends Control

@onready var _art: TextureRect = %Landscape
@onready var _area: Label = %Area
@onready var _headline: Label = %Headline
@onready var _tip: Label = %Tip
@onready var _destination: Label = %Destination
@onready var _bar: ProgressBar = %Progress
@onready var _truck: TextureRect = %Truck
@onready var _percent: Label = %Percent
@onready var _back: Button = %BackButton

enum Stage {IDLE, PRESENT, REQUEST, POLL, INSTANTIATE, WARMUP, FINISH}

var _stage: Stage = Stage.IDLE
var _job: ResourceLoadJob
var _session: PackedScene
var _prepared_map: MapRoot
var _sectors: RefCounted
const PlantSectors = preload("res://game/world/plant_sector_stream.gd")
var _fraction: float = 0.0
var active_card: LoadingCard

func _ready() -> void:
	set_process(false)
	_back.pressed.connect(func() -> void: SceneLoader.return_to_menu())
	_bar.resized.connect(_move_truck)
	_show_card(SceneLoader.loading_variant)
	_set_progress(0.0)
	if SceneLoader.has_pending_load():
		_destination.text = tr(GameText.LOADING_DESTINATION)
		_stage = Stage.PRESENT
		set_process(true)
	else:
		_destination.text = tr(GameText.LOADING_PREVIEW)

func _show_card(index: int) -> void:
	active_card = LoadingCatalog.card(index)
	if active_card == null:
		return
	_art.texture = active_card.artwork
	_area.text = tr(active_card.area)
	_headline.text = tr(active_card.headline)
	_tip.text = tr(active_card.tip)

func _process(_delta: float) -> void:
	match _stage:
		Stage.PRESENT:
			# Let the native illustration and zero-progress frame render
			# before doing any potentially expensive resource work.
			_stage = Stage.REQUEST
		Stage.REQUEST:
			# Godot 4.7.2 leaks an internal RefCounted if the script-heavy
			# driving session itself is loaded on a worker; the map does not.
			# Keep the small session on the main thread, then load the map async.
			_session = load(SceneLoader.SESSION_PATH) as PackedScene
			if _session == null:
				_fail()
				return
			_set_progress(0.05)
			_job = ResourceLoadJob.new()
			if _job.begin([SceneLoader.DEFAULT_MAP_PATH]) != OK:
				_fail()
				return
			_stage = Stage.POLL
		Stage.POLL:
			if _job == null or _job.poll() != OK:
				_fail()
				return
			_set_progress(0.05 + 0.75 * _job.progress)
			if _job.complete:
				_stage = Stage.INSTANTIATE
		Stage.INSTANTIATE:
			var map_scene: PackedScene = _job.packed_scene(SceneLoader.DEFAULT_MAP_PATH)
			_job = null
			if map_scene == null:
				_fail()
				return
			var candidate: Node = map_scene.instantiate()
			_prepared_map = candidate as MapRoot
			if _prepared_map == null:
				candidate.free()
				_fail()
				return
			if not _prepared_map.validation_errors().is_empty():
				_fail()
				return
			_sectors = PlantSectors.new()
			_sectors.prepare(_prepared_map)
			_set_progress(0.90)
			_stage = Stage.WARMUP
		Stage.WARMUP:
			# Actual initial cell count, up to eight allocations per frame.
			var progress: float = _sectors.warmup_step(_prepared_map.player_start().position)
			_set_progress(0.90 + 0.10 * progress)
			if progress >= 1.0:
				_destination.text = tr(GameText.LOADING_READY)
				_stage = Stage.FINISH
		Stage.FINISH:
			# Transfer ownership after completing actual preparation.
			var session: PackedScene = _session
			_session = null
			_stage = Stage.IDLE
			set_process(false)
			var map: MapRoot = _prepared_map
			var sectors: RefCounted = _sectors
			_prepared_map = null
			_sectors = null
			if SceneLoader.finish_loading(map, session, sectors) != OK:
				_prepared_map = map
				_sectors = sectors
				_fail()
func _set_progress(value: float) -> void:
	_fraction = clampf(value, 0.0, 1.0)
	_bar.value = _fraction * 100.0
	_percent.text = "%d %%" % floori(_fraction * 100.0)
	_move_truck()

func _move_truck() -> void:
	_truck.position.x = _bar.size.x * _fraction - _truck.size.x / 2.0

func _release_pending() -> void:
	if _job != null:
		SceneLoader.retire_job(_job)
		_job = null
	if is_instance_valid(_prepared_map):
		_prepared_map.free()
	_prepared_map = null
	_sectors = null

func _exit_tree() -> void:
	_release_pending()

func _fail() -> void:
	_stage = Stage.IDLE
	_release_pending()
	_session = null
	set_process(false)
	_destination.text = tr(GameText.LOADING_FAILED)
	_back.show()
	_back.grab_focus()

# Explicit capture-only state: never used by runtime loading.
func present_preview(index: int, illustrative_fraction: float) -> void:
	if SceneLoader.has_pending_load():
		return
	_show_card(index)
	_destination.text = tr(GameText.LOADING_PREVIEW)
	_set_progress(illustrative_fraction)
