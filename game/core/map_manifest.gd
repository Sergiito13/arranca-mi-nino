class_name MapManifest
extends Resource

const CONTRACT_VERSION: int = 1

@export var contract_version: int = CONTRACT_VERSION
@export var map_id: StringName = &""
@export var is_geographic: bool = false
@export var origin_declared: bool = false
@export var origin_label: String = ""
@export var origin_latitude_deg: float = 0.0
@export var origin_longitude_deg: float = 0.0
@export var origin_elevation_m: float = 0.0
@export var origin_elevation_datum: String = ""
# Source distance in metres multiplied by this uniform factor gives game metres.
@export var scale_factor: float = 1.0
@export var source_credits: PackedStringArray = PackedStringArray()

func validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if contract_version != CONTRACT_VERSION:
		errors.append("Unsupported map contract version")
	if String(map_id).is_empty() or origin_label.strip_edges().is_empty():
		errors.append("Map ID and origin label are required")
	if not is_finite(scale_factor) or scale_factor <= 0.0 or scale_factor > 1.0:
		errors.append("Scale factor must be in (0, 1]")
	if is_geographic:
		if not origin_declared or not is_finite(origin_latitude_deg) or absf(origin_latitude_deg) > 90.0 or not is_finite(origin_longitude_deg) or absf(origin_longitude_deg) > 180.0:
			errors.append("Geographic map requires a valid declared WGS84 origin")
		if not is_finite(origin_elevation_m) or origin_elevation_datum.strip_edges().is_empty():
			errors.append("Geographic origin requires elevation and datum")
		if source_credits.is_empty():
			errors.append("Geographic map requires source credits")
		for credit: String in source_credits:
			if credit.strip_edges().is_empty():
				errors.append("Source credits cannot be blank")
	elif origin_declared:
		errors.append("Synthetic map must not claim a geographic origin")
	return errors
