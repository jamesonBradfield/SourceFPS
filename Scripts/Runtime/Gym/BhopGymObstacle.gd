extends Resource
class_name BhopGymObstacle

@export var chance: float = 0.2

func spawn(_anchor: Node3D, _rng: RandomNumberGenerator, _platform_size: Vector3) -> void:
	push_error("GymObstacle.spawn() not implemented")
