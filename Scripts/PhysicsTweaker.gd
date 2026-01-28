@tool
extends Control

# Physics Tweaker UI - Pure GDScript Implementation
# Instantiates its own UI hierarchy in _init/_ready

var _panel: Panel
var _vbox: VBoxContainer
var _velocity_label: Label
var _position_label: Label

var _sliders: Dictionary = {} # name -> {slider: HSlider, label: Label}

# References
var player: CharacterBody3D
var gym_node: BhopGym # Typed reference
var default_values: Dictionary = {}

func _enter_tree() -> void:
	# Ensure the UI process mode is Always, so it runs when paused
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Always clear children if we are rebuilding to avoid duplicates/stale nodes
	# This ensures variables like _velocity_label are correctly assigned to the new nodes
	for child in get_children():
		child.queue_free()
	
	_panel = null
	_build_ui()

func _ready() -> void:
	if Engine.is_editor_hint():
		return
		
	# Find player (runtime only)
	await get_tree().process_frame # Wait for scene to settle
	
	player = get_tree().get_first_node_in_group("player")
	if not player:
		# Fallback: try to find by type in main scene
		var nodes = get_tree().get_nodes_in_group("Player")
		if nodes.size() > 0:
			player = nodes[0]
			
	# Find Gym - Search by Type for robustness
	var root = get_tree().root
	gym_node = _find_node_by_type_fixed(root, BhopGym)
	
	if player:
		_store_defaults()
		_update_ui_from_player()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
		
	if player and _velocity_label and _position_label:
		var speed = player.velocity.length()
		var h_speed = Vector3(player.velocity.x, 0, player.velocity.z).length()
		_velocity_label.text = "Speed: %.1f (H: %.1f)" % [speed, h_speed]
		_position_label.text = "Pos: %.1f, %.1f, %.1f" % [player.global_position.x, player.global_position.y, player.global_position.z]
		
		# Toggle visibility with Tab or Gamepad Start
		if Input.is_action_just_pressed("ui_focus_next") or Input.is_action_just_pressed("escape"):
			_toggle_visibility()

func _toggle_visibility() -> void:
	visible = !visible
	get_tree().paused = visible # Pause the game!
	
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# Focus the first slider so gamepad nav works immediately
		if _sliders.size() > 0:
			_sliders.values()[0].slider.grab_focus()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _find_node_by_type_fixed(node: Node, type: Object) -> Node:
	if is_instance_of(node, type):
		return node
	
	for child in node.get_children():
		var found = _find_node_by_type_fixed(child, type)
		if found:
			return found
	
	return null

# --- UI Builder ---

func _build_ui() -> void:
	# Root Setup
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE # Let clicks pass through if not on panel
	
	# Panel
	_panel = Panel.new()
	_panel.layout_mode = 1
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.position = Vector2(-300, 0) # Offset from right
	_panel.size = Vector2(300, 450)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	
	# VBox
	_vbox = VBoxContainer.new()
	_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vbox.offset_left = 10
	_vbox.offset_top = 10
	_vbox.offset_right = -10
	_vbox.offset_bottom = -10
	_panel.add_child(_vbox)
	
	# Title
	var title = Label.new()
	title.text = "Physics Tweaker"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(title)
	_vbox.add_child(HSeparator.new())
	
	# Info Labels
	_velocity_label = Label.new()
	_velocity_label.text = "Speed: 0.0"
	_vbox.add_child(_velocity_label)
	
	_position_label = Label.new()
	_position_label.text = "Pos: 0, 0, 0"
	_vbox.add_child(_position_label)
	_vbox.add_child(HSeparator.new())
	
	# Sliders Grid
	var grid = GridContainer.new()
	grid.columns = 3
	_vbox.add_child(grid)
	
	# Add Controls
	_add_slider(grid, "Ground Speed", "ground_speed", 1.0, 20.0, 6.0, 0.5)
	_add_slider(grid, "Ground Accel", "ground_acceleration", 10.0, 100.0, 40.0, 1.0)
	_add_slider(grid, "Friction", "ground_friction", 0.0, 20.0, 6.0, 0.1)
	_add_slider(grid, "Stop Speed", "stop_speed", 0.0, 2.0, 0.5, 0.1)
	
	_add_slider(grid, "Jump Impulse", "jump_impulse", 1.0, 20.0, 4.5, 0.1)
	_add_slider(grid, "Air Accel", "air_acceleration", 10.0, 2000.0, 500.0, 10.0)
	_add_slider(grid, "Air Speed Lim", "air_speed_limit", 0.1, 5.0, 2.0, 0.1)
	_add_slider(grid, "Bhop Buffer", "bhop_buffer_time", 0.0, 0.5, 0.1, 0.01)
	
	_add_slider(grid, "Sensitivity", "look_sensitivity", 0.0001, 0.01, 0.002, 0.0001)
	
	_vbox.add_child(HSeparator.new())
	
	# Gym Controls
	var gym_label = Label.new()
	gym_label.text = "Gym Settings"
	gym_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(gym_label)
	
	var gym_grid = GridContainer.new()
	gym_grid.columns = 3
	_vbox.add_child(gym_grid)
	
	_add_gym_slider(gym_grid, "Start Gap", "start_gap", 1.0, 10.0, 4.0, 0.5)
	_add_gym_slider(gym_grid, "Increment", "gap_increment", 0.1, 2.0, 0.5, 0.1)
	_add_gym_slider(gym_grid, "Count", "platform_count", 5, 100, 20, 1)
	
	_add_gym_vec3_x(gym_grid, "Plat Size X", "platform_size", 1.0, 20.0, 4.0, 0.5)
	_add_gym_vec3_z(gym_grid, "Plat Size Z", "platform_size", 1.0, 20.0, 4.0, 0.5)
	
	var rebuild_btn = Button.new()
	rebuild_btn.text = "Rebuild Gym"
	rebuild_btn.pressed.connect(_on_rebuild_gym_pressed)
	_vbox.add_child(rebuild_btn)
	
	_vbox.add_child(HSeparator.new())
	
	# Logger Controls
	var logger_label = Label.new()
	logger_label.text = "Data Logger"
	logger_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(logger_label)
	
	var logger_grid = GridContainer.new()
	logger_grid.columns = 2
	_vbox.add_child(logger_grid)
	
	var start_log_btn = Button.new()
	start_log_btn.text = "Start Log"
	start_log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_log_btn.pressed.connect(_on_start_log_pressed)
	logger_grid.add_child(start_log_btn)
	
	var stop_log_btn = Button.new()
	stop_log_btn.text = "Stop & Save"
	stop_log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stop_log_btn.pressed.connect(_on_stop_log_pressed)
	logger_grid.add_child(stop_log_btn)
	
	_vbox.add_child(HSeparator.new())
	
	# Config Save/Load
	var config_grid = GridContainer.new()
	config_grid.columns = 2
	_vbox.add_child(config_grid)
	
	var save_cfg_btn = Button.new()
	save_cfg_btn.text = "Save Config"
	save_cfg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_cfg_btn.pressed.connect(_on_save_config_pressed)
	config_grid.add_child(save_cfg_btn)
	
	var load_cfg_btn = Button.new()
	load_cfg_btn.text = "Load Config"
	load_cfg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_cfg_btn.pressed.connect(_on_load_config_pressed)
	config_grid.add_child(load_cfg_btn)
	
	_vbox.add_child(HSeparator.new())
	
	# Reset Button
	var reset_btn = Button.new()
	reset_btn.text = "Reset to Defaults"
	reset_btn.pressed.connect(_on_reset_pressed)
	_vbox.add_child(reset_btn)

func _add_slider(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	# Label
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	
	# Slider
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = default
	parent.add_child(s)
	
	# Value Label
	var v = Label.new()
	v.text = str(default)
	parent.add_child(v)
	
	# Store references
	_sliders[prop_name] = {"slider": s, "label": v}
	
	# Connect
	s.value_changed.connect(func(val): _on_slider_changed(prop_name, val))

func _add_gym_slider(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	# Label
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	
	# Slider
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = default
	parent.add_child(s)
	
	# Value Label
	var v = Label.new()
	v.text = str(default)
	parent.add_child(v)
	
	# Connect
	s.value_changed.connect(func(val): 
		v.text = "%.1f" % val
		if gym_node:
			gym_node.set(prop_name, val)
	)

func _add_gym_vec3_x(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	_add_gym_vec3_component(parent, label_text, prop_name, min_v, max_v, default, step, Vector3.AXIS_X)

func _add_gym_vec3_z(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	_add_gym_vec3_component(parent, label_text, prop_name, min_v, max_v, default, step, Vector3.AXIS_Z)

func _add_gym_vec3_component(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float, axis: Vector3.Axis) -> void:
	# Label
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	
	# Slider
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = default
	parent.add_child(s)
	
	# Value Label
	var v = Label.new()
	v.text = str(default)
	parent.add_child(v)
	
	# Connect
	s.value_changed.connect(func(val): 
		v.text = "%.1f" % val
		if gym_node:
			var current_vec: Vector3 = gym_node.get(prop_name)
			current_vec[axis] = val
			gym_node.set(prop_name, current_vec)
	)

# --- Logic ---

func _on_slider_changed(prop_name: String, value: float) -> void:
	# Update label
	if _sliders.has(prop_name):
		_sliders[prop_name].label.text = "%.2f" % value
		
	# Update player
	if player:
		player.set(prop_name, value)

func _store_defaults() -> void:
	for prop in _sliders.keys():
		default_values[prop] = player.get(prop)

func _update_ui_from_player() -> void:
	for prop in _sliders.keys():
		var val = player.get(prop)
		var ui = _sliders[prop]
		ui.slider.set_value_no_signal(val)
		ui.label.text = "%.2f" % val

func _on_reset_pressed() -> void:
	if not player: return
	
	for prop in default_values.keys():
		var val = default_values[prop]
		player.set(prop, val)
	
	_update_ui_from_player()

func _on_rebuild_gym_pressed() -> void:
	if gym_node:
		gym_node.build_gym = true

func _on_start_log_pressed() -> void:
	if player and player.metrics_logger:
		player.metrics_logger.start_logging()

func _on_stop_log_pressed() -> void:
	if player and player.metrics_logger:
		player.metrics_logger.stop_logging()
		# Optionally open the folder?
		# OS.shell_open(ProjectSettings.globalize_path("user://"))

func _on_save_config_pressed() -> void:
	if not player: return
	
	var config_file = FileAccess.open("user://physics_config.csv", FileAccess.WRITE)
	if not config_file:
		push_error("Failed to open physics_config.csv for writing")
		return
		
	config_file.store_csv_line(PackedStringArray(["parameter", "value"]))
	
	# Save Player Settings
	for prop in _sliders.keys():
		var val = player.get(prop)
		config_file.store_csv_line(PackedStringArray([prop, str(val)]))
	
	# Save Gym Settings manually since they aren't in _sliders map in the same way
	# Actually, the Gym sliders are stored in _sliders too? Wait, let's check _add_gym_slider logic.
	# Ah, _sliders only stores 'prop_name' as key. 
	# BUT Gym sliders use the SAME dictionary?
	# No, _add_gym_slider implementation does NOT add to _sliders dictionary in the current code?
	# Let's check the code above...
	# Ah, _add_gym_slider DOES NOT add to _sliders. It just connects signal.
	# So we need to handle Gym settings separately or refactor.
	# Let's just hardcode saving gym settings for now for simplicity.
	
	if gym_node:
		config_file.store_csv_line(PackedStringArray(["gym_start_gap", str(gym_node.start_gap)]))
		config_file.store_csv_line(PackedStringArray(["gym_gap_increment", str(gym_node.gap_increment)]))
		config_file.store_csv_line(PackedStringArray(["gym_platform_count", str(gym_node.platform_count)]))
		# Vectors are tricky in CSV, let's save components
		config_file.store_csv_line(PackedStringArray(["gym_platform_size_x", str(gym_node.platform_size.x)]))
		config_file.store_csv_line(PackedStringArray(["gym_platform_size_z", str(gym_node.platform_size.z)]))
		
	config_file.close()
	print("Config saved to user://physics_config.csv")

func _on_load_config_pressed() -> void:
	if not player: return
	
	if not FileAccess.file_exists("user://physics_config.csv"):
		push_warning("No config file found.")
		return
		
	var config_file = FileAccess.open("user://physics_config.csv", FileAccess.READ)
	if not config_file: return
	
	# Skip header
	config_file.get_csv_line()
	
	while config_file.get_position() < config_file.get_length():
		var line = config_file.get_csv_line()
		if line.size() < 2: continue
		
		var param = line[0]
		var val_str = line[1]
		var val = float(val_str)
		
		# Try setting on player
		if param in _sliders:
			player.set(param, val)
		
		# Try setting on gym
		if gym_node:
			if param == "gym_start_gap": gym_node.start_gap = val
			elif param == "gym_gap_increment": gym_node.gap_increment = val
			elif param == "gym_platform_count": gym_node.platform_count = int(val)
			elif param == "gym_platform_size_x": gym_node.platform_size.x = val
			elif param == "gym_platform_size_z": gym_node.platform_size.z = val
			
	config_file.close()
	_update_ui_from_player()
	# Update Gym UI (manually finding sliders would be painful, but _update_ui_from_player currently only does player)
	# Ideally we'd refactor UI updating, but for now let's just trigger a rebuild if gym stuff changed
	if gym_node:
		gym_node.build_gym = true
	print("Config loaded.")
