@tool
extends BhopGymGenerator
class_name LinearGymGenerator

@export var platform_count: int = 20
@export var difficulty_start: float = 0.5
@export var difficulty_end: float = 0.95
@export var strafe_power: float = 1.15
@export var wall_frequency: int = 5
@export var wall_gap_scale: float = 1.5

@export_group("Momentum Simulation")
@export var simulate_momentum: bool = true
@export_range(0.0, 1.0) var strafe_efficiency: float = 0.8 ## 1.0 = Perfect Bot, 0.7 = Good Player
@export var max_momentum_speed: float = 18.0 ## Max speed the generator expects the player to reach

func generate(node: Node3D) -> void:
	var gym = node as BhopGym
	if not gym: return
	
	var prev_jump_edge_z: float = -(gym.platform_size.z * 0.5)
	var prev_height: float = 0.0
	var current_expected_speed: float = gym.movement_config.ground_speed if gym.movement_config else 6.0
	
	for i in range(platform_count):
		var progress = float(i) / float(platform_count)
		var current_difficulty = lerp(difficulty_start, difficulty_end, progress)
		
		var next_height = 0.0
		if i > 0 and gym._rng.randf() > 0.5:
			next_height = prev_height + gym._rng.randf_range(-2.0, 1.0)
		
		var height_diff = next_height - prev_height
		
		# Solve for Max Distance based on current simulated speed
		# NOTE: strafe_power is now redundant if we use simulated speed? 
		# Or maybe strafe_power represents the "single jump" reach extension.
		# Let's keep using it as a "reach multiplier" for the gap calculation itself.
		var max_dist = gym._calculate_max_distance(height_diff, strafe_power, current_expected_speed)
		var current_gap = max_dist * current_difficulty
		current_gap += gym._rng.randf_range(-0.5, 0.5)
		
		var is_wall_run = (i > 0 and i % wall_frequency == 0)
		if is_wall_run:
			current_gap *= wall_gap_scale
			
		var current_length = gym.wall_length if is_wall_run else gym.platform_size.z
		var next_landing_edge_z: float = prev_jump_edge_z - current_gap
		var next_center_z: float = next_landing_edge_z - (current_length * 0.5)
		
		var platform_pos := Vector3(0, next_height, next_center_z)
		var percent_str = "%d%%" % (current_difficulty * 100)
		var label_text := "Gap: %.1fm\nSpeed: %.1fm/s\n(%s Power)" % [current_gap, current_expected_speed, percent_str]
		
		if is_wall_run:
			gym._create_platform(platform_pos, label_text, true, true)
			# Wall runs often give a speed boost in Titanfall/Source
			if simulate_momentum:
				current_expected_speed = minf(current_expected_speed + 2.0, max_momentum_speed)
		else:
			gym._create_platform(platform_pos, label_text)
			gym._maybe_spawn_obstacle(platform_pos)
			if simulate_momentum:
				# Calculate EXACT gain based on physics config
				var gain = gym.predict_jump_speed_gain(current_expected_speed, strafe_efficiency)
				current_expected_speed = minf(current_expected_speed + gain, max_momentum_speed)
		
		prev_jump_edge_z = next_center_z - (current_length * 0.5)
		prev_height = next_height
