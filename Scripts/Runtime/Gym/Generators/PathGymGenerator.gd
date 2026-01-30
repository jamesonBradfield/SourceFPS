@tool
extends BhopGymGenerator
class_name PathGymGenerator

@export var start_gap: float = 4.0
@export var gap_increment: float = 0.5
@export var wall_frequency: int = 5
@export var wall_gap_scale: float = 1.5
@export var platform_count: int = 20

func generate(node: Node3D) -> void:
	var gym = node as BhopGym
	if not gym: return
	
	if not gym.gym_path or not gym.gym_path.curve:
		push_warning("PathGymGenerator: No Path3D or Curve3D assigned to gym!")
		return
		
	var curve = gym.gym_path.curve
	var current_offset: float = gym.platform_size.z * 0.5
	var curve_length = curve.get_baked_length()
	
	for i in range(platform_count):
		var current_gap: float = start_gap + (gap_increment * i)
		current_gap += gym._rng.randf_range(-0.5, 0.5)
		
		var is_wall_run = (i > 0 and i % wall_frequency == 0)
		if is_wall_run:
			current_gap *= wall_gap_scale
			
		var current_length = gym.wall_length if is_wall_run else gym.platform_size.z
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
			gym._create_platform_transformed(transform, label_text, true, true)
		else:
			gym._create_platform_transformed(transform, label_text)
			gym._maybe_spawn_obstacle(pos) # Use position for transformed platforms? 
			# Actually gym._maybe_spawn_obstacle uses position.
				
		current_offset += (current_length * 0.5)
