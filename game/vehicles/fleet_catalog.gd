class_name FleetCatalog
extends RefCounted
## Editor/test entry point; no new menu, save file or mission is introduced.
const SCENES := {
	&"dyna": "res://game/vehicles/white_truck.tscn",
	&"bus_tilp_1a1": "res://game/vehicles/bus_tilp_1a1.tscn",
	&"bus_tilp": "res://game/vehicles/bus_tilp.tscn",
	&"lancia_037": "res://game/vehicles/lancia_037.tscn",
	&"corsa_cicar": "res://game/vehicles/corsa_cicar.tscn",
}

static func scene_for(id: StringName) -> PackedScene:
	var path: String = SCENES.get(id, "")
	return load(path) as PackedScene if not path.is_empty() else null
