class_name VehicleConfig
extends Resource

@export var physical: VehiclePhysicalProfile = VehiclePhysicalProfile.new()
@export var vehicle_id: StringName = &"dyna"
@export var uses_dyna_audio: bool = true
@export_range(0, 0.9, 0.05) var camera_height_offset_m: float = 0.0
@export_range(1, 2, 0.05) var camera_distance_scale: float = 1.0

@export_range(1.0, 220.0, 1.0) var max_forward_kmh: float = 65.0
@export_range(1.0, 40.0, 1.0) var max_reverse_kmh: float = 18.0
@export_range(0.1, 15.0, 0.1) var acceleration_mps2: float = 5.2
@export_range(0.1, 30.0, 0.1) var braking_mps2: float = 10.5
@export_range(0.1, 10.0, 0.1) var coast_mps2: float = 2.8
@export_range(10.0, 180.0, 1.0) var steering_degrees_per_second: float = 78.0
@export_range(0.1, 20.0, 0.1) var steering_reference_mps: float = 4.5
@export_range(0.1, 1.0, 0.05) var high_speed_steering_factor: float = 0.5
@export_range(0.1, 20.0, 0.1) var grip_per_second: float = 6.0
@export_range(1.0, 30.0, 0.5) var gravity_mps2: float = 16.0

@export_group("Mass and handling")
@export_range(500, 20000, 10) var empty_mass_kg: float = 1270.0
@export_range(1, 150, 1) var bunch_mass_kg: float = 34.0
# Legacy bunch_mass_kg is the mass of one load unit (fruit, person or luggage).
@export_range(1, 80, 1) var load_capacity_units: int = 6
@export var default_load_units: int = 6
@export var load_can_spill: bool = true
@export var load_positions_m := PackedVector3Array()
@export_range(1, 12, 0.1) var comfort_limit_mps2: float = 5.0
@export_range(0, 5, 1) var door_count: int = 0
@export var door_interlock: bool = false
@export_range(0, 0.2, 0.01) var kneeling_m: float = 0.0
# Optional legal static load ceilings (0 = not specified by the game profile).
@export var max_gross_mass_kg: float = 0.0
@export var max_front_axle_kg: float = 0.0
@export var max_rear_axle_kg: float = 0.0
@export_range(1, 25, 0.1) var steering_response: float = 12.0
@export_range(1, 20, 0.1) var lateral_limit_mps2: float = 10.2
@export_range(1, 10, 0.1) var reverse_acceleration_mps2: float = 3.2
@export_range(0, 1, 0.01) var reverse_delay_s: float = 0.22

@export_group("Load restraints")
@export_range(1, 20, 0.1) var impact_threshold_mps: float = 6.0
@export_range(1, 15, 0.1) var spill_threshold_mps2: float = 7.4
@export_range(0.1, 3, 0.01) var sustained_turn_s: float = 0.48
@export_range(0.1, 5, 0.1) var loss_cooldown_s: float = 1.4

@export_group("Vehicle condition")
@export_range(0, 20, 0.1) var damage_threshold_mps: float = 6.0
@export_range(0.1, 10, 0.1) var damage_percent_per_mps: float = 2.5
@export_range(0.1, 1, 0.05) var damaged_engine_min_factor: float = 0.55

@export_group("Suspension")
@export_range(0, 8, 0.1) var roll_degrees: float = 3.2
@export_range(0, 5, 0.1) var pitch_degrees: float = 1.6
@export_range(2, 20, 0.1) var suspension_rate: float = 13.0
