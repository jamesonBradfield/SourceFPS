@tool
extends BhopGymObstacle
class_name MovingPlatformGymObstacle

@export var width_scale: float = 0.6
@export var platform_height: float = 0.5
@export var platform_length: float = 3.0
@export var distance: float = 3.0
@export var vertical_chance: float = 0.5

func spawn(anchor: Node3D, rng: RandomNumberGenerator, platform_size: Vector3) -> void:
	var plat = AnimatableBody3D.new()
	
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.mesh = BoxMesh.new()
	mesh_inst.mesh.size = Vector3(platform_size.x * width_scale, platform_height, platform_length)
	plat.add_child(mesh_inst)
	
	var col = CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = mesh_inst.mesh.size
	plat.add_child(col)
	
	plat.set_script(load("res://Scripts/Runtime/MovingPlatform.gd"))
	plat.axis = Vector3.RIGHT if rng.randf() < 1.0 - vertical_chance else Vector3.UP
	plat.distance = distance
	
	anchor.add_child(plat)
	if Engine.is_editor_hint():
		plat.owner = anchor.get_tree().edited_scene_root
		mesh_inst.owner = anchor.get_tree().edited_scene_root
		col.owner = anchor.get_tree().edited_scene_root
