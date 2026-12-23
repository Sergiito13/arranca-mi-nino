extends Node

# No audio asset is included yet; one master-volume control for future CC0 audio.
var master_volume: float = 1.0

func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	var bus: int = AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, master_volume == 0.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.001)))
