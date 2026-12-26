extends Node3D

const VehicleAudio = preload("res://game/audio/vehicle_audio.gd")
const PlantSectors = preload("res://game/world/plant_sector_stream.gd")

@export_range(0.0, 1.0, 0.01) var road_wetness: float = 0.0
@export var wind_mps: Vector3 = Vector3.ZERO
@export var road_surface: VehicleRoadProfile.Surface = VehicleRoadProfile.Surface.AUTO
@export_range(0.0, 1.5, 0.001) var standing_water_m: float = 0.0
@export var wind_gust_mps: Vector3 = Vector3.ZERO
@export_range(0.0, 1.0, 0.01) var summit_fog: float = 0.0
@export var fog_start_y: float = 200.0
var _fog_baseline: float
var _fog_height_baseline: float
var _environment: Environment
@export var vehicle_scene: PackedScene = preload("res://game/vehicles/white_truck.tscn")

@onready var _map_slot: Node3D = $MapSlot
@onready var _map_error: Label = $CanvasLayer/HUD.get_node("%MapError") as Label
@onready var _camera: ChaseCamera = $ChaseRig
@onready var _hud: DrivingHUD = $CanvasLayer/HUD

var active_map: MapRoot
var vehicle: VehicleDrive
var plant_sectors := PlantSectors.new()

func _ready() -> void:
	var prepared: Dictionary = SceneLoader.take_prepared_map()
	if prepared.is_empty():
		var selected: PackedScene = SceneLoader.selected_map
		if selected == null:
			_map_error.text = tr(GameText.MAP_ERROR)
			return
		var candidate: Node = selected.instantiate()
		active_map = candidate as MapRoot
		if active_map == null:
			candidate.free()
			_map_error.text = tr(GameText.MAP_ERROR)
			return
	else:
		active_map = prepared["map"] as MapRoot
		plant_sectors = prepared["sectors"]
	var errors: PackedStringArray = active_map.validation_errors()
	if not errors.is_empty():
		for error: String in errors:
			push_warning(error)
		active_map.free()
		active_map = null
		_map_error.text = tr(GameText.MAP_ERROR)
		return
	if prepared.is_empty():
		plant_sectors.prepare(active_map)
	_map_slot.add_child(active_map)
	plant_sectors.bind(active_map.player_start().global_position)
	_hud.set_map_title(GameText.TIME_ROUTE if active_map.manifest.map_id == &"subida_al_time" else GameText.SANDBOX)
	_hud.bind_map(active_map)
	if vehicle_scene == null:
		_map_error.text = tr(GameText.LOAD_ERROR)
		return
	var actor: Node = vehicle_scene.instantiate()
	vehicle = actor as VehicleDrive
	if vehicle == null or not vehicle.is_configured():
		actor.free()
		vehicle = null
		_map_error.text = tr(GameText.LOAD_ERROR)
		return
	add_child(vehicle)
	vehicle.reset_to(active_map.player_start().global_transform)
	vehicle.set_environment(road_wetness, wind_mps)
	vehicle.set_road_conditions(road_surface, standing_water_m, wind_gust_mps)
	var world_environment: WorldEnvironment = $WorldEnvironment
	_environment = world_environment.environment.duplicate() as Environment
	world_environment.environment = _environment
	_fog_baseline = _environment.fog_density
	_fog_height_baseline = _environment.fog_height_density
	if vehicle.config.uses_dyna_audio:
		var vehicle_audio := VehicleAudio.new()
		vehicle_audio.name = "VehicleAudio"
		vehicle_audio.configure(vehicle)
		_hud.configure_engine_dial(vehicle_audio.engine_rpm_limit())
		vehicle_audio.engine_telemetry_changed.connect(_hud.set_engine_telemetry)
		vehicle.body.add_child(vehicle_audio)
	else:
		# Do not assign diesel recordings to petrol cars or the bus.
		_hud.configure_engine_dial(vehicle.config.physical.maximum_rpm)
		vehicle.engine_telemetry_changed.connect(_hud.set_engine_telemetry)
		vehicle.cargo.load_changed.connect(_hud._on_cargo_restored)
	_camera.follow(vehicle)
	_hud.bind_drive(vehicle)
	GameState.begin_session()

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed(&"return_to_menu"):
		SceneLoader.return_to_menu()
		return
	if vehicle == null:
		return
	if Input.is_action_just_pressed(&"reset_vehicle"):
		vehicle.reset_to(active_map.player_start().global_transform)
		_camera.snap_to_target()
		plant_sectors.prime(vehicle.vehicle_transform().origin, vehicle.vehicle_transform().origin)
		return
	vehicle.set_environment(road_wetness, wind_mps)
	vehicle.set_road_conditions(road_surface, standing_water_m, wind_gust_mps)
	if _environment != null:
		var altitude: float = vehicle.vehicle_transform().origin.y
		var density: float = VehicleRoadState.fog_density(_fog_baseline, summit_fog, altitude, fog_start_y)
		if not is_equal_approx(_environment.fog_density, density):
			_environment.fog_density = density
			_environment.fog_height_density = lerpf(_fog_height_baseline, 0.0, summit_fog * smoothstep(fog_start_y, fog_start_y + 80.0, altitude))
	if Input.is_action_just_pressed(&"vehicle_shift_up"):
		vehicle.shift_gear(1)
	if Input.is_action_just_pressed(&"vehicle_shift_down"):
		vehicle.shift_gear(-1)
	vehicle.set_controls(
		Input.get_action_strength(&"accelerate"),
		Input.get_action_strength(&"brake"),
		Input.get_axis(&"steer_left", &"steer_right")
	)

func _process(delta: float) -> void:
	if not is_instance_valid(vehicle):
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	var vehicle_position: Vector3 = vehicle.vehicle_transform().origin
	plant_sectors.tick(delta, vehicle_position, camera.global_position if camera != null else vehicle_position)