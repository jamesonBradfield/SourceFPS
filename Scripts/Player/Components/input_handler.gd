class_name InputHandler
extends Node

## Captures raw input and converts it into a UserCmd resource.
## Handles Mouse Look, WASD, and Actions.
##
## Device ID Semantics:
##   -2 = Global/Auto: Reads ALL input sources (legacy fallback, causes bleed)
##   -1 = Keyboard/Mouse ONLY: Ignores joystick axes entirely
##   0+ = Specific controller ID: Reads only that joystick + ignores KB/Mouse

var _mouse_delta: Vector2 = Vector2.ZERO
var _pitch: float = 0.0
@export var sensitivity: float = 0.003
var input_device_id: int = -2
var auto_jump: int = 0

# Track button states for specific devices
var _action_state: Dictionary = {
	"jump": false,
	"crouch": false
}

func _ready() -> void:
	# Ensure we receive input events
	set_process_unhandled_input(true)

func _unhandled_input(event: InputEvent) -> void:
	# --- DEVICE FILTERING ---
	# Specific Controller Mode (0+): Only accept events from that device
	if input_device_id >= 0:
		if event.device != input_device_id:
			return
	
	# Keyboard/Mouse Only Mode (-1): Reject joystick events entirely
	elif input_device_id == -1:
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			return
	
	# Global/Auto Mode (-2): Accept everything (legacy, causes bleed)
	# No filtering needed
	
	# --- MOUSE MOTION ---
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			# Process mouse for keyboard mode (-1) or global mode (-2)
			if input_device_id < 0:
				_mouse_delta += event.relative

	# --- ACTION TRACKING ---
	# Track button states for device-filtered actions
	if event.is_action("jump"):
		_action_state["jump"] = event.is_pressed()
	if event.is_action("crouch"):
		_action_state["crouch"] = event.is_pressed()

func fetch_command(current_yaw: float) -> UserCmd:
	var cmd := UserCmd.new()
	cmd.timestamp = Time.get_ticks_msec() / 1000.0
	
	var stick_look := Vector2.ZERO
	var input_vector := Vector2.ZERO
	var jump_pressed := false
	var crouch_pressed := false
	
	if input_device_id >= 0:
		# --- SPECIFIC CONTROLLER MODE (Device 0, 1, 2, ...) ---
		# Poll raw axes for the specific device only
		var look_x := Input.get_joy_axis(input_device_id, JOY_AXIS_RIGHT_X)
		var look_y := Input.get_joy_axis(input_device_id, JOY_AXIS_RIGHT_Y)
		stick_look = _apply_deadzone(Vector2(look_x, look_y), 0.2)
		
		var move_x := Input.get_joy_axis(input_device_id, JOY_AXIS_LEFT_X)
		var move_y := Input.get_joy_axis(input_device_id, JOY_AXIS_LEFT_Y)
		input_vector = _apply_deadzone(Vector2(move_x, move_y), 0.2)
		
		# Use tracked action states (filtered by device in _unhandled_input)
		jump_pressed = _action_state["jump"]
		crouch_pressed = _action_state["crouch"]
		
	elif input_device_id == -1:
		# --- KEYBOARD/MOUSE ONLY MODE ---
		# NO stick look - mouse handled in _unhandled_input
		# Use action-based movement (WASD) without any joystick contribution
		input_vector = Input.get_vector("left", "right", "up", "down")
		jump_pressed = Input.is_action_pressed("jump")
		crouch_pressed = Input.is_action_pressed("crouch")
		
	else:
		# --- GLOBAL/AUTO MODE (device_id == -2, legacy fallback) ---
		# WARNING: This reads ALL devices and causes input bleed in multiplayer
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

