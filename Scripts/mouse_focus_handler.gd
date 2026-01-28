extends Node


var paused : bool = false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DisplayServer.window_move_to_foreground()

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("escape"):
		if paused == true:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			paused = false
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			paused = true
