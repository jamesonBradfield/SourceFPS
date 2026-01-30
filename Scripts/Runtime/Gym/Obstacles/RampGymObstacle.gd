@tool
extends BhopGymObstacle
class_name RampGymObstacle

@export var min_width_scale: float = 0.5
@export var max_width_scale: float = 0.8
@export var height: float = 0.4
@export var length_scale: float = 0.7
@export var angle_degrees: float = -20.0

func spawn(anchor: Node3D, rng: RandomNumberGenerator, platform_size: Vector3) -> void:
	var w = platform_size.x * rng.randf_range(min_width_scale, max_width_scale)
	var obs = CSGBox3D.new()
	obs.use_collision = true
	obs.size = Vector3(w, height, platform_size.z * length_scale)
	obs.rotation_degrees.x = angle_degrees
	obs.position = Vector3(rng.randf_range(-(platform_size.x - w) * 0.5, (platform_size.x - w) * 0.5), height * 0.5, 0)
	anchor.add_child(obs)
	if Engine.is_editor_hint(): obs.owner = anchor.get_tree().edited_scene_root
