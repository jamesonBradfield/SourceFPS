extends Control

@onready var address_input: LineEdit = $VBoxContainer/AddressInput
@onready var host_btn: Button = $VBoxContainer/HostButton
@onready var join_btn: Button = $VBoxContainer/JoinButton
@onready var options_btn: Button = $VBoxContainer/OptionsButton
@onready var device_opt: OptionButton = $VBoxContainer/DeviceOption
@onready var menu_container: Control = $VBoxContainer

var _options_instance: Control

func _ready() -> void:
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	options_btn.pressed.connect(_on_options_pressed)
	
	_setup_device_option()
	
	# Focus first button for gamepad navigation
	host_btn.grab_focus()

func _on_options_pressed() -> void:
	if not _options_instance:
		var scene = load("res://Scenes/OptionsMenu.tscn")
		_options_instance = scene.instantiate()
		add_child(_options_instance)
		_options_instance.connect("back_pressed", _on_options_back)
	
	_options_instance.visible = true
	menu_container.visible = false
	
	# Force focus update on next frame to ensure options menu is ready
	get_tree().process_frame.connect(func(): 
		if _options_instance.has_method("_ready"): 
			# _ready handles focus, but if already ready:
			var opt = _options_instance.find_child("MonitorOption", true, false)
			if opt: opt.grab_focus()
	, CONNECT_ONE_SHOT)

func _on_options_back() -> void:
	_options_instance.visible = false
	menu_container.visible = true
	options_btn.grab_focus()

func _input(event: InputEvent) -> void:
	# Debug Hotkey to move window
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		_toggle_screen()

func _toggle_screen() -> void:
	var screen = DisplayServer.window_get_current_screen()
	var count = DisplayServer.get_screen_count()
	var next = (screen + 1) % count
	DisplayServer.window_set_current_screen(next)

func _setup_device_option() -> void:
	device_opt.clear()
	device_opt.add_item("Keyboard / Mouse", 0) # ID -1 mapped to index 0 logic below? No, set meta
	device_opt.set_item_metadata(0, -1)
	
	# Detect connected joypads
	var joys = Input.get_connected_joypads()
	if joys.is_empty():
		device_opt.add_item("No Controllers Found", 1)
		device_opt.set_item_disabled(1, true)
	else:
		for joy_id in joys:
			var name = Input.get_joy_name(joy_id)
			device_opt.add_item("Controller %d: %s" % [joy_id, name])
			device_opt.set_item_metadata(device_opt.item_count - 1, joy_id)
	
	device_opt.item_selected.connect(_on_device_selected)
	
	# Default selection
	device_opt.select(0)
	Global.selected_input_device = -1

func _on_device_selected(index: int) -> void:
	var id = device_opt.get_item_metadata(index)
	Global.selected_input_device = id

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
