extends Area3D

## Resets the player to a specific position when they enter this zone.
## Useful for "void" zones in platformers.

@export var reset_position: Vector3 = Vector3(0, 5, 0)
@export var reset_velocity: bool = true
@export var sound_restart: AudioStream

signal player_died(pos: Vector3)

var _audio: AudioStreamPlayer

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_audio = AudioStreamPlayer.new()
	add_child(_audio)

func _on_body_entered(body: Node3D) -> void:
	# Only trigger for local player (Authority)
	if not body.is_multiplayer_authority(): return
	
	if body.is_in_group("player") or body.name == "FPSController":
		var death_pos = body.global_position
		
		# Log Death Event if possible
		if body.has_method("handle_death"):
			body.handle_death(death_pos)
			
		emit_signal("player_died", death_pos)
		
		body.global_position = reset_position
		
		if reset_velocity and "velocity" in body:
			body.velocity = Vector3.ZERO
			
		if sound_restart:
			_audio.stream = sound_restart
			_audio.play()
		
		# Notify PhysicsTweaker for A/B Tuning
		var tweaker = get_tree().root.find_child("PhysicsTweaker", true, false)
		if tweaker and tweaker.has_method("notify_reset"):
			tweaker.notify_reset()
