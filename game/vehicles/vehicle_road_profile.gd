class_name VehicleRoadProfile
extends Resource
## Advanced road/endurance calibration, separate from the proven 41-field profile.
enum Surface { AUTO, ASPHALT, DIRT, GRAVEL, PICON, ICE }

@export_group("Obstacles and geometry")
@export_range(0.01, 0.4, 0.01) var curb_height_m: float = 0.16
@export_range(1, 35, 0.5) var curb_safe_kmh: float = 11.0
@export_range(5, 65, 1) var approach_degrees: float = 32.0
@export_range(5, 65, 1) var departure_degrees: float = 28.0
# Real attack/departure angles describe abrupt transitions, not a steady hill.
@export var geometry_angles_are_transition_limits: bool = false
@export_range(5, 70, 1) var breakover_degrees: float = 30.0
@export_range(0.05, 0.8, 0.01) var wading_depth_m: float = 0.28
## FL, FR, RL, RR; multiplies axle travel, not the collision mesh.
@export var wheel_travel_scale := Vector4.ONE
@export_range(3, 60, 1) var wheel_rebound_rate: float = 32.0
@export_range(0.25, 2, 0.05) var wheel_damping: float = 1.0

@export_group("Adhesion and weather")
@export var gravel_grip := Vector2(0.72, 0.63)
@export var picon_grip := Vector2(0.56, 0.49)
@export var ice_grip := Vector2(0.27, 0.21)
@export_range(0.001, 0.025, 0.001) var aquaplaning_depth_m: float = 0.004
@export_range(15, 120, 1) var aquaplaning_kmh: float = 47.0
@export_range(0.1, 1, 0.01) var aquaplaning_grip: float = 0.40
@export_range(0.2, 10, 0.1) var gust_period_s: float = 2.8
@export_range(0, 3, 0.05) var gust_response: float = 1.0
@export_range(10, 75, 1) var rollover_degrees: float = 53.0
@export_range(0.1, 1, 0.05) var rollover_lateral_weight: float = 1.0
@export_range(0.1, 2, 0.05) var rollover_dwell_s: float = 0.65

@export_group("Thermal and clutch")
@export_range(1000, 100000, 100) var brake_heat_capacity_j_c: float = 3000.0
@export_range(0.001, 0.15, 0.001) var brake_cooling_rate: float = 0.012
@export_range(60, 350, 5) var brake_fade_start_c: float = 145.0
@export_range(100, 600, 5) var brake_fade_full_c: float = 240.0
@export_range(0.05, 3, 0.05) var engine_heat_c_s: float = 0.42
@export_range(0.001, 0.15, 0.001) var engine_cooling_rate: float = 0.022
@export_range(90, 150, 1) var engine_derate_start_c: float = 110.0
@export_range(100, 180, 1) var engine_derate_full_c: float = 135.0
@export_range(0, 0.1, 0.001) var clutch_wear_per_s: float = 0.003

@export_group("Damage and service")
## Front, side, underbody, bed. Multipliers applied to existing impact damage.
@export var zone_damage_scale := Vector4(1.0, 1.0, 1.25, 1.0)
@export_range(1, 25, 0.5) var puncture_impact_mps: float = 8.0
@export_range(5, 40, 1) var puncture_max_kmh: float = 22.0
@export_range(0.1, 1, 0.05) var puncture_grip: float = 0.60
@export_range(-15, 15, 0.5) var engine_noise_offset_db: float = 0.0
@export_range(0, 5, 0.1) var load_noise_db: float = 1.5

@export_group("Towing and gradients")
@export_range(0, 8000, 10) var tow_braked_kg: float = 2200.0
@export_range(0, 750, 10) var tow_unbraked_kg: float = 750.0
@export_range(0, 2, 0.05) var tow_drag_mps2: float = 0.35
@export_range(0.05, 1, 0.01) var maximum_grade_empty: float = 0.42
@export_range(0.05, 1, 0.01) var maximum_grade_loaded: float = 0.30
@export_range(0.01, 0.4, 0.01) var rollback_grade: float = 0.12
@export_range(0.5, 8, 0.1) var rollback_accel: float = 3.0

@export_group("Cargo drift")
@export_range(0.1, 3, 0.05) var cargo_drift_delay_s: float = 0.8
@export_range(0, 0.5, 0.01) var cargo_drift_rate_m_s: float = 0.06
@export_range(0, 0.3, 0.01) var cargo_drift_limit_m: float = 0.12
