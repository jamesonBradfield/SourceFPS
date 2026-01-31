extends Node

## NieceRandomizer: A silent auto-tuner that optimizes for fun.
## 
## Instead of chaotic "mutations", it makes subtle, silent shifts to physics
## and asks "How fun was that?" to learn her preferences.

@export var player: CharacterBody3D
@export var gym: BhopGym

@onready var feedback_ui: Control = $FeedbackUI
@onready var status_label: Label = $FeedbackUI/Panel/StatusLabel
@onready var up_button: Button = $FeedbackUI/Panel/HBoxContainer/Up
@onready var meh_button: Button = $FeedbackUI/Panel/HBoxContainer/Meh
@onready var down_button: Button = $FeedbackUI/Panel/HBoxContainer/Down

# Current values (starting from baseline)
var current_params = {
	# Gravity
	"gravity": 9.8,
	
	# Ground
	"ground_speed": 6.0,
	"ground_acceleration": 40.0,
	"ground_friction": 6.0,
	"stop_speed": 0.5,
	
	# Air
	"jump_impulse": 4.5,
	"air_accel": 500.0,
	"air_speed_limit": 2.0,
	"bhop_buffer": 0.1,
	
	# Wall Run
	"wall_speed": 12.0,
	"wall_gravity": 4.0,
	"wall_jump_force": 8.0,
	"wall_climb_speed": 4.0,
	"wall_run_roll": 15.0,
	
	# Mantle
	"mantle_speed": 15.0,
	"mantle_boost": 5.0,
	
	# Level Generation (Gym)
	"plat_size": 15.0,
	"start_gap": 4.0,
	"gap_inc": 0.5,
	"wall_freq": 5,
	"wall_len": 10.0,
	"obs_chance": 0.25,
	"wall_gap_scale": 1.5
}

var _last_params = {} # To revert or compare
var _rng = RandomNumberGenerator.new()
var _history: Array = []
var _default_head_y: float = 1.5
var _default_base_fov: float = 75.0

# Optimization State
var _active_key: String = ""
var _tuning_direction: int = 0 # -1 or 1
var _last_good_params: Dictionary = {}

var _log_path: String = "user://niece_feedback_log.jsonl"

func _ready() -> void:
	_rng.randomize()
	feedback_ui.hide()
	
	_load_history()
	
	if not player:
		player = get_tree().get_first_node_in_group("player")
	
	if player:
		_default_head_y = player.head.position.y
		_default_base_fov = player.base_fov
	
	var reset_zone = get_parent().find_child("Area3D", true)
	if reset_zone:
		reset_zone.body_entered.connect(_on_player_died)
		
	$FeedbackUI/Panel/HBoxContainer/Up.pressed.connect(_on_thumbs_up)
	$FeedbackUI/Panel/HBoxContainer/Meh.pressed.connect(_on_not_sure)
	$FeedbackUI/Panel/HBoxContainer/Down.pressed.connect(_on_thumbs_down)
	
	# Initial baseline
	_last_good_params = current_params.duplicate()
	_pick_new_tuning_target()
	_apply_params()

func _on_player_died(body: Node) -> void:
	if body == player:
		if not body.is_multiplayer_authority(): return
		
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		status_label.text = "How much fun was that run?"
		feedback_ui.show()
		# Enable controller navigation by grabbing focus
		up_button.grab_focus()

func _on_thumbs_up() -> void:
	_submit_feedback(true, false)

func _on_thumbs_down() -> void:
	_submit_feedback(false, false)

func _on_not_sure() -> void:
	_submit_feedback(false, true)

func _submit_feedback(liked: bool, unsure: bool) -> void:
	var entry = {
		"timestamp": Time.get_unix_time_from_system(),
		"params": current_params.duplicate(), 
		"liked": liked, 
		"unsure": unsure, 
		"key": _active_key, 
		"dir": _tuning_direction
	}
	
	_history.append(entry)
	_log_feedback_to_disk(entry)
	
	feedback_ui.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	if unsure:
		print(">>> TUNER: Not sure. Skipping [%s] and picking new target." % _active_key)
		# Revert to last good state effectively ignores this experiment
		current_params = _last_good_params.duplicate() 
		_pick_new_tuning_target()
		_apply_params()
	else:
		_tune_incrementally(liked)

func _pick_new_tuning_target() -> void:
	var keys = current_params.keys()
	_active_key = keys[_rng.randi() % keys.size()]
	_tuning_direction = 1 if _rng.randf() > 0.5 else -1
	print(">>> TUNER: Switching target to [%s] Direction: [%d]" % [_active_key, _tuning_direction])

func _tune_incrementally(liked: bool) -> void:
	if liked:
		# She liked it! Keep going in this direction.
		print(">>> TUNER: Liked! Nudging [%s] further." % _active_key)
		_last_good_params = current_params.duplicate() # Save this as new baseline
		# No change to key or direction, just apply next nudge
	else:
		# She hated it. Revert and switch.
		print(">>> TUNER: Disliked. Reverting [%s] and picking new target." % _active_key)
		current_params = _last_good_params.duplicate() # Revert to last known good
		_pick_new_tuning_target() # Pick something else to mess with
	
	# Apply the nudge (either further on current, or start on new)
	_nudge_active_param()
	_apply_params()

func _nudge_active_param() -> void:
	# Define step sizes per variable type?
	# For now, percentage based is easiest generic solution
	var step = 0.10 # 10% change
	
	# Integer handling
	if _active_key in ["wall_freq", "wall_side_mode"]:
		var val = int(current_params[_active_key])
		val += _tuning_direction
		current_params[_active_key] = val
	else:
		# Float handling
		var val = current_params[_active_key]
		# Additive or Multiplicative? Multiplicative scales better across ranges.
		if _tuning_direction > 0:
			val *= (1.0 + step)
		else:
			val *= (1.0 - step)
		current_params[_active_key] = val

	# --- Safety Clamps ---
	# Physics
	current_params["gravity"] = clamp(current_params["gravity"], 2.0, 30.0)
	current_params["ground_speed"] = clamp(current_params["ground_speed"], 4.0, 20.0)
	current_params["ground_acceleration"] = clamp(current_params["ground_acceleration"], 5.0, 100.0)
	current_params["ground_friction"] = clamp(current_params["ground_friction"], 0.1, 15.0)
	current_params["stop_speed"] = clamp(current_params["stop_speed"], 0.1, 2.0)
	
	current_params["jump_impulse"] = clamp(current_params["jump_impulse"], 3.0, 15.0)
	current_params["air_accel"] = clamp(current_params["air_accel"], 50.0, 2000.0)
	current_params["air_speed_limit"] = clamp(current_params["air_speed_limit"], 0.5, 10.0)
	current_params["bhop_buffer"] = clamp(current_params["bhop_buffer"], 0.0, 0.5)
	
	current_params["wall_speed"] = clamp(current_params["wall_speed"], 5.0, 25.0)
	current_params["wall_gravity"] = clamp(current_params["wall_gravity"], 0.0, 10.0)
	current_params["wall_jump_force"] = clamp(current_params["wall_jump_force"], 2.0, 15.0)
	current_params["wall_climb_speed"] = clamp(current_params["wall_climb_speed"], 0.0, 10.0)
	current_params["wall_run_roll"] = clamp(current_params["wall_run_roll"], 0.0, 45.0)
	
	current_params["mantle_speed"] = clamp(current_params["mantle_speed"], 5.0, 25.0)
	current_params["mantle_boost"] = clamp(current_params["mantle_boost"], 1.0, 10.0)

	# Level Gen
	current_params["plat_size"] = clamp(current_params["plat_size"], 2.0, 30.0)
	current_params["start_gap"] = clamp(current_params["start_gap"], 2.0, 10.0)
	current_params["gap_inc"] = clamp(current_params["gap_inc"], 0.0, 2.0)
	current_params["wall_freq"] = clamp(int(current_params["wall_freq"]), 2, 10)
	current_params["wall_len"] = clamp(current_params["wall_len"], 5.0, 30.0)
	current_params["obs_chance"] = clamp(current_params["obs_chance"], 0.0, 1.0)
	current_params["wall_gap_scale"] = clamp(current_params["wall_gap_scale"], 1.0, 3.0)

func _apply_params() -> void:
	# Reset visual/state bugs (using captured scene defaults)
	if player:
		player.head.position.y = _default_head_y
		player.base_fov = _default_base_fov
		
		# Apply Physics
		ProjectSettings.set_setting("physics/3d/default_gravity", current_params["gravity"])
		
		player.ground_speed = current_params["ground_speed"]
		player.ground_acceleration = current_params["ground_acceleration"]
		player.ground_friction = current_params["ground_friction"]
		player.stop_speed = current_params["stop_speed"]
		
		player.jump_impulse = current_params["jump_impulse"]
		player.air_acceleration = current_params["air_accel"]
		player.air_speed_limit = current_params["air_speed_limit"]
		player.bhop_buffer_time = current_params["bhop_buffer"]
		
		player.wall_run_speed = current_params["wall_speed"]
		player.wall_run_gravity = current_params["wall_gravity"]
		player.wall_jump_force = current_params["wall_jump_force"]
		player.wall_climb_speed = current_params["wall_climb_speed"]
		player.wall_run_roll = current_params["wall_run_roll"]
		
		player.mantle_speed = current_params["mantle_speed"]
		player.mantle_forward_boost = current_params["mantle_boost"]
	
	# Apply Level Gen
	if gym:
		gym.platform_size = Vector3(current_params["plat_size"], 1.0, 9.0) # Keep Y/Z mostly stable for now or randomize Z?
		gym.platform_size.z = current_params["plat_size"] * 0.6 # Aspect ratio
		
		gym.start_gap = current_params["start_gap"]
		gym.gap_increment = current_params["gap_inc"]
		gym.wall_frequency = int(current_params["wall_freq"])
		gym.wall_length = current_params["wall_len"]
		gym.obstacle_chance = current_params["obs_chance"]
		gym.wall_gap_scale = current_params["wall_gap_scale"]
		
		gym.build_gym = true
	
	print("Silent Tune Applied: ", current_params)

func _log_feedback_to_disk(entry: Dictionary) -> void:
	var file = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	if not file:
		# If file doesn't exist, create it
		file = FileAccess.open(_log_path, FileAccess.WRITE)
	
	if file:
		file.seek_end()
		file.store_line(JSON.stringify(entry))
		file.close()
		print(">>> TUNER: Logged feedback to ", _log_path)

func _load_history() -> void:
	if not FileAccess.file_exists(_log_path):
		print(">>> TUNER: No previous history found.")
		return
		
	var file = FileAccess.open(_log_path, FileAccess.READ)
	if not file: return
	
	print(">>> TUNER: Loading history...")
	while file.get_position() < file.get_length():
		var line = file.get_line()
		if line.strip_edges().is_empty(): continue
		
		var json = JSON.new()
		var error = json.parse(line)
		if error == OK:
			_history.append(json.data)
	
	print(">>> TUNER: Loaded %d history entries." % _history.size())
