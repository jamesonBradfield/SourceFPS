@tool
extends Control

# Physics Tweaker UI - Resource-Based Architecture
# Handles dynamic editing of MovementConfig, PlayerAudioConfig, and Gym settings.
# Now includes MAIN MENU mode for Pause functionality.

signal param_changed(name: String, value: Variant)

var _menu_container: Control
var _lab_panel: Panel # The right-side Physics Lab panel
var _tab_container: TabContainer
var _velocity_label: Label
var _position_label: Label
var _tooltip_label: Label
var _hud_label: Label
var _bg_overlay: ColorRect

# ... (Existing Sliders Dictionary) ...
var _sliders: Dictionary = {} 
var _line_edits: Dictionary = {}

# ... (Existing Tuning Vars) ...
var _marked_params: Array[String] = []
var _tuning_state: int = 0 
var _tuning_config_a: Dictionary = {}
var _tuning_config_b: Dictionary = {}
var _tuning_order: Array = []
var _tuning_timer: float = 0.0
var _tuning_resets: int = 0
var _current_tuning_phase_idx: int = 0
var _tuning_duration: float = 60.0
var _tuning_max_resets: int = 3
var _tuning_nudge_amount: float = 0.1

var _lbl_tuning_status: Label
var _btn_start_tuning: Button
var _voting_container: VBoxContainer

# References
var player: CharacterBody3D
var gym_node: BhopGym
var movement_config: MovementConfig
var audio_config: PlayerAudioConfig

# Contextual Trigger State
var _context_tab: String = ""
var _context_section: String = ""
var _context_param: String = ""
var _context_message: String = ""
var _using_gamepad: bool = false

# Default storage for reset
var _defaults: Dictionary = {}

func _enter_tree() -> void:
	add_to_group("PhysicsTweaker")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for child in get_children(): child.free()
	_lab_panel = null
	_build_ui()

func _ready() -> void:
	if Engine.is_editor_hint(): return
	
	# Start visible for HUD, but hide menu components
	visible = true
	if _menu_container: _menu_container.visible = false
	if _lab_panel: _lab_panel.visible = false
	if _bg_overlay: _bg_overlay.visible = false
	if _hud_label: _hud_label.modulate.a = 0.0
	
	await get_tree().process_frame
	
	_find_references()
	
	# If no player found yet (Join client), retry when nodes are added
	if not player:
		get_tree().node_added.connect(_on_node_added)
	
	if player:
		_store_defaults()
		_update_ui_values()


func _on_node_added(node: Node) -> void:
	# Check if it's a player node (authority may not be set yet)
	if not node.is_in_group("player"):
		return
	
	# Wait a frame for authority to be set
	await get_tree().process_frame
	
	if node.is_multiplayer_authority():
		if get_tree().node_added.is_connected(_on_node_added):
			get_tree().node_added.disconnect(_on_node_added)
		_find_references()
		if player:
			_store_defaults()
			_update_ui_values()
			print("[PhysicsTweaker] Found local player (late): %s" % player.name)

func _input(event: InputEvent) -> void:
	# Filter joypad events by claimed device (prevents cross-instance input bleed)
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		var claimed := Global.claimed_device_id
		if claimed == -1:
			# Keyboard-only player: consume and ignore all joypad input
			get_viewport().set_input_as_handled()
			return
		if claimed >= 0 and event.device != claimed:
			# Wrong controller: consume and ignore
			get_viewport().set_input_as_handled()
			return
	
	# Input Device Detection
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if not _using_gamepad:
			_using_gamepad = true
			_update_hud_text()
	elif event is InputEventKey or event is InputEventMouseButton:
		if _using_gamepad:
			_using_gamepad = false
			_update_hud_text()

	var is_ui_open = _menu_container.visible or _lab_panel.visible
	
	if not is_ui_open:
		# Open Pause Menu on ESC / Start
		if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed):
			_show_menu()
			get_viewport().set_input_as_handled()
		return
	
	# If Visible: Handle Navigation
	
	# ESC / Start behavior depends on current view
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed):
		if _lab_panel.visible:
			_show_menu() # Back to Menu
		else:
			_resume_game() # Back to Game
		get_viewport().set_input_as_handled()
		return

	# Tab navigation (Only in Lab)
	if _lab_panel.visible:
		if event.is_action_pressed("ui_focus_next") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_SHOULDER):
			_change_tab(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_focus_prev") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_LEFT_SHOULDER):
			_change_tab(-1)
			get_viewport().set_input_as_handled()

func _show_menu() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	_bg_overlay.visible = true
	_menu_container.visible = true
	_lab_panel.visible = false
	
	# Hide HUD in menu
	if _hud_label: _hud_label.visible = false
	
	# Focus first button
	var btn = _menu_container.find_child("BtnResume", true, false)
	if btn: btn.grab_focus()

func _show_lab() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	_bg_overlay.visible = true
	_menu_container.visible = false
	_lab_panel.visible = true
	
	# Hide HUD in menu
	if _hud_label: _hud_label.visible = false
	
	_update_ui_values()
	_switch_to_context()
	if _context_tab.is_empty():
		_grab_focus_on_active_tab()

func _switch_to_context() -> void:
	if _context_tab.is_empty(): return
	
	# Show Banner
	if _lab_panel and _lab_panel.has_node("VBoxContainer/LabTitle"):
		var title = _lab_panel.get_node("VBoxContainer/LabTitle") as Label
		title.text = "TUNING: %s > %s" % [_context_tab, _context_section]
		title.add_theme_color_override("font_color", Color.GREEN)
	
	# Switch Tab
	for i in range(_tab_container.get_tab_count()):
		var tab_node = _tab_container.get_tab_control(i)
		if tab_node.name == _context_tab:
			_tab_container.current_tab = i
			
			# Expand Section
			if not _context_section.is_empty():
				var scroll = tab_node as ScrollContainer
				if scroll:
					var vbox = scroll.get_child(0)
					for child in vbox.get_children():
						# Look for foldable containers
						if child is VBoxContainer and child.get_child_count() >= 2:
							var btn = child.get_child(0) as Button
							if btn and btn.text.ends_with(" " + _context_section):
								# Open if closed
								var content_margin = child.get_child(1)
								var content = content_margin.get_child(0)
								if not content.visible:
									btn.emit_signal("pressed")
								
								# Flash/Highlight Header
								var original_color = btn.get_theme_color("font_color")
								btn.add_theme_color_override("font_color", Color.GREEN)
								var t = create_tween()
								t.tween_property(btn, "theme_override_colors/font_color", original_color, 1.0).set_delay(1.0)
								
								# Determine specific focus target
								var focus_target: Control = null
								var params = _context_param.split(",")
								
								for p_name in params:
									p_name = p_name.strip_edges()
									if _sliders.has(p_name):
										var data = _sliders[p_name]
										var control = null
										if data.has("slider"): control = data.slider
										elif data.has("check"): control = data.check
										elif data.has("line_edit"): control = data.line_edit
										
										# Flash the label
										if data.has("label_node"):
											var lbl = data.label_node as Label
											var orig_lbl_col = lbl.get_theme_color("font_color")
											lbl.add_theme_color_override("font_color", Color.GREEN)
											var t2 = create_tween()
											t2.tween_property(lbl, "theme_override_colors/font_color", orig_lbl_col, 1.0).set_delay(1.0)
										
										# Set focus to first valid control found
										if not focus_target and control:
											focus_target = control
								
								# Fallback to first focusable if no param or param not found
								if not focus_target:
									focus_target = _find_first_focusable(content)
								
								if focus_target:
									focus_target.grab_focus()
									# Ensure visible
									get_tree().process_frame.connect(func(): scroll.ensure_control_visible(focus_target), CONNECT_ONE_SHOT)
								else:
									# Fallback to header
									btn.grab_focus()
									get_tree().process_frame.connect(func(): scroll.ensure_control_visible(btn), CONNECT_ONE_SHOT)
			break

func _resume_game() -> void:
	# Keep visible for HUD
	_bg_overlay.visible = false
	_menu_container.visible = false
	_lab_panel.visible = false
	if _hud_label: _hud_label.visible = true
	
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _change_tab(direction: int) -> void:
	if not _tab_container: return
	var count = _tab_container.get_tab_count()
	var next = _tab_container.current_tab + direction
	
	if next >= count: next = 0
	elif next < 0: next = count - 1
	
	_tab_container.current_tab = next
	_grab_focus_on_active_tab()

# ... (References Finding - unchanged) ...
func _find_references() -> void:
	# Find local player (Authority)
	var players = get_tree().get_nodes_in_group("player")
	player = null
	
	for p in players:
		if p.is_multiplayer_authority():
			player = p
			break
			
	if not player:
		# Fallback for single player or non-networked test
		if players.size() > 0: player = players[0]
			
	var root = get_tree().root
	gym_node = _find_node_by_type_fixed(root, BhopGym)
	
	if player:
		movement_config = player.get("movement_config")
		var audio_man = player.get_node_or_null("AudioManager")
		if audio_man:
			audio_config = audio_man.config
	
	if gym_node and movement_config:
		gym_node.movement_config = movement_config

func on_zone_entered(msg: String, tab: String, section: String, param: String = "") -> void:
	_context_message = msg
	_context_tab = tab
	_context_section = section
	_context_param = param
	_update_hud_text()
	
	# Show HUD Notification
	if _hud_label:
		_hud_label.modulate.a = 0.0
		var t = create_tween()
		t.tween_property(_hud_label, "modulate:a", 1.0, 0.5)

func _update_hud_text() -> void:
	if _hud_label and not _context_message.is_empty():
		var prompt = "START" if _using_gamepad else "ESC"
		_hud_label.text = "%s\n(Press %s to Tune)" % [_context_message, prompt]

func on_zone_exited() -> void:
	_context_message = ""
	_context_tab = ""
	_context_section = ""
	_context_param = ""
	
	# Hide HUD
	if _hud_label:
		var t = create_tween()
		t.tween_property(_hud_label, "modulate:a", 0.0, 0.5)
	
	# Reset Title
	if _lab_panel and _lab_panel.has_node("VBoxContainer/LabTitle"):
		var title = _lab_panel.get_node("VBoxContainer/LabTitle") as Label
		title.text = "PHYSICS LAB"
		title.add_theme_color_override("font_color", Color(0, 0.8, 1.0))

func _process(_delta: float) -> void:
	if Engine.is_editor_hint(): return
	
	if visible and _lab_panel.visible and player and _velocity_label and _position_label:
		var speed = player.velocity.length()
		var h_speed = Vector3(player.velocity.x, 0, player.velocity.z).length()
		_velocity_label.text = "Speed: %.1f (H: %.1f)" % [speed, h_speed]
		_position_label.text = "Pos: %.1f, %.1f, %.1f" % [player.global_position.x, player.global_position.y, player.global_position.z]
		
	# Removed old toggle input check from _process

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

# ... (UI Builder) ...

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var theme = Theme.new()
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.05, 0.05, 0.95)
	panel_style.corner_radius_top_left = 10
	panel_style.corner_radius_bottom_left = 10
	theme.set_stylebox("panel", "Panel", panel_style)
	self.theme = theme

	# 1. Background Overlay (Member)
	_bg_overlay = ColorRect.new()
	_bg_overlay.color = Color(0, 0, 0, 0.6)
	_bg_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_overlay.visible = false # Hidden by default
	add_child(_bg_overlay)

	# 1.5 HUD Layer (Under Menu, Over Game)
	_hud_label = Label.new()
	_hud_label.name = "HUDLabel"
	_hud_label.text = ""
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hud_label.offset_top = 100
	_hud_label.add_theme_font_size_override("font_size", 32)
	_hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_label.add_theme_constant_override("outline_size", 8)
	add_child(_hud_label)

	# 2. Main Menu Container
	_menu_container = CenterContainer.new()
	_menu_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_container)
	
	var menu_vbox = VBoxContainer.new()
	menu_vbox.add_theme_constant_override("separation", 20)
	_menu_container.add_child(menu_vbox)
	
	var title = Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_vbox.add_child(title)
	
	menu_vbox.add_child(HSeparator.new())
	
	var btn_resume = _create_menu_btn("RESUME", func(): _resume_game())
	btn_resume.name = "BtnResume"
	menu_vbox.add_child(btn_resume)
	
	menu_vbox.add_child(_create_menu_btn("PHYSICS LAB", func(): _show_lab()))
	
	menu_vbox.add_child(_create_menu_btn("RESET PLAYER", func(): 
		if player: 
			var rz = get_tree().root.find_child("PlayerResetZone", true, false)
			if rz: player.global_position = rz.reset_position; player.velocity = Vector3.ZERO
		_resume_game()
	))
	
	menu_vbox.add_child(_create_menu_btn("QUIT", func(): get_tree().quit()))
	
	# 3. Lab Panel (Right Side)
	_lab_panel = Panel.new()
	_lab_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_lab_panel.offset_left = -380 # Wider for foldables
	_lab_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_lab_panel)
	
	# Back Button (Top Left of Lab)
	var btn_back = Button.new()
	btn_back.text = "< BACK"
	btn_back.position = Vector2(10, 10)
	btn_back.pressed.connect(_show_menu)
	_lab_panel.add_child(btn_back)

	# Lab Content VBox
	var main_vbox = VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.offset_left = 15; main_vbox.offset_top = 50 # Below Back Btn
	main_vbox.offset_right = -15; main_vbox.offset_bottom = -15
	_lab_panel.add_child(main_vbox)
	
	var lab_title = Label.new()
	lab_title.name = "LabTitle"
	lab_title.text = "PHYSICS LAB"
	lab_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab_title.add_theme_font_size_override("font_size", 22)
	lab_title.add_theme_color_override("font_color", Color(0, 0.8, 1.0))
	main_vbox.add_child(lab_title)
	main_vbox.add_child(HSeparator.new())
	
	_velocity_label = Label.new()
	main_vbox.add_child(_velocity_label)
	_position_label = Label.new()
	main_vbox.add_child(_position_label)
	main_vbox.add_child(HSeparator.new())
	
	_tooltip_label = Label.new()
	_tooltip_label.text = "Hover or select an item for details..."
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_label.add_theme_font_size_override("font_size", 14)
	_tooltip_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	_tooltip_label.custom_minimum_size.y = 40
	main_vbox.add_child(_tooltip_label)
	main_vbox.add_child(HSeparator.new())
	
	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_tab_container)
	
	# ... (Existing Tab Building) ...
	var tabs = PhysicsTweakerSchema.get_tabs()
	_build_from_schema("Move", tabs["Move"])
	_build_from_schema("Cam", tabs["Cam"])
	_build_from_schema("Audio", tabs["Audio"])
	
	# Gym needs special handling
	var gym_tab = _create_scroll_tab("Gym")
	
	var presets_box = _create_foldable_section(gym_tab, "Presets")
	var grid_presets = _create_grid(presets_box)
	_add_gym_preset_btn(grid_presets, "Baby Steps", 1)
	_add_gym_preset_btn(grid_presets, "Classic", 2)
	_add_gym_preset_btn(grid_presets, "Wall Runner", 3)
	_add_gym_preset_btn(grid_presets, "Precision", 4)
	_add_gym_preset_btn(grid_presets, "Speedway", 5)
	_add_gym_preset_btn(grid_presets, "Flat Trainer", 6)
	_add_gym_preset_btn(grid_presets, "TUTORIAL", 7)
	_add_gym_preset_btn(grid_presets, "RANDOMIZE ALL", 0)
	
	var gym_schema = tabs["Gym"]
	for section_name in gym_schema:
		var content = _create_foldable_section(gym_tab, section_name)
		var grid = _create_grid(content)
		for p in gym_schema[section_name]:
			match p.type:
				"slider":
					_add_slider(grid, p.label, p.prop, p.min, p.max, p.default, p.step, p.target, p.tooltip)
				"check":
					_add_check(grid, p.label, p.prop, p.default, p.target, p.tooltip)
				"line_edit":
					_add_line_edit(grid, p.label, p.prop, p.default, p.target, p.tooltip)

	var spacer = Control.new()
	spacer.custom_minimum_size.y = 20
	gym_tab.add_child(spacer)
	
	var rb = Button.new()
	rb.text = "FORCE REBUILD"
	rb.custom_minimum_size.y = 40
	rb.pressed.connect(_on_rebuild_gym_pressed)
	gym_tab.add_child(rb)
	
	_build_tuning_tab()
	_build_data_tab()

func _create_menu_btn(text: String, callback: Callable) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(250, 50)
	btn.pressed.connect(callback)
	return btn


func _build_from_schema(tab_name: String, schema_dict: Dictionary) -> VBoxContainer:
	var tab = _create_scroll_tab(tab_name)
	
	for section_name in schema_dict:
		var content = _create_foldable_section(tab, section_name)
		var grid = _create_grid(content)
		for p in schema_dict[section_name]:
			match p.type:
				"slider":
					_add_slider(grid, p.label, p.prop, p.min, p.max, p.default, p.step, p.target, p.tooltip)
				"check":
					_add_check(grid, p.label, p.prop, p.default, p.target, p.tooltip)
				"line_edit":
					_add_line_edit(grid, p.label, p.prop, p.default, p.target, p.tooltip)
	return tab

func _create_foldable_section(parent: Control, title: String) -> VBoxContainer:
	var container = VBoxContainer.new()
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(container)
	
	var btn = Button.new()
	# Default closed
	btn.text = "▶ " + title
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.flat = true
	btn.add_theme_color_override("font_color", Color(0, 0.8, 1.0))
	container.add_child(btn)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 15)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.add_child(margin)
	
	var content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.visible = false # Default closed
	margin.add_child(content)
	
	btn.pressed.connect(func():
		content.visible = !content.visible
		btn.text = ("▼ " if content.visible else "▶ ") + title
	)
	
	return content

func _add_gym_preset_btn(parent: Control, label: String, style_id: int) -> void:
	var btn = Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func(): _apply_gym_style(style_id))
	parent.add_child(btn)

func _apply_gym_style(style_id: int) -> void:
	if gym_node:
		gym_node.apply_style(style_id)
		_update_ui_values()
		# Reset player
		if player:
			var reset_zone = get_tree().root.find_child("PlayerResetZone", true, false)
			if reset_zone:
				player.global_position = reset_zone.reset_position
				player.velocity = Vector3.ZERO
			else:
				# Fallback if no zone found
				player.global_position = Vector3(0, 1, 0)
				player.velocity = Vector3.ZERO

func _build_tuning_tab() -> void:
	var tab = _create_scroll_tab("Tuning")
	var content = _create_foldable_section(tab, "A/B Test Configuration")
	
	var info = Label.new()
	info.text = "Hover over any slider and press 'X' (Key) or 'X' (Gamepad) to mark it for tuning."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	content.add_child(info)
	content.add_child(HSeparator.new())
	
	_lbl_tuning_status = Label.new()
	_lbl_tuning_status.text = "0 Parameters Marked"
	content.add_child(_lbl_tuning_status)
	
	var g = _create_grid(content)
	_add_tuning_setting(g, "Duration (s)", "_tuning_duration", 10, 300, 60, 10)
	_add_tuning_setting(g, "Resets", "_tuning_max_resets", 1, 10, 3, 1)
	_add_tuning_setting(g, "Nudge %", "_tuning_nudge_amount", 0.01, 0.5, 0.1, 0.01)
	
	tab.add_child(HSeparator.new())
	
	_btn_start_tuning = Button.new()
	_btn_start_tuning.text = "START A/B TEST"
	_btn_start_tuning.custom_minimum_size.y = 50
	_btn_start_tuning.pressed.connect(_start_tuning)
	tab.add_child(_btn_start_tuning)
	
	# Voting UI (Hidden by default)
	_voting_container = VBoxContainer.new()
	_voting_container.visible = false
	_lab_panel.add_child(_voting_container) # Add to lab panel to overlay
	_voting_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	var bg = Panel.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0,0,0,0.9)
	bg.add_theme_stylebox_override("panel", style)
	_voting_container.add_child(bg)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	var v_center = VBoxContainer.new()
	v_center.set_anchors_preset(Control.PRESET_CENTER)
	bg.add_child(v_center)
	
	var lbl = Label.new()
	lbl.text = "Which configuration felt better?"
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v_center.add_child(lbl)
	
	v_center.add_child(HSeparator.new())
	
	var h_btns = HBoxContainer.new()
	h_btns.add_theme_constant_override("separation", 20)
	v_center.add_child(h_btns)
	
	var btn_a = Button.new(); btn_a.text = "OPTION A"; btn_a.custom_minimum_size = Vector2(150, 60)
	btn_a.pressed.connect(func(): _finish_tuning(0))
	h_btns.add_child(btn_a)
	
	var btn_b = Button.new(); btn_b.text = "OPTION B"; btn_b.custom_minimum_size = Vector2(150, 60)
	btn_b.pressed.connect(func(): _finish_tuning(1))
	h_btns.add_child(btn_b)
	
	var btn_same = Button.new(); btn_same.text = "NO DIFFERENCE"; btn_same.custom_minimum_size = Vector2(150, 60)
	btn_same.pressed.connect(func(): _finish_tuning(-1))
	h_btns.add_child(btn_same)

func _add_tuning_setting(parent: Control, label: String, prop: String, min_v: float, max_v: float, default: float, step: float) -> void:
	var l = Label.new(); l.text = label
	parent.add_child(l)
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v; s.max_value = max_v; s.step = step; s.value = default
	parent.add_child(s)
	var v = Label.new(); v.text = str(default); v.custom_minimum_size.x = 50
	parent.add_child(v)
	s.value_changed.connect(func(val): 
		set(prop, val)
		v.text = str(val)
	)

# [REMOVED OLD BUILDERS - Now using PhysicsTweakerSchema]

func _build_data_tab() -> void:

	var tab = _create_scroll_tab("Data")
	var vbox = tab
	
	var btn_log = Button.new(); btn_log.text = "START LOGGING"; btn_log.pressed.connect(_on_start_log_pressed)
	vbox.add_child(btn_log)
	
	var btn_stop = Button.new(); btn_stop.text = "STOP & SAVE"; btn_stop.pressed.connect(_on_stop_log_pressed)
	vbox.add_child(btn_stop)
	
	vbox.add_child(HSeparator.new())
	
	var btn_rep = Button.new(); btn_rep.text = "REPLAY LAST"; btn_rep.pressed.connect(_on_replay_pressed)
	vbox.add_child(btn_rep)
	
	vbox.add_child(HSeparator.new())
	
	var btn_save = Button.new(); btn_save.text = "SAVE PRESET (user://)"; btn_save.pressed.connect(_on_save_preset_pressed)
	vbox.add_child(btn_save)
	
	var btn_load = Button.new(); btn_load.text = "LOAD PRESET (user://)"; btn_load.pressed.connect(_on_load_preset_pressed)
	vbox.add_child(btn_load)
	
	var btn_dir = Button.new(); btn_dir.text = "OPEN FOLDER"; btn_dir.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path("user://")))
	vbox.add_child(btn_dir)
	
	var btn_export = Button.new(); btn_export.text = "EXPORT FEEDBACK"; btn_export.pressed.connect(_export_playtest_data)
	btn_export.add_theme_color_override("font_color", Color.GREEN)
	vbox.add_child(btn_export)
	
	vbox.add_child(HSeparator.new())
	
	var btn_res = Button.new(); btn_res.text = "RESET TO DEFAULTS"; btn_res.pressed.connect(_on_reset_pressed)
	vbox.add_child(btn_res)

# --- Helper Builders ---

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

# func _add_header(parent: Control, text: String) -> void:
# 	var l = Label.new()
# 	l.text = text
# 	l.add_theme_color_override("font_color", Color(0, 0.8, 1.0))
# 	parent.add_child(l)

func _add_slider(parent: Control, label: String, prop: String, min_v: float, max_v: float, default: float, step: float, target_type: String, tooltip: String = "") -> void:
	var l = Label.new(); l.text = label
	l.tooltip_text = tooltip
	parent.add_child(l)
	
	var s = HSlider.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.min_value = min_v; s.max_value = max_v; s.step = step; s.value = default
	s.tooltip_text = tooltip
	s.focus_entered.connect(func(): _show_tooltip(tooltip))
	s.focus_exited.connect(_hide_tooltip)
	s.mouse_entered.connect(func(): _show_tooltip(tooltip))
	s.mouse_exited.connect(_hide_tooltip)
	s.gui_input.connect(func(ev): _on_slider_input(ev, prop))
	parent.add_child(s)
	
	var v = Label.new(); v.text = str(default); v.custom_minimum_size.x = 50
	v.tooltip_text = tooltip
	parent.add_child(v)
	
	_sliders[prop] = {
		"slider": s,
		"label": v,
		"label_node": l,
		"prop": prop,
		"target_type": target_type,
		"container_nodes": [l, s, v]
	}
	
	s.value_changed.connect(func(val): _on_value_changed(prop, val))

func _on_slider_input(event: InputEvent, prop: String) -> void:
	var gamepad_x = (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_X and event.pressed)
	if event.is_action_pressed("ui_text_backspace") or (event is InputEventKey and event.keycode == KEY_X and event.pressed) or gamepad_x:
		_toggle_mark_param(prop)
		get_viewport().set_input_as_handled()

func _toggle_mark_param(prop: String) -> void:
	if prop in _marked_params:
		_marked_params.erase(prop)
	else:
		_marked_params.append(prop)
	_update_marked_visuals()

func _update_marked_visuals() -> void:
	for p in _sliders:
		var data = _sliders[p]
		if data.has("label_node"):
			var l = data.label_node as Label
			if p in _marked_params:
				l.add_theme_color_override("font_color", Color.YELLOW)
				l.text = "* " + l.text.trim_prefix("* ")
			else:
				l.remove_theme_color_override("font_color")
				l.text = l.text.trim_prefix("* ")
	
	if _lbl_tuning_status:
		_lbl_tuning_status.text = "%d Parameters Marked" % _marked_params.size()
		_btn_start_tuning.disabled = _marked_params.is_empty()

func _add_check(parent: Control, label: String, prop: String, default: bool, target_type: String, tooltip: String = "") -> void:
	var l = Label.new(); l.text = label
	l.tooltip_text = tooltip
	parent.add_child(l)
	
	var c = CheckBox.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.button_pressed = default
	c.tooltip_text = tooltip
	c.focus_entered.connect(func(): _show_tooltip(tooltip))
	c.focus_exited.connect(_hide_tooltip)
	c.mouse_entered.connect(func(): _show_tooltip(tooltip))
	c.mouse_exited.connect(_hide_tooltip)
	parent.add_child(c)
	
	var spacer = Control.new()
	parent.add_child(spacer)
	
	_sliders[prop] = {
		"check": c,
		"prop": prop,
		"target_type": target_type,
		"container_nodes": [l, c, spacer]
	}
	
	c.toggled.connect(func(val): _on_value_changed(prop, val))

func _add_line_edit(parent: Control, label: String, prop: String, default: String, target_type: String, tooltip: String = "") -> void:
	var l = Label.new(); l.text = label
	l.tooltip_text = tooltip
	parent.add_child(l)
	
	var le = LineEdit.new()
	le.text = default
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.tooltip_text = tooltip
	le.focus_entered.connect(func(): _show_tooltip(tooltip))
	le.focus_exited.connect(_hide_tooltip)
	le.mouse_entered.connect(func(): _show_tooltip(tooltip))
	le.mouse_exited.connect(_hide_tooltip)
	parent.add_child(le)
	
	parent.add_child(Control.new())
	
	_sliders[prop] = {
		"line_edit": le,
		"prop": prop,
		"target_type": target_type
	}
	
	le.text_changed.connect(func(val): _on_value_changed(prop, val))

func _show_tooltip(text: String) -> void:
	if _tooltip_label and not text.is_empty():
		_tooltip_label.text = text

func _hide_tooltip() -> void:
	if _tooltip_label:
		# Don't clear immediately if moving to another focusable? 
		# Actually for focus, it's fine as new focus happens instantly.
		# For mouse, it's also fine.
		# We might want a default text.
		_tooltip_label.text = "Hover or select an item for details..."

# --- Logic ---

func _get_target_object(type: String) -> Object:
	match type:
		"movement": return movement_config
		"audio": return audio_config
		"gym": return gym_node
		"player": return player
		"camera": return player.camera_controller if player else null
	return null

func _on_value_changed(prop: String, value: Variant) -> void:
	if prop == "gym_seed" and value is String:
		value = int(value)
	
	var data = _sliders.get(prop)
	if not data: return
	
	# Update Label UI if slider
	if data.has("label") and (value is float or value is int):
		if prop == "auto_jump":
			data.label.text = ["OFF", "HOLD", "ALWAYS"][int(value)]
		elif prop == "wall_side_mode":
			data.label.text = ["RND", "LEFT", "RIGHT"][int(value)]
		else:
			data.label.text = "%.2f" % value
	
	# Apply to Target
	var target = _get_target_object(data.target_type)
	if target:
		if data.target_type == "movement" and player:
			player.rpc("tune_movement_param", prop, value)
		else:
			target.set(prop, value)
		param_changed.emit(prop, value)
	
	# Special Handling for visibility/rebuilds
	# (Removed old auto-spacing visibility logic)

func _update_ui_values() -> void:
	for prop in _sliders:
		var data = _sliders[prop]
		var target = _get_target_object(data.target_type)
		if not target: continue
		
		var val = target.get(prop)
		if val == null: continue
		
		if data.has("slider"):
			data.slider.set_value_no_signal(val)
			if prop == "auto_jump":
				data.label.text = ["OFF", "HOLD", "ALWAYS"][int(val)]
			else:
				data.label.text = "%.2f" % val
		elif data.has("check"):
			data.check.set_pressed_no_signal(val)
		elif data.has("line_edit"):
			data.line_edit.text = str(val)

func _store_defaults() -> void:
	for prop in _sliders:
		var data = _sliders[prop]
		var target = _get_target_object(data.target_type)
		if target:
			_defaults[prop] = target.get(prop)

# func _update_gym_visibility() -> void:
# 	if not gym_node: return
# 	var auto = gym_node.use_auto_spacing
# 	
# 	_set_visible("difficulty_start", auto)
# 	_set_visible("difficulty_end", auto)
# 	_set_visible("start_gap", !auto)
# 	_set_visible("gap_increment", !auto)
# 	_set_visible("strafe_power", !auto)

func _set_visible(prop: String, is_visible: bool) -> void:
	if _sliders.has(prop) and _sliders[prop].has("container_nodes"):
		for node in _sliders[prop]["container_nodes"]:
			node.visible = is_visible

func _on_reset_pressed() -> void:
	for prop in _defaults:
		var val = _defaults[prop]
		var data = _sliders[prop]
		var target = _get_target_object(data.target_type)
		if target: target.set(prop, val)
	_update_ui_values()
	if gym_node: gym_node.build_gym = true

func _on_rebuild_gym_pressed() -> void:
	if gym_node:
		gym_node.gym_seed = 0 # 0 triggers random
		_update_ui_values()

func _start_tuning() -> void:
	if _marked_params.is_empty(): return
	
	# 1. Capture Config A (Base)
	_tuning_config_a = {}
	_tuning_config_b = {}
	
	for prop in _marked_params:
		var target = _get_target_object(_sliders[prop].target_type)
		if target:
			var base_val = target.get(prop)
			_tuning_config_a[prop] = base_val
			
			# 2. Generate Config B (Nudged)
			var nudge = base_val * _tuning_nudge_amount
			# Randomize direction per param
			var dir = 1 if randf() > 0.5 else -1
			_tuning_config_b[prop] = base_val + (nudge * dir)
	
	# 3. Setup Order
	_tuning_order = [_tuning_config_a, _tuning_config_b]
	_tuning_order.shuffle() # Blind test
	
	# 4. Start Phase 1
	_current_tuning_phase_idx = 0
	_apply_tuning_config(_tuning_order[0])
	_start_phase(1)
	
	# Hide UI to let them play
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false

func _start_phase(phase_num: int) -> void:
	_tuning_state = phase_num if phase_num == 1 else 3 # Map 1->1, 2->3 (Phase 2 state)
	_tuning_timer = _tuning_duration
	_tuning_resets = 0
	
	# Notify user?
	var msg = Label.new()
	msg.text = "STARTING PHASE %d" % phase_num
	msg.add_theme_font_size_override("font_size", 40)
	msg.add_theme_color_override("font_color", Color.YELLOW)
	add_child(msg)
	msg.set_anchors_preset(Control.PRESET_CENTER)
	
	# Fade out msg
	var tw = create_tween()
	tw.tween_property(msg, "modulate:a", 0.0, 2.0)
	tw.tween_callback(msg.queue_free)
	
	# Reset Player
	if player:
		var reset_zone = get_tree().root.find_child("PlayerResetZone", true, false)
		if reset_zone:
			player.global_position = reset_zone.reset_position
			player.velocity = Vector3.ZERO

func _process_tuning(delta: float) -> void:
	if _tuning_state == 1 or _tuning_state == 3: # Phases
		_tuning_timer -= delta
		if _tuning_timer <= 0:
			_advance_phase()

func notify_reset() -> void:
	if _tuning_state == 1 or _tuning_state == 3:
		_tuning_resets += 1
		if _tuning_resets >= _tuning_max_resets:
			_advance_phase()

func _advance_phase() -> void:
	if _tuning_state == 1:
		_tuning_state = 2 # Intermission
		_current_tuning_phase_idx = 1
		_apply_tuning_config(_tuning_order[1])
		
		# Show Intermission / Start Phase 2 immediately for flow?
		_start_phase(2) 
		
	elif _tuning_state == 3:
		_end_tuning()

func _end_tuning() -> void:
	_tuning_state = 4
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	
	_voting_container.visible = true
	_voting_container.get_node("Panel/VBoxContainer/Label").text = "Test Complete.\nWhich phase felt better?"

func _finish_tuning(choice: int) -> void:
	# choice: 0=A(First), 1=B(Second), -1=Same
	
	var winner_config = {}
	
	if choice == -1:
		# Revert to original (A)
		winner_config = _tuning_config_a
		print("Tuning: No preference. Reverting.")
	else:
		winner_config = _tuning_order[choice]
		print("Tuning: User chose option %d" % choice)
	
	_apply_tuning_config(winner_config)
	
	# Update UI sliders to match winner
	_update_ui_values()
	
	_tuning_state = 0
	_voting_container.visible = false
	visible = true # Stay open to see results

func _apply_tuning_config(cfg: Dictionary) -> void:
	for prop in cfg:
		var target = _get_target_object(_sliders[prop].target_type)
		if target:
			target.set(prop, cfg[prop])
	
	# Rebuild if gym changed
	var gym_changed = false
	for prop in cfg:
		if _sliders[prop].target_type == "gym":
			gym_changed = true
			break
	if gym_changed and gym_node:
		gym_node.build_gym = true

# --- Logging & Data ---

func _on_start_log_pressed() -> void:
	if player and player.metrics_logger:
		if gym_node: player.metrics_logger.current_gym_seed = gym_node.gym_seed
		player.metrics_logger.start_logging()

func _on_stop_log_pressed() -> void:
	if player and player.metrics_logger: player.metrics_logger.stop_logging()

func _on_replay_pressed() -> void:
	var rm = get_tree().root.find_child("ReplayManager", true, false)
	if rm:
		get_tree().paused = false; visible = false
		rm.play_log("user://physics_log.csv")

func _export_playtest_data() -> void:
	var timestamp = Time.get_datetime_string_from_system().replace(":", "-")
	var filename = "user://feedback_%s.cfg" % timestamp
	var f = FileAccess.open(filename, FileAccess.WRITE)
	
	f.store_line("# FEEDBACK EXPORT: " + timestamp)
	
	# Store Configs
	for prop in _sliders:
		var data = _sliders[prop]
		var target = _get_target_object(data.target_type)
		if target:
			f.store_line("%s,%s,%s" % [data.target_type, prop, target.get(prop)])
			
	f.close()
	
	# Feedback Notification
	if _velocity_label:
		var original = _velocity_label.text
		_velocity_label.text = "SAVED: " + filename
		var t = create_tween()
		t.tween_callback(func(): _velocity_label.text = original).set_delay(3.0)
	
	# Also ensure logs are saved
	if player and player.metrics_logger:
		player.metrics_logger.stop_logging() # Flushes file

func _on_save_preset_pressed() -> void:
	var f = FileAccess.open("user://custom_preset.cfg", FileAccess.WRITE)
	# Simple CSV format: type,prop,value
	for prop in _sliders:
		var data = _sliders[prop]
		var target = _get_target_object(data.target_type)
		if target:
			f.store_line("%s,%s,%s" % [data.target_type, prop, target.get(prop)])
	f.close()

func _on_load_preset_pressed() -> void:
	if not FileAccess.file_exists("user://custom_preset.cfg"): return
	var f = FileAccess.open("user://custom_preset.cfg", FileAccess.READ)
	while f.get_position() < f.get_length():
		var line = f.get_line().split(",")
		if line.size() < 3: continue
		var type = line[0]; var prop = line[1]; var val = line[2]
		
		# Type cast value
		var typed_val
		if val.is_valid_float(): typed_val = float(val)
		elif val.is_valid_int(): typed_val = int(val)
		elif val == "true": typed_val = true
		elif val == "false": typed_val = false
		else: typed_val = val
		
		var target = _get_target_object(type)
		if target: target.set(prop, typed_val)
		
	f.close()
	_update_ui_values()
	if gym_node: gym_node.build_gym = true
