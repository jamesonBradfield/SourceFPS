class_name InputHandler
extends Node

## Captures raw input and converts it into a UserCmd resource.
## Handles Mouse Look, WASD, and Actions.

var _mouse_delta: Vector2 = Vector2.ZERO
var _pitch: float = 0.0
@export var sensitivity: float = 0.003
var input_device_id: int = -2

# Track button states for specific devices
var _action_state: Dictionary = {
	"jump": false,
	"crouch": false
}

func _ready() -> void:
	# Ensure we receive input events
	set_process_unhandled_input(true)

func _unhandled_input(event: InputEvent) -> void:
	# Device Filtering
	if input_device_id != -2:
		# If specific controller, ignore others. Allow Keyboard (-1) only if device_id is -1?
		# Logic: If input_device_id >= 0, we strictly want that controller.
		if input_device_id >= 0 and event.device != input_device_id:
			return
			
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			# Only process mouse if device_id is generic or specifically keyboard (-1 implied)
			if input_device_id < 0:
				_mouse_delta += event.relative

	# Track Actions State per device
	if event.is_action("jump"):
		_action_state["jump"] = event.is_pressed()
	if event.is_action("crouch"):
		_action_state["crouch"] = event.is_pressed()

func fetch_command(current_yaw: float) -> UserCmd:
	var cmd = UserCmd.new()
	cmd.timestamp = Time.get_ticks_msec() / 1000.0
	
	var stick_look := Vector2.ZERO
	var input_vector := Vector2.ZERO
	var jump_pressed := false
	var crouch_pressed := false
	
	if input_device_id >= 0:
		# --- SPECIFIC CONTROLLER MODE ---
		# Poll raw axes for the specific device
		var look_x = Input.get_joy_axis(input_device_id, JOY_AXIS_RIGHT_X)
		var look_y = Input.get_joy_axis(input_device_id, JOY_AXIS_RIGHT_Y)
		stick_look = _apply_deadzone(Vector2(look_x, look_y), 0.2)
		
		var move_x = Input.get_joy_axis(input_device_id, JOY_AXIS_LEFT_X)
		var move_y = Input.get_joy_axis(input_device_id, JOY_AXIS_LEFT_Y)
		input_vector = _apply_deadzone(Vector2(move_x, move_y), 0.2)
		
		# Use tracked action states
		jump_pressed = _action_state["jump"]
		crouch_pressed = _action_state["crouch"]
		
	else:
		# --- GLOBAL / KBM MODE ---
		stick_look = Input.get_vector("look_left", "look_right", "look_up", "look_down")
		input_vector = Input.get_vector("left", "right", "up", "down")
		jump_pressed = Input.is_action_pressed("jump")
		crouch_pressed = Input.is_action_pressed("crouch")

	# 1. Look Angles
	var stick_look_sensitivity = 3.0
	var look_delta = _mouse_delta + (stick_look * stick_look_sensitivity * 10.0)
	
	_pitch -= look_delta.y * sensitivity
	_pitch = clampf(_pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	
	var new_yaw = current_yaw - (look_delta.x * sensitivity)
	
	cmd.look_angle = Vector2(new_yaw, _pitch)
	_mouse_delta = Vector2.ZERO
	
	# 2. Movement
	var aim_basis = Basis.from_euler(Vector3(0, new_yaw, 0))
	cmd.wish_dir = aim_basis * Vector3(input_vector.x, 0, input_vector.y)
	
	# 3. Actions
	cmd.jump = jump_pressed
	cmd.crouch = crouch_pressed
	
	return cmd

func _apply_deadzone(input: Vector2, deadzone: float) -> Vector2:
	if input.length() < deadzone:
		return Vector2.ZERO
	return input.normalized() * ((input.length() - deadzone) / (1 - deadzone))

