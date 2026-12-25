class_name PerformanceMetrics
extends RefCounted

# Driver data is optional and device-wide, not a per-game measurement.
const GPU_INTERVAL: float = 3.0
const QUERY: PackedStringArray = [
	"--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total",
	"--format=csv,noheader,nounits",
]

static func nvidia_tool() -> String:
	var candidates: PackedStringArray = []
	if OS.get_name() == "Windows":
		var system_root: String = OS.get_environment("SystemRoot")
		if not system_root.is_empty():
			candidates.append(system_root.path_join("System32/nvidia-smi.exe"))
		var program_files: String = OS.get_environment("ProgramFiles")
		if not program_files.is_empty():
			candidates.append(program_files.path_join("NVIDIA Corporation/NVSMI/nvidia-smi.exe"))
	elif OS.get_name() == "Linux":
		candidates = ["/usr/bin/nvidia-smi", "/usr/local/bin/nvidia-smi"]
	for path: String in candidates:
		if FileAccess.file_exists(path):
			return path
	return ""

static func read_nvidia(executable: String, adapter: String) -> Dictionary:
	var output: Array = []
	if OS.execute(executable, QUERY, output, false, false) != 0 or output.is_empty():
		return {}
	return parse_nvidia(str(output[0]), adapter)

static func parse_nvidia(raw: String, adapter: String) -> Dictionary:
	var rows: Array[Dictionary] = []
	for line: String in raw.split("\n", false):
		var parts: PackedStringArray = line.split(",")
		if parts.size() != 5 or parts[0].strip_edges().is_empty():
			continue
		var temperature: int = _number(parts[1], 150)
		var usage: int = _number(parts[2], 100)
		var used: int = _number(parts[3], 1048576)
		var total: int = _number(parts[4], 1048576)
		if total <= 0 or used > total:
			used = -1
			total = -1
		var row: Dictionary = {
			"name": parts[0].strip_edges(), "temperature": temperature,
			"usage": usage, "used_mib": used, "total_mib": total,
		}
		rows.append(row)
		if not adapter.is_empty() and adapter.to_lower().contains(str(row["name"]).to_lower()):
			return row
	# A single NVIDIA device can still be displayed on a hybrid laptop.
	# Do not choose arbitrarily when several devices are present.
	return rows[0] if rows.size() == 1 else {}

static func _number(raw: String, maximum: int) -> int:
	var value: String = raw.strip_edges()
	if not value.is_valid_int():
		return -1
	var number: int = value.to_int()
	return number if number >= 0 and number <= maximum else -1

static func physical_ram(memory: Dictionary) -> String:
	var physical: int = int(memory.get("physical", -1))
	var available: int = int(memory.get("available", -1))
	# Windows may report available virtual/commit memory, exceeding physical RAM.
	if available < 0 or available > physical:
		available = int(memory.get("free", -1))
	if physical <= 0 or available < 0 or available > physical:
		return TranslationServer.translate(GameText.PERF_UNKNOWN)
	return "%.1f / %.1f GiB" % [float(physical - available) / 1073741824.0, float(physical) / 1073741824.0]
