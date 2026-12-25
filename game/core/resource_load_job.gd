class_name ResourceLoadJob
extends RefCounted

var _paths: Array[String] = []
var _failure: String = ""
var progress: float = 0.0
var complete: bool = false

func begin(paths: Array[String]) -> Error:
	if not _paths.is_empty() or paths.is_empty():
		return ERR_INVALID_PARAMETER
	# Validate every input before starting any request.
	for path: String in paths:
		if not ResourceLoader.exists(path, "PackedScene"):
			_failure = path
			return ERR_FILE_NOT_FOUND
	for path: String in paths:
		var error: Error = ResourceLoader.load_threaded_request(path, "PackedScene", false)
		if error != OK:
			var status: int = ResourceLoader.load_threaded_get_status(path)
			if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS and status != ResourceLoader.THREAD_LOAD_LOADED:
				_failure = path
				return error
		_paths.append(path)
	return OK

func poll() -> Error:
	if _paths.is_empty() or not _failure.is_empty():
		return ERR_INVALID_DATA
	var total: float = 0.0
	var loaded_count: int = 0
	for path: String in _paths:
		var report: Array = []
		var status: int = ResourceLoader.load_threaded_get_status(path, report)
		match status:
			ResourceLoader.THREAD_LOAD_LOADED:
				loaded_count += 1
				total += 1.0
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				if not report.is_empty():
					total += clampf(float(report[0]), 0.0, 1.0)
			_:
				_failure = path
				return ERR_CANT_OPEN
	complete = loaded_count == _paths.size()
	# Resource requests equally weighted; not a byte or ETA estimate.
	progress = 1.0 if complete else minf(0.99, total / float(_paths.size()))
	return OK

func packed_scene(path: String) -> PackedScene:
	if not complete or not path in _paths:
		return null
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	_paths.erase(path)
	return scene

# Accepted requests must be consumed, including cancellation/failure. Never
# call the blocking getter while a worker is still loading.
func drain() -> bool:
	for i: int in range(_paths.size()-1,-1,-1):
		var path: String = _paths[i]
		var status: int = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_FAILED:
			ResourceLoader.load_threaded_get(path)
		_paths.remove_at(i)
	return _paths.is_empty()
