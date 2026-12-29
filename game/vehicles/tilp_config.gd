class_name TilpConfig
extends VehicleConfig
## Coordinates in metres from the rear axle, forward along -Z. The quoted
## 2.76 + 6.08 + 3.30 totals 12.14 m. Allocate the missing 4 cm to the rear
## to close the 12.18 m envelope. Both tracks are estimates for this block.

@export_group("Envelope")
@export var length_m: float = 12.18
@export var width_m: float = 2.55
@export var height_m: float = 3.37
@export var front_overhang_m: float = 2.76
@export var rear_overhang_m: float = 3.34
@export var front_track_m: float = 2.08
@export var rear_track_m: float = 1.86
@export var tyre_width_m: float = 0.295
@export var tyre_diameter_m: float = 1.0435
## Kerb to kerb at the outer front tyre. The axle-centre radius is
## sqrt(((D - tyre_width)/2)^2 - wheelbase^2) - front_track/2.
## Inner wheel 42.73°, bicycle 38.58°. The body corners sweep farther.
@export var outer_diameter_m: float = 21.46

@export_group("Diesel and transmission")
@export var rated_power_kw: float = 220.0
## Estimated shift, retarder and rolling losses. Gear ratios are a game
## calibration for a six-speed GO190 with an assumed final drive of 3.36.
@export var shift_time_s: float = 0.48
@export var retarder_force_n: float = 6500.0
@export var rolling_coefficient: float = 0.009

@export_group("Reference only")
@export var engine_model: String = "OM936"
@export var displacement_l: float = 7.7
@export var gearbox_model: String = "GO190"
@export var tyre_code: String = "295/80R22.5"
@export var luggage_volume_m3: float = 5.2
@export var tank_capacity_l: float = 340.0
@export var consumption_l_per_100km: float = 28.0
@export var destination_text: String = "TILP"

## Empty yaw inertia estimated as m(L² + W²)/12. The parallel-axis theorem
## adds occupied point masses about the current CG. The 51 coordinates are
## a load estimate only (13 rows, 0.77 m pitch, rear row of three, 1.58 m
## seated CG). Fill from the middle outwards so every load respects the axles.
func yaw_inertia(occupied: PackedByteArray, cg: Vector3) -> float:
	var offset: Vector3 = physical.empty_centre_m - cg
	var inertia: float = physical.yaw_inertia_kg_m2
	inertia += empty_mass_kg * (offset.x * offset.x + offset.z * offset.z)
	for slot: int in range(mini(occupied.size(), load_positions_m.size())):
		if occupied[slot]:
			offset = load_positions_m[slot] - cg
			inertia += bunch_mass_kg * (offset.x * offset.x + offset.z * offset.z)
	return inertia
