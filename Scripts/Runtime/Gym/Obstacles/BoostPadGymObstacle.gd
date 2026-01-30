@tool
extends BhopGymObstacle
class_name BoostPadGymObstacle

@export var width_scale: float = 0.8
@export var pad_height: float = 0.1
@export var pad_length: float = 2.0
@export var boost_force: float = 15.0

func spawn(anchor: Node3D, _rng: RandomNumberGenerator, platform_size: Vector3) -> void:
	var obs = CSGBox3D.new()
	obs.use_collision = true
	obs.size = Vector3(platform_size.x * width_scale, pad_height, pad_length)
	obs.position = Vector3(0, pad_height * 0.5, 0)
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color.YELLOW
	mat.emission_enabled = true
	mat.emission = Color.YELLOW
	obs.material = mat
	anchor.add_child(obs)
	
	var area = Area3D.new()
	var acol = CollisionShape3D.new()
	acol.shape = BoxShape3D.new()
	acol.shape.size = obs.size + Vector3(0, 0.5, 0)
	area.add_child(acol)
	
	area.set_script(load("res://Scripts/Runtime/BoostPad.gd"))
	area.position = obs.position
	# Note: BoostPad.gd might need to be checked for boost_force parameter
	
	anchor.add_child(area)
	
	if Engine.is_editor_hint():
		obs.owner = anchor.get_tree().edited_scene_root
		area.owner = anchor.get_tree().edited_scene_root
		acol.owner = anchor.get_tree().edited_scene_root
