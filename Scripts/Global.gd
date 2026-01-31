extends Node

## Global state for networking and input device management.
## Implements "first come, first served" device claiming to prevent
## input bleed when running multiple instances on the same PC.

# --- NETWORKING STATE ---
var should_host: bool = true
var join_address: String = "127.0.0.1"
var port: int = 7777

# --- DEVICE CLAIMING STATE ---
## The claimed input device ID.
## -2 = No device claimed yet (waiting for input)
## -1 = Keyboard/Mouse claimed
## 0+ = Specific joypad claimed
var claimed_device_id: int = -2

## Emitted when a device is successfully claimed
signal device_claimed(device_id: int)
## Emitted when claimed device disconnects
signal device_lost

# Legacy alias for backwards compatibility
var selected_input_device: int:
	get: return claimed_device_id
	set(value): claimed_device_id = value


func _ready() -> void:
	# Listen for controller disconnections
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_handle_auto_claim()


func _handle_auto_claim() -> void:
	var args := OS.get_cmdline_args()
	if "--claim-keyboard" in args:
		_claim_device(-1)
	elif "--claim-joy" in args:
		var idx = args.find("--claim-joy")
		if idx != -1 and args.size() > idx + 1:
			var joy_idx = int(args[idx+1])
			_claim_device(joy_idx)


func _input(event: InputEvent) -> void:
	# Only process claims when waiting for a device
	if claimed_device_id != -2:
		return
	
	# Claim on any button press (not motion/axis to avoid accidental claims)
	if event is InputEventJoypadButton and event.pressed:
		# Consume the event FIRST so it doesn't trigger menu buttons
		get_viewport().set_input_as_handled()
		_claim_device(event.device)
	elif event is InputEventKey and event.pressed:
		get_viewport().set_input_as_handled()
		_claim_device(-1)  # Keyboard
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		_claim_device(-1)  # Mouse -> Keyboard player


func _claim_device(device_id: int) -> void:
	if claimed_device_id != -2:
		return  # Already claimed
	
	claimed_device_id = device_id
	
	var device_name: String
	if device_id == -1:
		device_name = "Keyboard/Mouse"
	else:
		device_name = "Controller %d: %s" % [device_id, Input.get_joy_name(device_id)]
	
	print("[Global] Device claimed: %s" % device_name)
	
	# Lock InputMap to this device - fixes UI navigation bleeding
	_lock_input_map_to_device(device_id)
	
	device_claimed.emit(device_id)


## Rewrites the InputMap so all joypad events only listen to the claimed device.
## This fixes Godot's built-in UI focus navigation (ui_up, ui_accept, etc.)
## which doesn't have per-device filtering by default.
func _lock_input_map_to_device(device_id: int) -> void:
	var actions := InputMap.get_actions()
	
	for action in actions:
		var events := InputMap.action_get_events(action)
		
		# Clear existing events for this action
		InputMap.action_erase_events(action)
		
		for event in events:
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				if device_id == -1:
					# Keyboard player: skip joypad events entirely
					continue
				else:
					# Lock joypad event to specific device
					event.device = device_id
			
			# Re-add the event (modified for joypad, unchanged for keyboard/mouse)
			InputMap.action_add_event(action, event)
	
	print("[Global] InputMap locked to device %d" % device_id)


func _on_joy_connection_changed(device_id: int, connected: bool) -> void:
	if not connected and device_id == claimed_device_id:
		print("[Global] Claimed controller disconnected! Returning to waiting state.")
		claimed_device_id = -2
		device_lost.emit()


## Returns true if a device has been claimed
func has_claimed_device() -> bool:
	return claimed_device_id != -2


## Manually release the claimed device (e.g., from settings menu)
func release_device() -> void:
	if claimed_device_id != -2:
		print("[Global] Device released manually.")
		claimed_device_id = -2
		device_lost.emit()
