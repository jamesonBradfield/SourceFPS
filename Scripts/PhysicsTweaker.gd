@tool
extends Control

# Physics Tweaker UI - Pure GDScript Implementation
# Refactored for ULW: Focus persistence, LineEdit for seed, and full control grouping.

var _panel: Panel
var _tab_container: TabContainer
var _velocity_label: Label
var _position_label: Label

var _sliders: Dictionary = {} # name -> {slider: HSlider, label: Label}
var _gym_sliders: Dictionary = {} # name -> {slider: HSlider, label: Label}
var _line_edits: Dictionary = {} # name -> LineEdit

# References
var player: CharacterBody3D
var gym_node: BhopGym
var default_values: Dictionary = {}

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for child in get_children(): child.free()
	_panel = null
	_build_ui()

func _ready() -> void:
	if Engine.is_editor_hint(): return
	await get_tree().process_frame
	
	player = get_tree().get_first_node_in_group("player")
	if not player:
		var nodes = get_tree().get_nodes_in_group("Player")
		if nodes.size() > 0: player = nodes[0]
			
	var root = get_tree().root
	gym_node = _find_node_by_type_fixed(root, BhopGym)
	
	if player:
		_store_defaults()
		_update_ui_from_player()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint(): return
	
	if visible and player and _velocity_label and _position_label:
		var speed = player.velocity.length()
		var h_speed = Vector3(player.velocity.x, 0, player.velocity.z).length()
		_velocity_label.text = "Speed: %.1f (H: %.1f)" % [speed, h_speed]
		_position_label.text = "Pos: %.1f, %.1f, %.1f" % [player.global_position.x, player.global_position.y, player.global_position.z]
		
	if Input.is_action_just_pressed("ui_focus_next") or Input.is_action_just_pressed("escape"):
		_toggle_visibility()

func _toggle_visibility() -> void:
	visible = !visible
	get_tree().paused = visible
	
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_grab_focus_on_active_tab()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _grab_focus_on_active_tab() -> void:
	if not _tab_container: return
	var active_tab = _tab_container.get_current_tab_control()
	if active_tab:
		var focus_target = _find_first_focusable(active_tab)
		if focus_target: focus_target.grab_focus()

func _find_first_focusable(node: Node) -> Control:
	if node is Control and node.focus_mode != Control.FOCUS_NONE and node.visible:
		if node is Slider or node is Button or node is LineEdit: return node
	for child in node.get_children():
		var found = _find_first_focusable(child)
		if found: return found
	return null

func _find_node_by_type_fixed(node: Node, type: Object) -> Node:
	if is_instance_of(node, type): return node
	for child in node.get_children():
		var found = _find_node_by_type_fixed(child, type)
		if found: return found
	return null

# --- UI Builder ---

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var theme = Theme.new()
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.05, 0.05, 0.9)
	panel_style.corner_radius_top_left = 10
	panel_style.corner_radius_bottom_left = 10
	theme.set_stylebox("panel", "Panel", panel_style)
	
	var btn_normal = StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.15, 0.15, 0.15, 1.0)
	btn_normal.set_corner_radius_all(4)
	theme.set_stylebox("normal", "Button", btn_normal)
	
	var le_style = StyleBoxFlat.new()
	le_style.bg_color = Color(0.1, 0.1, 0.1, 1.0)
	le_style.border_width_bottom = 2
	le_style.border_color = Color(0, 0.8, 1.0)
	theme.set_stylebox("normal", "LineEdit", le_style)
	
	self.theme = theme

	_panel = Panel.new()
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -320
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	
	var main_vbox = VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.offset_left = 15
	main_vbox.offset_top = 15
	main_vbox.offset_right = -15
	main_vbox.offset_bottom = -15
	_panel.add_child(main_vbox)
	
	var title = Label.new()
	title.text = "PHYSICS LABORATORY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0, 0.8, 1.0))
	main_vbox.add_child(title)
	main_vbox.add_child(HSeparator.new())
	
	_velocity_label = Label.new()
	main_vbox.add_child(_velocity_label)
	_position_label = Label.new()
	main_vbox.add_child(_position_label)
	main_vbox.add_child(HSeparator.new())
	
	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_tab_container)
	
	# Tab: Movement
	var tab_move = _create_scroll_tab("Movement")
	_add_header(tab_move, "Ground")
	var g_move = _create_grid(tab_move)
	_add_slider(g_move, "Speed", "ground_speed", 1, 30, 6, 0.1)
	_add_slider(g_move, "Accel", "ground_acceleration", 10, 200, 40, 1)
	_add_slider(g_move, "Friction", "ground_friction", 0, 20, 6, 0.1)
	_add_header(tab_move, "Air")
	var g_air = _create_grid(tab_move)
	_add_slider(g_air, "Jump Imp", "jump_impulse", 1, 20, 4.5, 0.1)
	_add_slider(g_air, "Air Accel", "air_acceleration", 10, 2000, 500, 10)
	_add_slider(g_air, "Air Lim", "air_speed_limit", 0, 10, 2, 0.1)
	_add_slider(g_air, "AutoJump", "auto_jump", 0, 2, 0, 1)

	# Tab: Wall Run
	var tab_wall = _create_scroll_tab("Wall Run")
	_add_header(tab_wall, "Physics")
	var g_wall = _create_grid(tab_wall)
	_add_slider(g_wall, "Speed", "wall_run_speed", 5, 40, 12, 0.5)
	_add_slider(g_wall, "Gravity", "wall_run_gravity", 0, 20, 4, 0.1)
	_add_slider(g_wall, "Climb", "wall_climb_speed", 0, 20, 4, 0.1)
	_add_header(tab_wall, "Visuals")
	var g_wall_v = _create_grid(tab_wall)
	_add_slider(g_wall_v, "Roll", "wall_run_roll", 0, 45, 15, 1)

	# Tab: Gym
	var tab_gym = _create_scroll_tab("Gym")
	_add_header(tab_gym, "General")
	var g_gym = _create_grid(tab_gym)
	_add_gym_line_edit(g_gym, "Seed (0=Rnd)", "gym_seed", "0")
	_add_gym_slider(g_gym, "Gap Start", "start_gap", 1, 20, 4, 0.5)
	_add_gym_slider(g_gym, "Increment", "gap_increment", 0, 5, 0.5, 0.1)
	_add_gym_slider(g_gym, "Count", "platform_count", 5, 100, 20, 1)
	_add_header(tab_gym, "Walls & Variety")
	var g_gym_e = _create_grid(tab_gym)
	_add_gym_slider(g_gym_e, "Wall Freq", "wall_frequency", 1, 20, 5, 1)
	_add_gym_slider(g_gym_e, "Wall Len", "wall_length", 2, 40, 10, 1)
	_add_gym_slider(g_gym_e, "Wall Side", "wall_side_mode", 0, 2, 0, 1) # 0:Rnd, 1:L, 2:R
	_add_gym_slider(g_gym_e, "Obstacles", "obstacle_chance", 0, 1, 0.2, 0.05)
	_add_gym_slider(g_gym_e, "Variety", "obstacle_variety", 0, 4, 4, 1)
	
	var rb = Button.new()
	rb.text = "REBUILD GYM"
	rb.custom_minimum_size.y = 40
	rb.pressed.connect(_on_rebuild_gym_pressed)
	tab_gym.add_child(rb)

	# Tab: Data
	var tab_data = _create_scroll_tab("Data")
	var vbox_d = tab_data
	var btn_log = Button.new()
	btn_log.text = "START LOGGING"
	btn_log.pressed.connect(_on_start_log_pressed)
	vbox_d.add_child(btn_log)
	var btn_stop = Button.new()
	btn_stop.text = "STOP & SAVE"
	btn_stop.pressed.connect(_on_stop_log_pressed)
	vbox_d.add_child(btn_stop)
	vbox_d.add_child(HSeparator.new())
	var btn_rep = Button.new()
	btn_rep.text = "REPLAY LAST"
	btn_rep.pressed.connect(_on_replay_pressed)
	vbox_d.add_child(btn_rep)
	vbox_d.add_child(HSeparator.new())
	var btn_save = Button.new()
	btn_save.text = "SAVE CONFIG"
	btn_save.pressed.connect(_on_save_config_pressed)
	vbox_d.add_child(btn_save)
	var btn_load = Button.new()
	btn_load.text = "LOAD CONFIG"
	btn_load.pressed.connect(_on_load_config_pressed)
	vbox_d.add_child(btn_load)
	var btn_dir = Button.new()
	btn_dir.text = "OPEN FOLDER"
	btn_dir.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("user://")))
	vbox_d.add_child(btn_dir)
	vbox_d.add_child(HSeparator.new())
	var btn_res = Button.new()
	btn_res.text = "RESET DEFAULTS"
	btn_res.pressed.connect(_on_reset_pressed)
	vbox_d.add_child(btn_res)

func _create_scroll_tab(tab_name: String) -> VBoxContainer:
	var s = ScrollContainer.new()
	s.name = tab_name
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.add_child(s)
	var v = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v

func _create_grid(parent: Control) -> GridContainer:
	var g = GridContainer.new()
	g.columns = 3
	parent.add_child(g)
	return g

func _add_header(parent: Control, text: String) -> void:
	var l = Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0, 0.8, 1.0))
	parent.add_child(l)

func _add_slider(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v; s.max_value = max_v; s.step = step; s.value = default
	parent.add_child(s)
	var v = Label.new()
	v.text = str(default); v.custom_minimum_size.x = 50
	parent.add_child(v)
	_sliders[prop_name] = {"slider": s, "label": v}
	s.value_changed.connect(func(val): _on_slider_changed(prop_name, val))

func _add_gym_slider(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v; s.max_value = max_v; s.step = step; s.value = default
	parent.add_child(s)
	var v = Label.new()
	v.text = str(default); v.custom_minimum_size.x = 50
	parent.add_child(v)
	_gym_sliders[prop_name] = {"slider": s, "label": v}
	s.value_changed.connect(func(val): 
		v.text = str(val)
		if gym_node: gym_node.set(prop_name, val)
	)

func _add_gym_line_edit(parent: Control, label_text: String, prop_name: String, default_text: String) -> void:
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	var le = LineEdit.new()
	le.text = default_text
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(le)
	parent.add_child(Control.new()) # Spacer
	_line_edits[prop_name] = le
	le.text_changed.connect(func(new_text):
		if gym_node: 
			gym_node.gym_seed = int(new_text)
			_update_gym_ui()
	)

func _add_gym_vec3_x(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	_add_gym_vec3_component(parent, label_text, prop_name, min_v, max_v, default, step, Vector3.AXIS_X)

func _add_gym_vec3_z(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float) -> void:
	_add_gym_vec3_component(parent, label_text, prop_name, min_v, max_v, default, step, Vector3.AXIS_Z)

func _add_gym_vec3_component(parent: Control, label_text: String, prop_name: String, min_v: float, max_v: float, default: float, step: float, axis: int) -> void:
	var l = Label.new()
	l.text = label_text
	parent.add_child(l)
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v; s.max_value = max_v; s.step = step; s.value = default
	parent.add_child(s)
	var v = Label.new()
	v.text = str(default); v.custom_minimum_size.x = 50
	parent.add_child(v)
	s.value_changed.connect(func(val): 
		v.text = str(val)
		if gym_node:
			var vec = gym_node.get(prop_name)
			vec[axis] = val
			gym_node.set(prop_name, vec)
	)

func _on_slider_changed(prop_name: String, value: float) -> void:
	if _sliders.has(prop_name):
		if prop_name == "auto_jump":
			_sliders[prop_name].label.text = ["OFF", "HOLD", "ALWAYS"][int(value)]
		else: _sliders[prop_name].label.text = "%.2f" % value
	if player:
		if prop_name == "auto_jump": player.set(prop_name, int(value))
		else: player.set(prop_name, value)

func _store_defaults() -> void:
	for prop in _sliders.keys(): default_values[prop] = player.get(prop)

func _update_ui_from_player() -> void:
	for prop in _sliders.keys():
		var val = player.get(prop)
		_sliders[prop].slider.set_value_no_signal(val)
		if prop == "auto_jump": _sliders[prop].label.text = ["OFF", "HOLD", "ALWAYS"][int(val)]
		else: _sliders[prop].label.text = "%.2f" % val
	_update_gym_ui()

func _update_gym_ui() -> void:
	if not gym_node: return
	for prop in _gym_sliders.keys():
		var val = gym_node.get(prop)
		_gym_sliders[prop].slider.set_value_no_signal(val)
		_gym_sliders[prop].label.text = str(val) if val is int else "%.2f" % val
	for prop in _line_edits.keys():
		_line_edits[prop].text = str(gym_node.get(prop))

func _on_reset_pressed() -> void:
	if not player: return
	for prop in default_values.keys(): player.set(prop, default_values[prop])
	_update_ui_from_player()

func _on_rebuild_gym_pressed() -> void:
	if gym_node:
		gym_node.gym_seed = 0
		_update_gym_ui()

func _on_start_log_pressed() -> void:
	if player and player.metrics_logger:
		if gym_node: player.metrics_logger.current_gym_seed = gym_node.gym_seed
		player.metrics_logger.start_logging()

func _on_stop_log_pressed() -> void: if player and player.metrics_logger: player.metrics_logger.stop_logging()

func _on_save_config_pressed() -> void:
	if not player: return
	var f = FileAccess.open("user://physics_config.csv", FileAccess.WRITE)
	if not f: return
	f.store_csv_line(["parameter", "value"])
	for p in _sliders.keys(): f.store_csv_line([p, str(player.get(p))])
	if gym_node:
		f.store_csv_line(["gym_seed", str(gym_node.gym_seed)])
		f.store_csv_line(["gym_start_gap", str(gym_node.start_gap)])
		f.store_csv_line(["gym_gap_increment", str(gym_node.gap_increment)])
		f.store_csv_line(["gym_wall_gap_scale", str(gym_node.wall_gap_scale)])
		f.store_csv_line(["gym_platform_count", str(gym_node.platform_count)])
		f.store_csv_line(["gym_wall_frequency", str(gym_node.wall_frequency)])
		f.store_csv_line(["gym_wall_length", str(gym_node.wall_length)])
		f.store_csv_line(["gym_wall_height", str(gym_node.wall_height)])
		f.store_csv_line(["gym_obstacle_chance", str(gym_node.obstacle_chance)])
		f.store_csv_line(["gym_obstacle_variety", str(gym_node.obstacle_variety)])
		f.store_csv_line(["gym_platform_size_x", str(gym_node.platform_size.x)])
		f.store_csv_line(["gym_platform_size_z", str(gym_node.platform_size.z)])
	f.close()

func _on_load_config_pressed() -> void:
	if not player: return
	if not FileAccess.file_exists("user://physics_config.csv"): return
	var f = FileAccess.open("user://physics_config.csv", FileAccess.READ)
	f.get_csv_line()
	while f.get_position() < f.get_length():
		var line = f.get_csv_line()
		if line.size() < 2: continue
		var p = line[0]; var v = float(line[1])
		if p in _sliders: player.set(p, v)
		if gym_node:
			if p == "gym_seed": gym_node.gym_seed = int(v)
			elif p == "gym_start_gap": gym_node.start_gap = v
			elif p == "gym_gap_increment": gym_node.gap_increment = v
			elif p == "gym_wall_gap_scale": gym_node.wall_gap_scale = v
			elif p == "gym_platform_count": gym_node.platform_count = int(v)
			elif p == "gym_wall_frequency": gym_node.wall_frequency = int(v)
			elif p == "gym_wall_length": gym_node.wall_length = v
			elif p == "gym_wall_height": gym_node.wall_height = v
			elif p == "gym_obstacle_chance": gym_node.obstacle_chance = v
			elif p == "gym_obstacle_variety": gym_node.obstacle_variety = int(v)
			elif p == "gym_platform_size_x": gym_node.platform_size.x = v
			elif p == "gym_platform_size_z": gym_node.platform_size.z = v
	f.close()
	_update_ui_from_player()
	if gym_node: gym_node.build_gym = true

func _on_replay_pressed() -> void:
	var rm = get_tree().root.find_child("ReplayManager", true, false)
	if rm:
		get_tree().paused = false; visible = false; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		rm.play_log("user://physics_log.csv")
