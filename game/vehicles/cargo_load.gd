extends RefCounted
## Six bed positions, in pairs from the cab to the tailgate. Local +X is right.
signal lost(slot: int, side: float)
signal restored
signal load_changed

const CAPACITY: int = 6
var _occupied := PackedByteArray()
var _capacity: int = CAPACITY
var _default_count: int = CAPACITY
var _turn_seconds: float = 0.0
var _cooldown: float = 0.0

func _init() -> void:
	reset()

func configure(capacity: int, initial_count: int) -> void:
	_capacity = clampi(capacity, 1, 80)
	_default_count = clampi(initial_count, 0, _capacity)
	reset()

func capacity() -> int:
	return _capacity

func count() -> int:
	return _occupied.count(1)

func occupied_slots() -> PackedByteArray:
	return _occupied.duplicate()

func is_occupied(slot: int) -> bool:
	return slot >= 0 and slot < _capacity and _occupied[slot] == 1

## Loading/unloading in a depot does not produce impact or falling bodies.
func set_count(value: int) -> void:
	_occupied.resize(_capacity)
	for slot: int in range(_capacity):
		_occupied[slot] = int(slot < clampi(value, 0, _capacity))
	_turn_seconds = 0.0
	_cooldown = 0.0
	load_changed.emit()

func reset() -> void:
	_occupied.resize(_capacity)
	for slot: int in range(_capacity):
		_occupied[slot] = int(slot < _default_count)
	_turn_seconds = 0.0
	_cooldown = 0.0
	restored.emit()

func advance(delta: float, config: VehicleConfig, lateral_mps2: float, impact_mps: float) -> void:
	if not config.load_can_spill:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown > 0.0 or count() == 0:
		return
	# Signed dwell prevents a slalom of short steering corrections adding up.
	if absf(lateral_mps2) >= config.spill_threshold_mps2:
		if _turn_seconds * lateral_mps2 < 0:
			_turn_seconds = 0.0
		_turn_seconds += signf(lateral_mps2) * delta
	else:
		_turn_seconds = move_toward(_turn_seconds, 0.0, 3.0 * delta)
	if impact_mps < config.impact_threshold_mps and absf(_turn_seconds) < config.sustained_turn_s:
		return
	# A turn throws the outer bunch first. On a head-on hit alternate sides.
	var right: bool = lateral_mps2 < 0.0 if absf(lateral_mps2) > 0.5 else count() % 2 == 0
	for column: int in [int(right), int(not right)]:
		for slot: int in range(_capacity - 1 - int((_capacity - 1) % 2 != column), -1, -2):
			if _occupied[slot] == 0:
				continue
			_occupied[slot] = 0
			_turn_seconds = 0.0
			_cooldown = config.loss_cooldown_s
			lost.emit(slot, 1.0 if column == 1 else -1.0)
			return
