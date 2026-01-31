extends Control

## Main Menu with "Press to Join" device claiming flow.
## Shows waiting state until a device is claimed, then reveals menu options.

@onready var address_input: LineEdit = $VBoxContainer/AddressInput
@onready var host_btn: Button = $VBoxContainer/HostButton
@onready var join_btn: Button = $VBoxContainer/JoinButton
@onready var options_btn: Button = $VBoxContainer/OptionsButton
@onready var device_label: Label = $VBoxContainer/DeviceLabel
@onready var menu_container: Control = $VBoxContainer
@onready var claim_prompt: Label = $ClaimPrompt

var _options_instance: Control


func _ready() -> void:
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	options_btn.pressed.connect(_on_options_pressed)
	
	# Connect to Global device claiming signals
	Global.device_claimed.connect(_on_device_claimed)
	Global.device_lost.connect(_on_device_lost)
	
	# Check if device was already claimed (e.g., returning from game)
	if Global.has_claimed_device():
		_show_menu()
	else:
		_show_claim_prompt()
	
	_handle_auto_launch()


func _handle_auto_launch() -> void:
	var args := OS.get_cmdline_args()
	if "--host" in args:
		print("[MainMenu] Auto-hosting...")
		Global.should_host = true
		_start_game()
	elif "--join" in args:
		print("[MainMenu] Auto-joining...")
		Global.should_host = false
		Global.join_address = "127.0.0.1"
		_start_game()


func _show_claim_prompt() -> void:
	menu_container.visible = false
	claim_prompt.visible = true
	claim_prompt.text = "Press any button to join..."


func _show_menu() -> void:
	claim_prompt.visible = false
	menu_container.visible = true
	
	# Update device label to show what's claimed
	_update_device_label()
	
	# Defer focus grab to next frame to avoid catching the claim input
	get_tree().process_frame.connect(_grab_initial_focus, CONNECT_ONE_SHOT)


func _grab_initial_focus() -> void:
	host_btn.grab_focus()


func _update_device_label() -> void:
	var device_id: int = Global.claimed_device_id
	var text: String
	
	if device_id == -1:
		text = "Input: Keyboard/Mouse"
	elif device_id >= 0:
		var name := Input.get_joy_name(device_id)
		text = "Input: Controller %d (%s)" % [device_id, name]
	else:
		text = "Input: None"
	
	device_label.text = text


func _on_device_claimed(_device_id: int) -> void:
	_show_menu()


func _on_device_lost() -> void:
	_show_claim_prompt()


func _on_options_pressed() -> void:
	if not _options_instance:
		var scene := load("res://Scenes/OptionsMenu.tscn")
		_options_instance = scene.instantiate()
		add_child(_options_instance)
		_options_instance.connect("back_pressed", _on_options_back)
	
	_options_instance.visible = true
	menu_container.visible = false
	
	# Force focus update on next frame to ensure options menu is ready
	get_tree().process_frame.connect(func(): 
		if _options_instance.has_method("_ready"): 
			var opt := _options_instance.find_child("MonitorOption", true, false)
			if opt: opt.grab_focus()
	, CONNECT_ONE_SHOT)


func _on_options_back() -> void:
	_options_instance.visible = false
	menu_container.visible = true
	options_btn.grab_focus()


func _input(event: InputEvent) -> void:
	# --- DEVICE FILTERING FOR UI ---
	# Block joypad input from non-claimed devices so only our controller navigates the menu
	if Global.has_claimed_device():
		var claimed := Global.claimed_device_id
		
		# If we claimed a specific joypad, block input from OTHER joypads
		if claimed >= 0:
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				if event.device != claimed:
					get_viewport().set_input_as_handled()
					return
		
		# If we claimed keyboard (-1), block ALL joypad input
		elif claimed == -1:
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				get_viewport().set_input_as_handled()
				return
	
	# Debug Hotkey to move window between monitors
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		_toggle_screen()
	
	# Allow releasing device with Escape when menu is shown
	if event.is_action_pressed("escape") and Global.has_claimed_device():
		if menu_container.visible:
			Global.release_device()


func _toggle_screen() -> void:
	var screen := DisplayServer.window_get_current_screen()
	var count := DisplayServer.get_screen_count()
	var next := (screen + 1) % count
	DisplayServer.window_set_current_screen(next)


func _on_host_pressed() -> void:
	Global.should_host = true
	_start_game()


func _on_join_pressed() -> void:
	Global.should_host = false
	Global.join_address = address_input.text
	if Global.join_address.is_empty():
		Global.join_address = "127.0.0.1"
	_start_game()


func _start_game() -> void:
	get_tree().change_scene_to_file("res://Scenes/BasicFPSTest.tscn")
