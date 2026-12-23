class_name VehicleConfig
extends Resource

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
