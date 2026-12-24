class_name VideoConfig
extends RefCounted

const VERSION: int = 1
const MAX_BYTES: int = 4096
const RESOLUTIONS: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const FPS_LIMITS: Array[int] = [30, 60, 120, 0]
const MIN_BRIGHTNESS: int = 40
const MAX_BRIGHTNESS: int = 100

static func defaults() -> Dictionary:
	return {"version": VERSION, "mode": 0, "resolution": 1, "quality": 2, "vsync": true, "fps": 60, "brightness": 100}

static func _integer_between(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	return is_finite(number) and number >= low and number <= high and floor(number) == number

static func validate(payload: Variant) -> Dictionary:
	if not payload is Dictionary:
		return {}
	var data: Dictionary = payload
	if not _integer_between(data.get("version"), VERSION, VERSION):
		return {}
	if not _integer_between(data.get("mode"), 0, 1) or not _integer_between(data.get("resolution"), 0, RESOLUTIONS.size() - 1):
		return {}
	if not _integer_between(data.get("quality"), 0, 2) or not data.get("vsync") is bool:
		return {}
	if not _integer_between(data.get("fps"), 0, 120) or not int(data["fps"]) in FPS_LIMITS:
		return {}
	if not _integer_between(data.get("brightness"), MIN_BRIGHTNESS, MAX_BRIGHTNESS):
		return {}
	return {"version": VERSION, "mode": int(data["mode"]), "resolution": int(data["resolution"]), "quality": int(data["quality"]), "vsync": bool(data["vsync"]), "fps": int(data["fps"]), "brightness": int(data["brightness"])}

static func _valid_path(path: String) -> bool:
	return path.begins_with("user://") and not path.contains("..") and path.ends_with(".json")

static func read(path: String) -> Dictionary:
	if not _valid_path(path) or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	return validate(parser.data)

static func write(path: String, data: Dictionary) -> Error:
	var validated: Dictionary = validate(data)
	if validated.is_empty() or not _valid_path(path):
		return ERR_INVALID_DATA
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(validated))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary, path)
