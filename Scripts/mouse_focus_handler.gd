extends Node


var paused : bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DisplayServer.window_move_to_foreground()

func _process(_delta: float) -> void:
	if not Input.is_action_just_pressed("escape"):
		return
	
	paused = !paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
