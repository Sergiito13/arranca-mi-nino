class_name VehicleConfig
extends Resource

@export var physical: VehiclePhysicalProfile = VehiclePhysicalProfile.new()

@export_range(1.0, 150.0, 1.0) var max_forward_kmh: float = 65.0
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
@export_range(500, 3000, 10) var empty_mass_kg: float = 1270.0
@export_range(1, 60, 1) var bunch_mass_kg: float = 34.0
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
