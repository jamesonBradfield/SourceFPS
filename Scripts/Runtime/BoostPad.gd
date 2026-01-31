extends Area3D

@export var boost_force: float = 15.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	# Only trigger for local player (Authority)
	if not body.is_multiplayer_authority(): return
	
	if body is CharacterBody3D:
		var boost_dir = -global_transform.basis.z # Forward
		body.velocity += boost_dir * boost_force
		# Add vertical pop
		body.velocity.y = max(body.velocity.y, 5.0)
		if body.has_signal("successful_bhop"):
			body.emit_signal("successful_bhop", body.velocity.length())
