class_name HudExample
extends Resource

# Presentation fixture only; not a save, mission, damage or physics model.
@export var mission: String = "Entrega los plátanos"
@export var distance_km: float = 1.4
@export var reward_eur: int = 180
@export var remaining_seconds: int = 168
@export_range(0, 100) var vehicle_percent: int = 86
@export_range(0, 100) var cargo_percent: int = 72
@export var weight_kg: int = 72
@export var capacity_kg: int = 100
@export var preview_speed_kmh: int = 48
@export var preview_rpm: float = 3.2
@export var preview_gear: int = 3
@export var preview_tilt_deg: int = 18
@export var preview_temperature_c: int = 88
@export var preview_next_turn_m: int = 80
@export var preview_speed_limit: int = 40
@export var preview_lost_kg: int = 3
