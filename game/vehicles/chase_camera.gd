class_name ChaseCamera
extends Node3D

@export_range(1.0, 20.0, 0.5) var follow_rate: float = 6.0
var _target: VehicleDrive

func follow(target: VehicleDrive) -> void:
	_target = target
	snap_to_target()

func snap_to_target() -> void:
	if not is_instance_valid(_target):
		return
	var pose: Transform3D = _target.vehicle_transform()
	global_position = pose.origin
	global_rotation.y = pose.basis.get_euler().y

func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var pose: Transform3D = _target.vehicle_transform()
	var weight: float = 1.0 - exp(-follow_rate * delta)
	global_position = global_position.lerp(pose.origin, weight)
	global_rotation.y = lerp_angle(global_rotation.y, pose.basis.get_euler().y, weight)
