@tool
class_name BhopGym
extends Node3D

## Procedural Bhop Gym Generator
##
## Refactored for ULW: Uses local RNG for deterministic seeding, 
## robust Path3D following, and expanded obstacle variety.

@export var build_gym: bool = false:
	set(value):
		if value:
			_generate_gym()
			build_gym = false

@export_group("Gym Settings")
@export var gym_seed: int = 0:
	set(value):
		if value == 0 and not Engine.is_editor_hint():
			gym_seed = randi() % 1000000
		else:
			gym_seed = value
		
		if gym_seed != 0:
			_randomize_params_from_seed()
		
		if not Engine.is_editor_hint():
			_generate_gym()

@export var start_gap: float = 4.0:
	set(value):
		start_gap = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var gap_increment: float = 0.5:
	set(value):
		gap_increment = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var platform_count: int = 20:
	set(value):
		platform_count = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var platform_size: Vector3 = Vector3(4, 1, 4)
@export var platform_material: StandardMaterial3D

@export_group("Physics & Difficulty")
@export var movement_config: MovementConfig
@export_range(1.0, 1.5) var strafe_power: float = 1.15 ## 1.0 = No strafe, 1.3 = Pro bhop
@export_range(0.1, 1.0) var difficulty_start: float = 0.5 ## Start at 50% max distance
@export_range(0.1, 1.0) var difficulty_end: float = 0.95 ## End at 95% max distance

@export_group("Walls & Obstacles")
@export var wall_frequency: int = 5: # Every Nth platform is a wall run
	set(value):
		wall_frequency = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var wall_length: float = 10.0:
	set(value):
		wall_length = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var wall_height: float = 6.0:
	set(value):
		wall_height = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var wall_gap_scale: float = 1.5:
	set(value):
		wall_gap_scale = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var wall_side_mode: int = 0: # 0: Random, 1: Left, 2: Right
	set(value):
		wall_side_mode = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var obstacle_chance: float = 0.2:
	set(value):
		obstacle_chance = value
		if not Engine.is_editor_hint():
			_generate_gym()
@export var obstacle_variety: int = 6: # Complexity level
	set(value):
		obstacle_variety = value
		if not Engine.is_editor_hint():
			_generate_gym()

@export_group("Debug & Configuration")
@export var show_labels: bool = true
@export var gym_generator: BhopGymGenerator
@export var gym_obstacles: Array[BhopGymObstacle]
@export var gym_path: Path3D # Optional path for curve generation

# Private RNG to ensure deterministic rebuilds
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _randomize_params_from_seed() -> void:
	var p_rng = RandomNumberGenerator.new()
	p_rng.seed = gym_seed
	
	# Derive parameters from seed to ensure "Seed = unique gym profile"
	start_gap = p_rng.randf_range(3.0, 6.0)
	gap_increment = p_rng.randf_range(0.0, 0.8)
	platform_count = p_rng.randi_range(15, 40)
	wall_frequency = p_rng.randi_range(3, 7)
	wall_length = p_rng.randf_range(8.0, 15.0)
	wall_gap_scale = p_rng.randf_range(1.2, 1.8)
	obstacle_chance = p_rng.randf_range(0.1, 0.4)
	obstacle_variety = p_rng.randi_range(2, 6)
	
	# Notify UI if we are in a tool context or have a reference
	# (PhysicsTweaker will poll this or be notified via signal)
	emit_signal("property_list_changed")

func _generate_gym() -> void:
	if not is_inside_tree(): return
	# 1. Initialize Deterministic RNG
	if gym_seed != 0:
		_rng.seed = gym_seed
		print("BhopGym: Generating with SEED: ", gym_seed)
	else:
		_rng.randomize()
		print("BhopGym: Generating with RANDOM seed")
	
	# 2. Clear existing children
	for child in get_children():
		child.free()
	
	# 3. Create starting platform
	_create_platform(Vector3.ZERO, "Start")
	
	# 4. Generate Course
	if gym_generator:
		gym_generator.generate(self)
	elif gym_path and gym_path.curve:
		_generate_along_path()
	else:
		_generate_linear()

func _maybe_spawn_obstacle(pos: Vector3) -> void:
	if gym_obstacles.is_empty():
		if _rng.randf() < obstacle_chance:
			_create_obstacle(pos)
		return
	
	for obstacle in gym_obstacles:
		if _rng.randf() < obstacle.chance:
			var anchor = Node3D.new()
			anchor.position = pos
			add_child(anchor)
			if Engine.is_editor_hint(): anchor.owner = get_tree().edited_scene_root
			obstacle.spawn(anchor, _rng, platform_size)
			break

## Calculates the maximum horizontal distance reachable for a given height drop/rise
func _calculate_max_distance(height_diff: float, strafe_multiplier: float = 1.0, initial_speed: float = -1.0) -> float:
	if not movement_config:
		push_warning("BhopGym: No MovementConfig assigned! Using defaults.")
		return 4.0 # Fallback

	var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	if gravity == null: gravity = 9.8
	
	var jump_vel = movement_config.jump_impulse
	var run_speed = initial_speed if initial_speed > 0 else movement_config.ground_speed

	# 1. Calculate time to reach peak height
	var t_up = jump_vel / gravity

	# 2. Calculate peak height relative to start
	var h_peak = (jump_vel * jump_vel) / (2 * gravity)

	# 3. Calculate distance from peak to landing height
	# height_diff is (target.y - start.y). If target is lower, diff is negative.
	# Total drop = h_peak - height_diff
	var total_drop = h_peak - height_diff

	# If target is too high (above peak), it's impossible
	if total_drop < 0:
		return 0.0

	var t_down = sqrt((2 * total_drop) / gravity)
	var total_air_time = t_up + t_down

	# 4. Return distance
	return (run_speed * strafe_multiplier) * total_air_time

## Simulates a physics-perfect air strafe to determine expected speed gain per jump.
## Uses a simulation loop with SourcePhysics to be accurate to the config settings.
func predict_jump_speed_gain(current_speed: float, strafe_efficiency: float = 1.0) -> float:
	if not movement_config: return 0.0
	
	var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	if gravity == null: gravity = 9.8
	
	var jump_vel = movement_config.jump_impulse
	var air_time = (2.0 * jump_vel) / gravity
	
	# Simulation parameters
	var dt = 1.0 / 60.0 # Simulate at 60 FPS
	var steps = int(air_time / dt)
	var velocity = Vector3(current_speed, 0, 0)
	
	# Perfect strafe simulation:
	# Assume player is turning at an optimal rate or 90 degrees?
	# Simple approximation: Optimal strafing keeps 'wish_dir' perpendicular to velocity?
	# But SourcePhysics adds speed based on projection. 
	# If we just simulate "optimal input" where we always add max accel:
	
	var accel = movement_config.air_acceleration
	var limit = movement_config.air_speed_limit
	
	for i in range(steps):
		# Optimal strafe direction: Perpendicular to current velocity
		# This ensures dot product is 0, allowing full acceleration up to 'limit'
		var wish_dir = velocity.cross(Vector3.UP).normalized()
		# Or -velocity.cross... doesn't matter for magnitude
		
		# Apply physics (we only care about horizontal for speed gain)
		velocity = SourcePhysics.accelerate(velocity, wish_dir, limit, accel, dt)
	
	# Raw gain from perfect perpendicular strafing
	var raw_gain = velocity.length() - current_speed
	
	# Apply efficiency factor (Human error, imperfect turning)
	return raw_gain * strafe_efficiency

func _generate_linear() -> void:
	var prev_jump_edge_z: float = -(platform_size.z * 0.5)
	var prev_height: float = 0.0
	
	# If we have no config, create a temporary one or fail gracefully
	if not movement_config:
		movement_config = load("res://Scripts/Player/Resources/default_movement.tres")
	
	for i in range(platform_count):
		# 1. Calculate difficulty for this specific platform (0.0 to 1.0)
		var progress = float(i) / float(platform_count)
		var current_difficulty = lerp(difficulty_start, difficulty_end, progress)
		
		# 2. Determine Height (Optional Upgrade)
		var next_height = 0.0
		if i > 0 and _rng.randf() > 0.5:
			# Vary height relative to previous
			next_height = prev_height + _rng.randf_range(-2.0, 1.0)
		
		var height_diff = next_height - prev_height
		
		# 3. Solve for Max Distance based on physics
		var max_dist = _calculate_max_distance(height_diff, strafe_power)
		
		# 4. Set the gap based on difficulty percentage
		var current_gap = max_dist * current_difficulty
		
		# Add variance (RNG)
		current_gap += _rng.randf_range(-0.5, 0.5)
		
		# Wall Run Logic
		var is_wall_run = (i > 0 and i % wall_frequency == 0)
		
		if is_wall_run:
			# Wall runs extend reach significantly, so we scale up
			current_gap *= wall_gap_scale
			# For wall runs, we might want to flatten the height or keep it. 
			# Let's keep the calculated height but ensure it's reachable.
			
		var current_length = wall_length if is_wall_run else platform_size.z
		var next_landing_edge_z: float = prev_jump_edge_z - current_gap
		var next_center_z: float = next_landing_edge_z - (current_length * 0.5)
		
		var platform_pos := Vector3(0, next_height, next_center_z)
		
		# Debug Label: Show % of max power required
		var percent_str = "%d%%" % (current_difficulty * 100)
		var label_text := "Gap: %.1fm\n(%s Power)" % [current_gap, percent_str]
		
		if is_wall_run:
			_create_platform(platform_pos, label_text, true, true)
		else:
			_create_platform(platform_pos, label_text)
			if _rng.randf() < obstacle_chance:
				_create_obstacle(platform_pos)
		
		prev_jump_edge_z = next_center_z - (current_length * 0.5)
		prev_height = next_height

func _generate_along_path() -> void:
	var curve = gym_path.curve
	var current_offset: float = platform_size.z * 0.5
	var curve_length = curve.get_baked_length()
	
	for i in range(platform_count):
		var current_gap: float = start_gap + (gap_increment * i)
		# Add seed-based variance to the gap
		current_gap += _rng.randf_range(-0.5, 0.5)
		
		var is_wall_run = (i > 0 and i % wall_frequency == 0)
		
		if is_wall_run:
			current_gap *= wall_gap_scale
			
		var current_length = wall_length if is_wall_run else platform_size.z
		current_offset += current_gap + (current_length * 0.5)
		
		if current_offset > curve_length: break
			
		var pos = curve.sample_baked(current_offset, true)
		var look_target_offset = min(current_offset + 1.0, curve_length)
		var look_target = curve.sample_baked(look_target_offset, true)
		
		var direction = (look_target - pos).normalized()
		var up_vector = Vector3.UP
		if abs(direction.dot(Vector3.UP)) > 0.95:
			up_vector = Vector3.FORWARD
			
		var basis = Basis.looking_at(direction, up_vector)
		var transform = Transform3D(basis, pos)
		
		var label_text := "Gap: %.1f" % current_gap
		
		if is_wall_run:
			_create_platform_transformed(transform, label_text, true, true)
		else:
			_create_platform_transformed(transform, label_text)
			if _rng.randf() < obstacle_chance:
				_create_obstacle_transformed(transform)
				
		current_offset += (current_length * 0.5)

# --- Internal Creation Helpers ---

func _create_platform(pos: Vector3, label_text: String, has_wall: bool = false, wall_only: bool = false) -> void:
	var anchor = Node3D.new()
	anchor.position = pos
	add_child(anchor)
	if Engine.is_editor_hint(): anchor.owner = get_tree().edited_scene_root
	
	if not wall_only:
		var floor_csg = CSGBox3D.new()
		floor_csg.size = platform_size
		floor_csg.use_collision = true
		if platform_material: floor_csg.material = platform_material
		anchor.add_child(floor_csg)
		if Engine.is_editor_hint(): floor_csg.owner = get_tree().edited_scene_root
	
	if has_wall:
		_add_wall_to_anchor(anchor)
		label_text += "\n(Wall Run)"
	
	if show_labels:
		_add_label_to_anchor(anchor, label_text)

func _create_platform_transformed(tf: Transform3D, label_text: String, has_wall: bool = false, wall_only: bool = false) -> void:
	var anchor = Node3D.new()
	anchor.transform = tf
	add_child(anchor)
	if Engine.is_editor_hint(): anchor.owner = get_tree().edited_scene_root
	
	if not wall_only:
		var floor_csg = CSGBox3D.new()
		floor_csg.size = platform_size
		floor_csg.use_collision = true
		if platform_material: floor_csg.material = platform_material
		anchor.add_child(floor_csg)
		if Engine.is_editor_hint(): floor_csg.owner = get_tree().edited_scene_root
	
	if has_wall:
		_add_wall_to_anchor(anchor)
		label_text += "\n(Wall Run)"
	
	if show_labels:
		_add_label_to_anchor(anchor, label_text)

func _add_wall_to_anchor(anchor: Node3D) -> void:
	var wall = CSGBox3D.new()
	var length = wall_length if wall_length > 0 else platform_size.z
	wall.size = Vector3(1.0, wall_height, length) 
	
	# Determine Side
	var side = 0
	if wall_side_mode == 0: side = -1 if _rng.randf() < 0.5 else 1
	elif wall_side_mode == 1: side = -1
	else: side = 1
	
	wall.position = Vector3(side * (platform_size.x * 0.5), wall_height * 0.5, 0)
	wall.use_collision = true
	if platform_material: wall.material = platform_material
	anchor.add_child(wall)
	if Engine.is_editor_hint(): wall.owner = get_tree().edited_scene_root

func _add_label_to_anchor(anchor: Node3D, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.position = Vector3(0, 2.5, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	anchor.add_child(label)
	if Engine.is_editor_hint(): label.owner = get_tree().edited_scene_root

# Legacy methods for backward compatibility, will be removed soon
func _create_obstacle(pos: Vector3) -> void:
	var tf = Transform3D(Basis(), pos)
	_create_obstacle_transformed(tf)

func _create_obstacle_transformed(tf: Transform3D) -> void:
	var anchor = Node3D.new()
	anchor.transform = tf
	add_child(anchor)
	if Engine.is_editor_hint(): anchor.owner = get_tree().edited_scene_root
	
	var type = _rng.randi_range(0, obstacle_variety)
	var obs = CSGBox3D.new()
	obs.use_collision = true
	if platform_material: obs.material = platform_material
	
	match type:
		0: # Crate
			obs.size = Vector3(1.5, 1.5, 1.5)
			obs.position = Vector3(_rng.randf_range(-platform_size.x * 0.3, platform_size.x * 0.3), 0.75, 0)
		1: # Hurdle (Partial width)
			var w = platform_size.x * _rng.randf_range(0.4, 0.7)
			obs.size = Vector3(w, 0.4, 0.4)
			obs.position = Vector3(_rng.randf_range(- (platform_size.x - w) * 0.5, (platform_size.x - w) * 0.5), 1.2, 0)
		2: # Low Wall (Partial width)
			var w = platform_size.x * _rng.randf_range(0.4, 0.7)
			obs.size = Vector3(w, 0.8, 0.4)
			obs.position = Vector3(_rng.randf_range(- (platform_size.x - w) * 0.5, (platform_size.x - w) * 0.5), 0.4, 0)
		3: # Narrow Gap
			var gap_w = _rng.randf_range(1.5, 2.5)
			var side_w = (platform_size.x - gap_w) * 0.5
			obs.size = Vector3(side_w, 3.0, platform_size.z)
			obs.position = Vector3(gap_w * 0.5 + side_w * 0.5, 1.5, 0)
			var obs2 = obs.duplicate()
			obs2.position.x = -obs.position.x
			anchor.add_child(obs2)
			if Engine.is_editor_hint(): obs2.owner = get_tree().edited_scene_root
		4: # Ramp (Partial width)
			var w = platform_size.x * _rng.randf_range(0.5, 0.8)
			obs.size = Vector3(w, 0.4, platform_size.z * 0.7)
			obs.rotation_degrees.x = -20
			obs.position = Vector3(_rng.randf_range(- (platform_size.x - w) * 0.5, (platform_size.x - w) * 0.5), 0.2, 0)
		5: # Moving Platform
			obs.visible = false
			obs.use_collision = false
			var plat = AnimatableBody3D.new()
			var mesh = MeshInstance3D.new()
			mesh.mesh = BoxMesh.new()
			mesh.mesh.size = Vector3(platform_size.x * 0.6, 0.5, 3.0)
			plat.add_child(mesh)
			var col = CollisionShape3D.new()
			col.shape = BoxShape3D.new()
			col.shape.size = mesh.mesh.size
			plat.add_child(col)
			plat.set_script(load("res://Scripts/Runtime/MovingPlatform.gd"))
			plat.axis = Vector3.RIGHT if _rng.randf() < 0.5 else Vector3.UP
			plat.distance = 3.0
			anchor.add_child(plat)
			if Engine.is_editor_hint(): 
				plat.owner = get_tree().edited_scene_root
				mesh.owner = get_tree().edited_scene_root
				col.owner = get_tree().edited_scene_root
		6: # Boost Pad
			obs.size = Vector3(platform_size.x * 0.8, 0.1, 2.0)
			obs.position = Vector3(0, 0.05, 0)
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color.YELLOW
			mat.emission_enabled = true
			mat.emission = Color.YELLOW
			obs.material = mat
			
			var area = Area3D.new()
			var acol = CollisionShape3D.new()
			acol.shape = BoxShape3D.new()
			acol.shape.size = obs.size + Vector3(0, 0.5, 0) # Higher trigger
			area.add_child(acol)
			area.set_script(load("res://Scripts/Runtime/BoostPad.gd"))
			area.position = obs.position
			anchor.add_child(area)
			if Engine.is_editor_hint():
				area.owner = get_tree().edited_scene_root
				acol.owner = get_tree().edited_scene_root
			
	anchor.add_child(obs)
	if Engine.is_editor_hint(): obs.owner = get_tree().edited_scene_root
