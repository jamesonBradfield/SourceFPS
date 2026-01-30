@tool
extends BhopGymObstacle
class_name CrateGymObstacle

@export var size: Vector3 = Vector3(1.5, 1.5, 1.5)

func spawn(anchor: Node3D, rng: RandomNumberGenerator, platform_size: Vector3) -> void:
	var obs = CSGBox3D.new()
	obs.use_collision = true
	obs.size = size
	obs.position = Vector3(rng.randf_range(-platform_size.x * 0.3, platform_size.x * 0.3), size.y * 0.5, 0)
	anchor.add_child(obs)
	if Engine.is_editor_hint(): obs.owner = anchor.get_tree().edited_scene_root
