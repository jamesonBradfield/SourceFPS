@tool
class_name BhopGym
extends Node3D

## Procedural Bhop Gym Generator
##
## Generates a sequence of platforms with increasing gap distances to stress-test
## movement controllers. Useful for finding the "limit" of a specific controller configuration.

@export var build_gym: bool = false:
	set(value):
		if value:
			_generate_gym()
			build_gym = false

@export_group("Gym Settings")
@export var start_gap: float = 4.0
@export var gap_increment: float = 0.5
@export var platform_count: int = 20
@export var platform_size: Vector3 = Vector3(4, 1, 4)
@export var platform_material: StandardMaterial3D

@export_group("Debug")
@export var show_labels: bool = true

func _ready() -> void:
	# Ensure this node runs even when the game is paused (for the Tweaker UI)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _generate_gym() -> void:
	# Clear existing children
	for child in get_children():
		child.free()
	
	# Create starting platform at origin
	_create_platform(Vector3.ZERO, "Start")
	
	# Track the exact Z coordinate of the "jump off" edge of the previous platform
	# Since platforms are centered, the forward edge is at center.z - (size.z / 2)
	# (Assuming -Z is forward)
	var prev_jump_edge_z: float = -(platform_size.z * 0.5)
	
	for i in range(platform_count):
		var current_gap: float = start_gap + (gap_increment * i)
		
		# The "landing" edge of the next platform is 'gap' distance away from 'jump' edge
		var next_landing_edge_z: float = prev_jump_edge_z - current_gap
		
		# The center of the next platform is:
		# Landing Edge - (Size / 2)
		var next_center_z: float = next_landing_edge_z - (platform_size.z * 0.5)
		
		var platform_pos := Vector3(0, 0, next_center_z)
		
		var label_text := "Gap: %.1f" % current_gap
		_create_platform(platform_pos, label_text)
		
		# Update jump edge for the next iteration
		# It is the new center - (size / 2)
		prev_jump_edge_z = next_center_z - (platform_size.z * 0.5)

func _create_platform(pos: Vector3, label_text: String) -> void:
	var csg := CSGBox3D.new()
	csg.size = platform_size
	csg.use_collision = true
	csg.position = pos
	
	if platform_material:
		csg.material = platform_material
	
	add_child(csg)
	
	if Engine.is_editor_hint():
		csg.owner = get_tree().edited_scene_root
	
	if show_labels:
		var label := Label3D.new()
		label.text = label_text
		label.font_size = 64
		label.position = Vector3(0, 2, 0) # Floating above
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		csg.add_child(label)
