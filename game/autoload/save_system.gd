extends Node

const SAVE_PATH: String = "user://save_v1.json"

# No automated writes in phase 0. Callers must explicitly request a save.
func load_progress() -> Dictionary:
	return SaveStore.read(SAVE_PATH)

func save_progress(data: Dictionary) -> Error:
	return SaveStore.write(SAVE_PATH, data)
