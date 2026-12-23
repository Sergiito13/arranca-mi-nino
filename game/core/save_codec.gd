class_name SaveCodec
extends RefCounted

const VERSION: int = 1
const MAX_COUNTER: int = 2147483647
const MAX_BYTES: int = 4096

static func defaults() -> Dictionary:
	return {"version": VERSION, "money": 0, "delivered_bananas": 0}

static func _integer_in_range(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	return is_finite(number) and number >= 0.0 and number <= MAX_COUNTER and floor(number) == number

static func validate(payload: Variant) -> Dictionary:
	if not payload is Dictionary:
		return {}
	var input: Dictionary = payload
	if not _integer_in_range(input.get("version")) or input.get("version") != VERSION:
		return {}
	for key: String in ["money", "delivered_bananas"]:
		if not _integer_in_range(input.get(key)):
			return {}
	return {"version": VERSION, "money": int(input["money"]), "delivered_bananas": int(input["delivered_bananas"])}

static func decode(raw: String) -> Dictionary:
	if raw.to_utf8_buffer().size() > MAX_BYTES:
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(raw) != OK:
		return {}
	return validate(parser.data)

static func encode(payload: Dictionary) -> String:
	var data: Dictionary = validate(payload)
	if data.is_empty():
		return ""
	return JSON.stringify(data)
