class_name UserCmd
extends Resource

## The Data Contract for Player Input.
## Represents a single frame of player intent.
## Can be generated from Input, Network, or Replay.

@export var wish_dir: Vector3 = Vector3.ZERO
@export var look_angle: Vector2 = Vector2.ZERO # x=yaw, y=pitch
@export var move_input: Vector2 = Vector2.ZERO
@export var look_input: Vector2 = Vector2.ZERO # Mouse/Stick delta

# Button States
@export var jump_pressed: bool = false
@export var jump_held: bool = false
@export var crouch_toggled: bool = false

# Helpers for serialization/debugging
func _to_string() -> String:
	return "Cmd(dir=%s, look=%s, jump=%s/%s)" % [wish_dir, look_angle, jump_pressed, jump_held]
