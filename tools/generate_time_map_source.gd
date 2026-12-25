extends SceneTree
## Optional offline import. Only normalized survey products enter the repository.
const TARGET := "res://game/world/subida_al_time/"
const REVIEW := "res://.time-review/"
const GEO := REVIEW + "geodata/"
var failed := false

func _initialize() -> void:
	var source: Dictionary = read_data(GEO + "normalized_map.json")
	var survey: Dictionary = read_data(REVIEW + "photo-survey/typed-observations.json")
	var points: Array = read_data(GEO + "photo_points.json")
	var widths: Dictionary = source.get("road_widths", {})
	if FileAccess.file_exists(GEO + "road_widths.json"):
		widths = read_data(GEO + "road_widths.json")
	if source.get("version") != 2 or points.size() < 104 or survey.get("records", []).size() < 104:
		push_error("Missing normalized v2 input or survey")
		quit(1)
		return
	var photos: Array = []
	for i: int in range(104):
		var photo: Dictionary = points[i]
		var note: Dictionary = survey.records[i]
		if str(photo.id) != str(note.id) or int(photo.index) != i:
			push_error("Inconsistent photo ID at %d" % i)
			quit(1)
			return
		photos.append({"index": i, "id": str(photo.id), "chainage_m": photo.chainage_m,
			"left": note.uphill_left_features, "right": note.uphill_right_features,
			"landmarks": note.road_and_landmarks_features})
	for key: String in ["photo_points", "road_widths"]:
		source.erase(key)
	source.sources.osm.query = FileAccess.get_file_as_string(GEO + "osm_query.txt").strip_edges()
	source.sources.osm.erase("query_file")
	source.sources.ortho = {"provider": widths.get("source", "unavailable"),
		"service": "https://www.ign.es/wms-inspire/pnoa-ma", "date": "2026-12-24", "pixel_m": 0.2}
	source.sources.mapillary = {"license": "CC BY-SA 4.0", "date": "2025-12",
		"url": "https://www.mapillary.com/app/?pKey=<id>", "reference": "survey.json"}
	if not widths.is_empty():
		source.limitations[0] = "OSM widths untagged. Approximate PNOA sections in road_widths.json. Deck elevation estimated between approaches."
	for key: String in ["terrain", "horizon", "buildings", "osm_features", "cultivos"]:
		write_data(key + ".json", source[key])
		source.erase(key)
	write_data("manifiesto-mapa.json", source)
	write_data("road_widths.json", widths, "  ")
	write_data("survey.json", photos, "  ")
	print("Time v2: %s road samples, %d references, %d width stations" % [
		str(source.road_points.size()), photos.size(), widths.get("measurements", []).size()])
	quit(1 if failed else 0)

func read_data(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func write_data(file: String, data: Variant, indent := "") -> void:
	var output := FileAccess.open(TARGET + file, FileAccess.WRITE)
	if output == null:
		push_error("Cannot write " + file)
		failed = true
		return
	output.store_string(JSON.stringify(data, indent, false) + "\n")
	output.close()
