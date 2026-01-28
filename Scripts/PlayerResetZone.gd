extends Area3D

## Resets the player to a specific position when they enter this zone.
## Useful for "void" zones in platformers.

@export var reset_position: Vector3 = Vector3(0, 5, 0)
@export var reset_velocity: bool = true

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") or body.name == "FPSController":
		body.global_position = reset_position
		
		if reset_velocity and "velocity" in body:
			body.velocity = Vector3.ZERO
