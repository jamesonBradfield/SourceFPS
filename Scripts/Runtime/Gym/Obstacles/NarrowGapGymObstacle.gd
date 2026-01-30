@tool
extends BhopGymObstacle
class_name NarrowGapGymObstacle

@export var min_gap_width: float = 1.5
@export var max_gap_width: float = 2.5
@export var height: float = 3.0

func spawn(anchor: Node3D, rng: RandomNumberGenerator, platform_size: Vector3) -> void:
	var gap_w = rng.randf_range(min_gap_width, max_gap_width)
	var side_w = (platform_size.x - gap_w) * 0.5
	
	var obs1 = CSGBox3D.new()
	obs1.use_collision = true
	obs1.size = Vector3(side_w, height, platform_size.z)
	obs1.position = Vector3(gap_w * 0.5 + side_w * 0.5, height * 0.5, 0)
	anchor.add_child(obs1)
	
	var obs2 = obs1.duplicate()
	obs2.position.x = -obs1.position.x
	anchor.add_child(obs2)
	
	if Engine.is_editor_hint():
		obs1.owner = anchor.get_tree().edited_scene_root
		obs2.owner = anchor.get_tree().edited_scene_root
