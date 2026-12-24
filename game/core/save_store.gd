class_name SaveStore
extends RefCounted

# Only this application's user storage, never the source tree or arbitrary host files.
static func _valid_path(path: String) -> bool:
	return path.begins_with("user://") and not path.contains("..") and path.ends_with(".json")

static func read(path: String) -> Dictionary:
	if not _valid_path(path) or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > SaveCodec.MAX_BYTES:
		return {}
	return SaveCodec.decode(file.get_as_text())

static func write(path: String, data: Dictionary) -> Error:
	var encoded: String = SaveCodec.encode(data)
	if not _valid_path(path) or encoded.is_empty():
		return ERR_INVALID_DATA
	# Write the complete new record before replacing the previous valid record.
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(encoded)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary, path)
