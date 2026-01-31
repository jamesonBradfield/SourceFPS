class_name InputHandler
extends Node

## Captures raw input and converts it into a UserCmd resource.
## Handles Mouse Look, WASD, and Actions.

var _mouse_delta: Vector2 = Vector2.ZERO
var _pitch: float = 0.0
@export var sensitivity: float = 0.003

func _ready() -> void:
	# Ensure we receive input events
	set_process_unhandled_input(true)
	# Default to captured mode if authority (handled in controller usually, but good to have)
	# Input.mouse_mode = Input.MOUSE_MODE_CAPTURED 

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse_delta += event.relative

func fetch_command(current_yaw: float) -> UserCmd:
	var cmd = UserCmd.new()
	cmd.timestamp = Time.get_ticks_msec() / 1000.0
	
	# 1. Look Angles
	# Apply mouse delta to pitch (internal state)
	_pitch -= _mouse_delta.y * sensitivity
	_pitch = clampf(_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	
	# Apply mouse delta to yaw (relative to current body yaw)
	# Note: We return the *absolute* target yaw for this frame.
	var new_yaw = current_yaw - (_mouse_delta.x * sensitivity)
	
	cmd.look_angle = Vector2(new_yaw, _pitch)
	_mouse_delta = Vector2.ZERO # Consume delta
	
	# 2. Movement (Wish Dir)
	# Capture WASD (local space)
	var input_vector = Input.get_vector("left", "right", "up", "down")
	
	# Convert to Global Basis (relative to Camera/Look Yaw)
	var aim_basis = Basis.from_euler(Vector3(0, new_yaw, 0))
	cmd.wish_dir = aim_basis * Vector3(input_vector.x, 0, input_vector.y)
	
	# 3. Actions
	cmd.jump = Input.is_action_pressed("jump")
	cmd.crouch = Input.is_action_pressed("crouch")
	
	return cmd
