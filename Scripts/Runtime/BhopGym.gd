@tool
class_name BhopGym
extends Node3D

## -----------------------------------------------------------------------------
## ROBUST BHOP GYM GENERATOR
## -----------------------------------------------------------------------------

signal gym_generated

# --- CONFIGURATION ---

@export var build_gym: bool = false:
	set(value):
		if value:
			generate()
			build_gym = false

@export_group("Gym Settings")
@export var current_style: int = 7: # Default to Tutorial
	set(value):
		current_style = value
		if not Engine.is_editor_hint(): generate()

@export var gym_seed: int = 0:
	set(value):
		gym_seed = value
		if not Engine.is_editor_hint() and current_style == GymStyle.RANDOM:
			generate()

@export_group("Resources")
@export var movement_config: MovementConfig
@export var platform_material: Material = preload("res://Scripts/Runtime/Gym/grid_material.tres")
@export var guide_wall_material: Material = preload("res://Scripts/Runtime/Gym/guide_material.tres")

# --- PRESET SETTINGS (EXPOSED AS FLOATS FOR UI) ---

@export_group("Flat Trainer")
@export var flat_width: float = 12.0
@export var flat_length: float = 500.0

@export_group("Gap Test")
@export var gap_start: float = 3.0
@export var gap_increment: float = 0.5
@export var gap_width: float = 6.0
@export var gap_length: float = 6.0

@export_group("Wall Gauntlet")
@export var wall_run_length: float = 15.0
@export var wall_run_dist: float = 12.0
@export var wall_run_height: float = 4.0

@export_group("Procedural")
@export var proc_diff_min: float = 0.1
@export var proc_diff_max: float = 0.6
@export var proc_scale: float = 1.0

@export_group("Guide Walls")
@export var guide_wall_enabled: bool = false
@export var guide_wall_gap: float = 8.0
@export var guide_wall_height: float = 20.0


# --- INTERNAL STATE ---
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _z: float = 0.0

enum GymStyle {
	RANDOM = 0,
	BABY_STEPS = 1,
	CLASSIC = 2,
	WALL_RUNNER = 3,
	PRECISION = 4,
	SPEEDWAY = 5,
	FLAT_TRAINER = 6,
	TUTORIAL = 7
}

# --- MAIN GENERATION ---

func generate() -> void:
	if not is_inside_tree(): return
	
	# Cleanup
	for child in get_children():
		child.free()
	
	# RNG
	if gym_seed != 0:
		_rng.seed = gym_seed
	else:
		_rng.randomize()
		
	# Build
	match current_style:
		GymStyle.FLAT_TRAINER:
			_build_flat_trainer()
		GymStyle.BABY_STEPS:
			_build_gap_sequence()
		GymStyle.PRECISION:
			_build_gap_sequence()
		GymStyle.WALL_RUNNER:
			_build_wall_gauntlet()
		GymStyle.CLASSIC:
			_build_procedural_course()
		GymStyle.SPEEDWAY:
			_build_procedural_course()
		GymStyle.RANDOM:
			_build_procedural_course()
		GymStyle.TUTORIAL:
			_build_meta_tutorial()

	emit_signal("gym_generated")

# --- BUILDERS ---

func _build_meta_tutorial() -> void:
	# Convention: _z = front edge of next element (player approaches from +Z)
	# Boxes are centered, so front edge at _z means center at _z - (length * 0.5)
	# After spawning, advance _z to back edge: _z -= length
	
	_z = 0.0
	
	# Intro platform - player spawns here
	var intro_len := 10.0
	_spawn_box(Vector3(0, 0, -intro_len * 0.5), Vector3(10, 1, intro_len), platform_material)
	_spawn_label(Vector3(0, 2.5, 0), "CALIBRATION COURSE")
	_z = -intro_len
	
	# Get Schema - only build stations for sections with dedicated geometry
	var schema: Dictionary = PhysicsTweakerSchema.get_tabs()["Move"]
	var station_map := {
		"Ground": "_station_ground",
		"Air": "_station_air",
		"Wall Run": "_station_wall",
		"Mantle": "_station_mantle"
	}
	
	for section in schema:
		if not station_map.has(section):
			continue
		
		# Connector bridge (10 units)
		var conn_len := 10.0
		_spawn_box(Vector3(0, 0, _z - conn_len * 0.5), Vector3(8, 1, conn_len), platform_material)
		_z -= conn_len
		
		# Collect params for this section
		var params: PackedStringArray = []
		for p in schema[section]:
			params.append(p.prop)
		
		# Build station (each station advances _z internally)
		var method: String = station_map[section]
		call(method, section, ",".join(params))

	# Final connector
	var final_conn := 10.0
	_spawn_box(Vector3(0, 0, _z - final_conn * 0.5), Vector3(8, 1, final_conn), platform_material)
	_z -= final_conn
	
	# End platform
	var end_len := 12.0
	_spawn_box(Vector3(0, 0, _z - end_len * 0.5), Vector3(12, 1, end_len), platform_material)
	_spawn_label(Vector3(0, 2.5, _z - end_len * 0.5), "CALIBRATION COMPLETE")
	_spawn_trigger(Vector3(0, 2, _z - end_len * 0.5), Vector3(10, 4, 10), "Course Complete", "Gym", "Presets")

func _station_ground(section: String, params: String) -> void:
	# Ground station: flat runway with gate at end
	# _z = front edge on entry
	var length := 30.0
	var width := 8.0
	
	# Floor (centered)
	_spawn_box(Vector3(0, 0, _z - length * 0.5), Vector3(width, 1, length), platform_material)
	
	# Sign wall (right side, near front)
	_spawn_box(Vector3(width * 0.5 + 0.5, 2, _z - 4), Vector3(1, 4, 6), platform_material)
	_spawn_wall_text(Vector3(width * 0.5 - 0.1, 2.5, _z - 4), "TUNE: %s" % section.to_upper(), -90)
	
	# Gate (at back edge of station)
	var gate := _spawn_gate(Vector3(0, 2, _z - length + 1), Vector3(width, 4, 1))
	
	# Trigger (covers whole station)
	_spawn_trigger(Vector3(0, 2, _z - length * 0.5), Vector3(width, 4, length), "Tune %s" % section, "Move", section, params, gate)
	
	_z -= length

func _station_air(section: String, params: String) -> void:
	# Air station: launch platform → gap with pit → landing platform
	# _z = front edge on entry
	var plat_len := 8.0
	var gap := 6.0
	var width := 8.0
	var total := plat_len + gap + plat_len
	
	# Launch platform
	_spawn_box(Vector3(0, 0, _z - plat_len * 0.5), Vector3(width, 1, plat_len), platform_material)
	
	# Sign wall (right side)
	_spawn_box(Vector3(width * 0.5 + 0.5, 2, _z - 3), Vector3(1, 4, 5), platform_material)
	_spawn_wall_text(Vector3(width * 0.5 - 0.1, 2.5, _z - 3), "TUNE: %s" % section.to_upper(), -90)
	
	# Pit floor (lowered)
	var pit_center_z := _z - plat_len - gap * 0.5
	_spawn_box(Vector3(0, -3, pit_center_z), Vector3(width, 1, gap), platform_material)
	
	# Landing platform
	var land_center_z := _z - plat_len - gap - plat_len * 0.5
	_spawn_box(Vector3(0, 0, land_center_z), Vector3(width, 1, plat_len), platform_material)
	
	# Gate (at back edge of landing)
	var gate := _spawn_gate(Vector3(0, 2, _z - total + 1), Vector3(width, 4, 1))
	
	# Trigger (covers whole station)
	_spawn_trigger(Vector3(0, 2, _z - total * 0.5), Vector3(width, 4, total), "Tune %s" % section, "Move", section, params, gate)
	
	_z -= total

func _station_wall(section: String, params: String) -> void:
	# Wall run station: launch → pit with wall on right → landing
	# _z = front edge on entry
	var plat_len := 8.0
	var gap := 12.0
	var width := 8.0
	var total := plat_len + gap + plat_len
	
	# Launch platform
	_spawn_box(Vector3(0, 0, _z - plat_len * 0.5), Vector3(width, 1, plat_len), platform_material)
	
	# Sign wall (LEFT side - right has runnable wall)
	_spawn_box(Vector3(-width * 0.5 - 0.5, 2, _z - 3), Vector3(1, 4, 5), platform_material)
	_spawn_wall_text(Vector3(-width * 0.5 + 0.1, 2.5, _z - 3), "TUNE: %s" % section.to_upper(), 90)
	
	# Pit floor (lowered)
	var pit_center_z := _z - plat_len - gap * 0.5
	_spawn_box(Vector3(0, -3, pit_center_z), Vector3(width, 1, gap), platform_material)
	
	# Runnable wall (right side of pit)
	_spawn_box(Vector3(width * 0.5 - 0.5, 2, pit_center_z), Vector3(1, 6, gap), platform_material)
	
	# Landing platform
	var land_center_z := _z - plat_len - gap - plat_len * 0.5
	_spawn_box(Vector3(0, 0, land_center_z), Vector3(width, 1, plat_len), platform_material)
	
	# Gate (at back edge of landing)
	var gate := _spawn_gate(Vector3(0, 2, _z - total + 1), Vector3(width, 4, 1))
	
	# Trigger (covers whole station)
	_spawn_trigger(Vector3(0, 2, _z - total * 0.5), Vector3(width, 4, total), "Tune %s" % section, "Move", section, params, gate)
	
	_z -= total

func _station_mantle(section: String, params: String) -> void:
	# Mantle station: floor → raised ledge to climb
	# _z = front edge on entry
	var plat_len := 8.0
	var gap := 4.0
	var ledge_h := 2.0
	var width := 8.0
	var total := plat_len + gap + plat_len
	
	# Ground floor platform
	_spawn_box(Vector3(0, 0, _z - plat_len * 0.5), Vector3(width, 1, plat_len), platform_material)
	
	# Sign wall (right side)
	_spawn_box(Vector3(width * 0.5 + 0.5, 2, _z - 3), Vector3(1, 4, 5), platform_material)
	_spawn_wall_text(Vector3(width * 0.5 - 0.1, 2.5, _z - 3), "TUNE: %s" % section.to_upper(), -90)
	
	# Front wall of ledge (vertical climb surface)
	var wall_center_z := _z - plat_len - gap * 0.5
	_spawn_box(Vector3(0, ledge_h * 0.5, wall_center_z), Vector3(width, ledge_h, gap), platform_material)
	
	# Raised ledge platform
	var ledge_center_z := _z - plat_len - gap - plat_len * 0.5
	_spawn_box(Vector3(0, ledge_h, ledge_center_z), Vector3(width, 1, plat_len), platform_material)
	
	# Gate (at back edge of ledge, raised)
	var gate := _spawn_gate(Vector3(0, ledge_h + 2, _z - total + 1), Vector3(width, 4, 1))
	
	# Trigger (covers whole station)
	_spawn_trigger(Vector3(0, 2, _z - total * 0.5), Vector3(width, 6, total), "Tune %s" % section, "Move", section, params, gate)
	
	_z -= total

func _build_flat_trainer() -> void:
	var size = Vector3(flat_width, 1, flat_length)
	var center_pos = Vector3(0, 0, -(size.z * 0.5) + 5.0)
	
	_spawn_box(center_pos, size, platform_material)
	
	if guide_wall_enabled:
		_spawn_guide_walls(center_pos, size)
	
	_spawn_label(Vector3(0, 2.5, -5.0), "FLAT TRAINER\n(%.0fm)" % flat_length)

func _build_gap_sequence() -> void:
	var plat_size = Vector3(gap_width, 1, gap_length)
	
	# Runway
	var runway_len = 20.0
	_spawn_box(Vector3(0, 0, 5.0), Vector3(plat_size.x, 1, runway_len), platform_material)
	_spawn_label(Vector3(0, 2.5, 0), "GAP TEST\n(+.%dm/jump)" % (gap_increment*10))
	
	if guide_wall_enabled:
		_spawn_guide_walls(Vector3(0, 0, 5.0), Vector3(plat_size.x, 1, runway_len))
	
	var current_z = -(runway_len * 0.5) + 5.0
	var current_gap = gap_start
	
	for i in range(20):
		current_z -= current_gap
		var center_z = current_z - (plat_size.z * 0.5)
		var pos = Vector3(0, 0, center_z)
		
		_spawn_box(pos, plat_size, platform_material)
		_spawn_label(pos + Vector3(0, 2.5, 0), "%.1fm" % current_gap)
		
		if guide_wall_enabled:
			_spawn_guide_walls(pos, plat_size)
		
		current_z -= plat_size.z
		current_gap += gap_increment

func _build_wall_gauntlet() -> void:
	_spawn_box(Vector3(0, 0, 0), Vector3(8, 1, 20), platform_material)
	_spawn_label(Vector3(0, 2.5, 5), "WALL GAUNTLET")
	
	var current_z = -10.0
	
	for i in range(10):
		current_z -= wall_run_dist
		var side = -1 if i % 2 == 0 else 1
		var center_z = current_z - (wall_run_length * 0.5)
		
		# Wall
		var wall_offset = 5.0 * side
		var wall_pos = Vector3(wall_offset, wall_run_height, center_z)
		var wall_size = Vector3(1, 8, wall_run_length)
		_spawn_box(wall_pos, wall_size, platform_material)
		
		# Landing
		var land_z = center_z - (wall_run_length * 0.5) - 2.0
		var land_pos = Vector3(0, 0, land_z)
		_spawn_box(land_pos, Vector3(4, 1, 4), platform_material)
		
		current_z = land_z - 2.0

func _build_procedural_course() -> void:
	_spawn_box(Vector3(0, 0, 0), Vector3(8, 1, 20), platform_material)
	_spawn_label(Vector3(0, 2.5, 5), "PROCEDURAL\n(Diff: %.1f-%.1f)" % [proc_diff_min, proc_diff_max])
	
	var current_z = -10.0
	var prev_height = 0.0
	
	for i in range(30):
		var progress = float(i) / 30.0
		var diff = lerp(proc_diff_min, proc_diff_max, progress)
		var gap = (4.0 + (diff * 6.0)) * proc_scale
		var height = prev_height + _rng.randf_range(-1.0, 1.0)
		
		current_z -= gap
		var size = Vector3(4.0 * proc_scale, 1, 4.0 * proc_scale)
		var pos = Vector3(0, height, current_z - (size.z * 0.5))
		
		_spawn_box(pos, size, platform_material)
		
		if i > 2 and _rng.randf() < 0.3:
			_spawn_obstacle(pos, size)
			
		current_z -= size.z
		prev_height = height

# func _build_tutorial_lobby() -> void:
# 	# Replaced by _build_meta_tutorial
# 	pass

# --- HELPERS ---

func _spawn_gate(pos: Vector3, size: Vector3) -> CSGBox3D:
	var box = CSGBox3D.new()
	box.size = size
	box.position = pos
	
	# Red semi-transparent material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0, 0, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	box.material = mat
	
	box.use_collision = true
	add_child(box)
	if Engine.is_editor_hint(): box.owner = get_tree().edited_scene_root
	return box

func _spawn_trigger(pos: Vector3, size: Vector3, msg: String, tab: String, section: String, req_param: String = "", gate: Node3D = null) -> void:
	var area = ZoneTrigger.new()
	area.name = "ZoneTrigger"
	area.message = msg
	area.target_tab = tab
	area.target_section = section
	area.required_param = req_param
	area.gate_node = gate
	area.position = pos
	
	# Add shape
	var col = CollisionShape3D.new()
	var shape = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	area.add_child(col)
	
	add_child(area)
	if Engine.is_editor_hint():
		area.owner = get_tree().edited_scene_root
		col.owner = get_tree().edited_scene_root

func _spawn_wall_text(pos: Vector3, text: String, rot_y: float) -> void:
	var lbl = Label3D.new()
	lbl.text = text
	lbl.font_size = 48
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.position = pos
	lbl.rotation_degrees.y = rot_y
	add_child(lbl)
	if Engine.is_editor_hint(): lbl.owner = get_tree().edited_scene_root

func _spawn_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var box = CSGBox3D.new()
	box.size = size
	box.position = pos
	box.material = mat
	box.use_collision = true
	add_child(box)
	if Engine.is_editor_hint(): box.owner = get_tree().edited_scene_root

func _spawn_guide_walls(center: Vector3, size: Vector3) -> void:
	var offset_x = (size.x * 0.5) + guide_wall_gap
	var wall_size = Vector3(1, guide_wall_height, size.z)
	var left = Vector3(center.x - offset_x, center.y + (guide_wall_height * 0.5), center.z)
	var right = Vector3(center.x + offset_x, center.y + (guide_wall_height * 0.5), center.z)
	_spawn_box(left, wall_size, guide_wall_material)
	_spawn_box(right, wall_size, guide_wall_material)

func _spawn_label(pos: Vector3, text: String) -> void:
	var lbl = Label3D.new()
	lbl.text = text
	lbl.font_size = 64
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = pos
	add_child(lbl)
	if Engine.is_editor_hint(): lbl.owner = get_tree().edited_scene_root

func _spawn_obstacle(pos: Vector3, platform_size: Vector3) -> void:
	var type = _rng.randi() % 3
	var obs = CSGBox3D.new()
	obs.material = platform_material
	obs.use_collision = true
	match type:
		0: 
			obs.size = Vector3(platform_size.x, 0.5, 0.5)
			obs.position = pos + Vector3(0, 0.75, 0)
		1: 
			obs.size = Vector3(1, 2, 1)
			obs.position = pos + Vector3(0, 1.5, 0)
		2: 
			obs.size = Vector3(platform_size.x, 0.2, 4)
			obs.position = pos + Vector3(0, 0.5, 0)
			obs.rotation_degrees.x = -15
	add_child(obs)
	if Engine.is_editor_hint(): obs.owner = get_tree().edited_scene_root

# --- UI PRESET APPLY ---

func apply_style(style_id: int) -> void:
	current_style = style_id
	match style_id:
		GymStyle.FLAT_TRAINER:
			guide_wall_enabled = true
		GymStyle.BABY_STEPS:
			gap_start = 3.0; gap_increment = 0.5
			gap_width = 6.0; gap_length = 6.0
			guide_wall_enabled = false
		GymStyle.PRECISION:
			gap_start = 4.0; gap_increment = 1.0
			gap_width = 2.0; gap_length = 2.0
			guide_wall_enabled = false
		GymStyle.CLASSIC:
			proc_diff_min = 0.1; proc_diff_max = 0.6; proc_scale = 1.0
		GymStyle.SPEEDWAY:
			proc_diff_min = 0.4; proc_diff_max = 0.8; proc_scale = 2.0
		GymStyle.TUTORIAL:
			guide_wall_enabled = false
	generate()
