class_name InputHandler
extends Node

## Handles input parsing and generates UserCmd resources.
## Supports Keyboard/Mouse and Joypad specific filtering.

enum AutoJumpMode { OFF, HOLD, ALWAYS }

@export var input_device_id: int = -2 # -2=All, -1=KbMouse, 0+=Joypad ID
@export var auto_jump: AutoJumpMode = AutoJumpMode.OFF

# State tracking
var _action_state_prev: Dictionary = {}
var _mouse_delta: Vector2 = Vector2.ZERO

func _ready() -> void:
	# Ensure we receive input events
	set_process_unhandled_input(true)

func _unhandled_input(event: InputEvent) -> void:
	if input_device_id >= 0: return # Joypad mode ignores mouse
	
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse_delta += event.relative

func fetch_command(current_transform: Transform3D) -> UserCmd:
	# 1. Gather Raw Input
	var move_input = _get_input_vector("left", "right", "up", "down")
	var look_stick = _get_input_vector("look_left", "look_right", "look_up", "look_down")
	
	# Combine Mouse + Stick for Look Input
	# Note: Sensitivity is usually applied in the controller/camera, 
	# but we pass the raw delta here.
	var final_look_input = look_stick
	if _mouse_delta != Vector2.ZERO:
		final_look_input += _mouse_delta
		_mouse_delta = Vector2.ZERO # Reset accumulator
	
	# 2. Get Pitch (Context Aware)
	# We try to get the pitch from the parent controller if possible to form a complete state
	var pitch = 0.0
	var parent = get_parent()
	if parent and "camera_controller" in parent and parent.camera_controller:
		pitch = parent.camera_controller.rotation.x
	
	var look_angle = Vector2(current_transform.basis.get_euler().y, pitch)
	
	# 3. Calculate Wish Dir (Relative to Look Angle / Body)
	# We use the provided transform (body) for direction reference
	var wish_dir = (current_transform.basis * Vector3(move_input.x, 0, move_input.y)).normalized()
	
	# 4. Jump Logic
	var jump_pressed = _is_action_just_pressed("jump")
	var jump_held = _is_action_pressed("jump")
	
	if auto_jump == AutoJumpMode.ALWAYS:
		jump_pressed = true
	elif auto_jump == AutoJumpMode.HOLD and jump_held:
		jump_pressed = true
		
	var crouch_toggled = false # Placeholder
	
	return UserCmd.new().duplicate() # Use Resource.new()? No, UserCmd is a script class.
	# Wait, UserCmd is a resource. We need to instantiate it.
	# Since it's a class_name, we can use UserCmd.new()
	# But UserCmd doesn't have an _init with args anymore (Resources don't usually use _init with args)
	# So we set properties.
	
	var cmd = UserCmd.new()
	cmd.wish_dir = wish_dir
	cmd.look_angle = look_angle
	cmd.move_input = move_input
	cmd.look_input = final_look_input
	cmd.jump_pressed = jump_pressed
	cmd.jump_held = jump_held
	cmd.crouch_toggled = crouch_toggled
	
	return cmd

# --- INPUT HELPER FUNCTIONS (Extracted from FPSController) ---

func _get_input_vector(neg_x: String, pos_x: String, neg_y: String, pos_y: String) -> Vector2:
	if input_device_id == -2:
		return Input.get_vector(neg_x, pos_x, neg_y, pos_y)
		
	# Manual construction based on InputMap
	var x = _get_action_strength(pos_x) - _get_action_strength(neg_x)
	var y = _get_action_strength(pos_y) - _get_action_strength(neg_y)
	
	return Vector2(x, y)

func _get_action_strength(action: String) -> float:
	if input_device_id == -2: return Input.get_action_strength(action)
	
	var strength = 0.0
	for event in InputMap.action_get_events(action):
		if input_device_id == -1: # Keyboard/Mouse
			if event is InputEventKey:
				var code = event.physical_keycode if event.physical_keycode != 0 else event.keycode
				if Input.is_physical_key_pressed(code):
					return 1.0
			elif event is InputEventMouseButton:
				if Input.is_mouse_button_pressed(event.button_index):
					return 1.0
		elif input_device_id >= 0: # Joypad
			if event is InputEventJoypadButton and event.device == -1: # Generic match
				if Input.is_joy_button_pressed(input_device_id, event.button_index):
					return 1.0
			elif event is InputEventJoypadMotion and event.device == -1:
				var axis_val = Input.get_joy_axis(input_device_id, event.axis)
				if abs(axis_val) >= 0.2: # Deadzone
					if (event.axis_value < 0 and axis_val < 0) or (event.axis_value > 0 and axis_val > 0):
						strength = maxf(strength, abs(axis_val))
	return strength

func _is_action_pressed(action: String) -> bool:
	return _get_action_strength(action) > 0.5

func _is_action_just_pressed(action: String) -> bool:
	if input_device_id == -2: return Input.is_action_just_pressed(action)
	
	# State tracking fallback
	var is_down = _is_action_pressed(action)
	var was_down = _action_state_prev.get(action, false)
	_action_state_prev[action] = is_down
	return is_down and not was_down
