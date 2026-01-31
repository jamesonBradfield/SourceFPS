class_name UserCmd
extends Resource

## The Data Contract for Player Input.
## Represents a single frame of player intent.

@export var wish_dir: Vector3 = Vector3.ZERO
@export var look_angle: Vector2 = Vector2.ZERO # x=yaw, y=pitch
@export var jump: bool = false
@export var crouch: bool = false
@export var timestamp: float = 0.0

func is_empty() -> bool:
	return wish_dir == Vector3.ZERO and not jump and not crouch
