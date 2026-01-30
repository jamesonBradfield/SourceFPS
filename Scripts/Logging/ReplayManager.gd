extends Node
class_name ReplayManager

## Handles parsing and playback of physics CSV logs.
## Spawns a "Ghost" mesh to visualize the recorded movement.

@export var ghost_material: StandardMaterial3D

var _ghost_mesh: MeshInstance3D
var _death_markers: Array[Node3D] = []
var _data: Array[Dictionary] = []
var _is_playing: bool = false
var _current_index: int = 0
var _playback_speed: float = 1.0

# Interpolation variables
var _tick_timer: float = 0.0
# Assuming constant physics tick rate from log (usually 1/60)
# We can try to auto-detect or default to 0.0166
var _frame_delta: float = 0.01666 

func _ready() -> void:
	_create_ghost()

func _create_ghost() -> void:
	if _ghost_mesh: return
	
	# Simple capsule ghost
	var mesh = CapsuleMesh.new()
	mesh.height = 2.0
	mesh.radius = 0.5
	
	_ghost_mesh = MeshInstance3D.new()
	_ghost_mesh.mesh = mesh
	_ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	if ghost_material:
		_ghost_mesh.material_override = ghost_material
	else:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0, 1, 1, 0.5) # Semi-transparent Cyan
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mesh.material_override = mat
		
	add_child(_ghost_mesh)
	_ghost_mesh.visible = false

func play_log(file_path: String) -> void:
	if not FileAccess.file_exists(file_path):
		push_error("Replay file not found: " + file_path)
		return
		
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file: return
	
	_data.clear()
	for m in _death_markers: m.queue_free()
	_death_markers.clear()
	
	# Read Header (First line might be metadata now)
	var first_line = file.get_line()
	var seed_found = 0
	
	if first_line.begins_with("#"):
		# Parse Metadata
		if "gym_seed=" in first_line:
			var split = first_line.split("=")
			if split.size() > 1:
				seed_found = int(split[1])
				
		# Get actual CSV header next
		file.get_csv_line() 
	else:
		# Old format or no meta, first line was CSV header
		# (But file.get_line() consumes it, so we are good? 
		# Wait, get_line returns raw string. get_csv_line returns array.
		# If we called get_line, we consumed the first row.)
		
		# If it wasn't a comment, it was likely the header: "timestamp,pos_x..."
		pass
	
	# Apply Seed if found (Rebuild Gym)
	if seed_found != 0:
		print("Replay: Found seed %d. Rebuilding Gym..." % seed_found)
		var gym = get_tree().root.find_child("BhopGym", true, false)
		if gym:
			gym.gym_seed = seed_found
			gym.build_gym = true # Trigger generation
	
	# Parse Rows
	while file.get_position() < file.get_length():
		var line = file.get_csv_line()
		if line.size() < 4: continue
		
		# Store essential frame data
		# We assume pos_x is index 1, pos_y is 2, pos_z is 3 (based on MetricsLogger)
		var frame = {
			"pos": Vector3(float(line[1]), float(line[2]), float(line[3])),
			# "vel": Vector3(float(line[4]), float(line[5]), float(line[6])) 
		}
		_data.append(frame)
	
	file.close()
	
	if _data.size() > 0:
		print("Replay loaded: %d frames" % _data.size())
		_load_events(file_path.replace("physics_log.csv", "events_log.csv"))
		_start_playback()
	else:
		push_warning("Replay file was empty.")

func _start_playback() -> void:
	_current_index = 0
	_is_playing = true
	_ghost_mesh.visible = true
	_tick_timer = 0.0
	
	# Set initial pos
	_ghost_mesh.global_position = _data[0].pos

func stop_playback() -> void:
	_is_playing = false
	_ghost_mesh.visible = false
	for m in _death_markers: m.queue_free()
	_death_markers.clear()

func _load_events(file_path: String) -> void:
	if not FileAccess.file_exists(file_path): return
	
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file: return
	
	# Skip Header
	file.get_csv_line()
	
	var death_mat = StandardMaterial3D.new()
	death_mat.albedo_color = Color.RED
	death_mat.emission_enabled = true
	death_mat.emission = Color.RED
	
	while file.get_position() < file.get_length():
		var line = file.get_csv_line()
		if line.size() < 5: continue
		
		var event_type = line[1]
		if event_type == "DEATH":
			var pos = Vector3(float(line[2]), float(line[3]), float(line[4]))
			_create_death_marker(pos, death_mat)
	
	file.close()

func _create_death_marker(pos: Vector3, mat: Material) -> void:
	var marker = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = 0.3
	mesh.height = 0.6
	marker.mesh = mesh
	marker.material_override = mat
	marker.global_position = pos
	add_child(marker)
	_death_markers.append(marker)

func _physics_process(delta: float) -> void:
	if not _is_playing or _data.is_empty():
		return
		
	# Simple frame stepping
	# In a real replay system we'd use the timestamp for precise delta
	# For now, we assume 1 log frame = 1 physics frame
	
	if _current_index < _data.size() - 1:
		var target_pos = _data[_current_index].pos
		_ghost_mesh.global_position = target_pos
		_current_index += 1
	else:
		# Loop or stop? Let's loop for analysis
		_current_index = 0
