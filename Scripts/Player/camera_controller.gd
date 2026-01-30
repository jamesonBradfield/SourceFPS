extends Node3D
class_name CameraController

## Handles camera pitch, roll, and FOV effects.
## Attach as child of the player's Head node.

@export_group("Sensitivity")
@export var look_sensitivity: float = 0.002
@export var controller_look_sensitivity: float = 2.0

@export_group("FOV")
@export var base_fov: float = 75.0
@export var max_fov: float = 120.0
@export var fov_interp_speed: float = 5.0

@export_group("Effects")
@export var wall_run_fov_bonus: float = 10.0
@export var wall_run_roll: float = 15.0

@onready var camera: Camera3D = $Camera3D

var _pitch: float = 0.0
var _target_roll: float = 0.0
var _player_velocity: Vector3 = Vector3.ZERO
var _ground_speed: float = 6.0  ## Baseline for FOV scaling
var _is_wall_running: bool = false


func _ready() -> void:
	if not camera:
		push_warning("CameraController: No Camera3D child found at $Camera3D")


func _process(delta: float) -> void:
	if not camera:
		return
	
	# Interpolate roll
	camera.rotation.z = lerpf(camera.rotation.z, deg_to_rad(_target_roll), 10.0 * delta)
	
	# Calculate target FOV
	var speed_fraction: float = _player_velocity.length() / _ground_speed
	var target_fov: float = base_fov
	
	if _is_wall_running:
		target_fov += wall_run_fov_bonus
	elif speed_fraction > 1.0:
		target_fov = clampf(base_fov + (speed_fraction - 1.0) * 20.0, base_fov, max_fov)
	
	camera.fov = lerpf(camera.fov, target_fov, fov_interp_speed * delta)


## Apply mouse look input
func apply_mouse_look(relative: Vector2, player_node: Node3D) -> void:
	if relative.length_squared() > 40000:
		return  # Reject large deltas (mouse warp)
	
	player_node.rotate_y(-relative.x * look_sensitivity)
	_pitch = clampf(_pitch - relative.y * look_sensitivity, deg_to_rad(-89), deg_to_rad(89))
	rotation.x = _pitch


## Apply controller look input (call from _process)
func apply_controller_look(input: Vector2, delta: float, player_node: Node3D) -> void:
	if input.length_squared() <= 0:
		return
	
	player_node.rotate_y(-input.x * controller_look_sensitivity * delta)
	_pitch = clampf(_pitch - input.y * controller_look_sensitivity * delta, deg_to_rad(-89), deg_to_rad(89))
	rotation.x = _pitch


## Update state for FOV calculations
func update_movement_state(velocity: Vector3, ground_speed: float, is_wall_running: bool) -> void:
	_player_velocity = velocity
	_ground_speed = ground_speed
	_is_wall_running = is_wall_running


## Apply camera roll (for wall running)
func apply_roll(roll_degrees: float) -> void:
	_target_roll = roll_degrees


## Reset roll to zero (leaving wall)
func reset_roll() -> void:
	_target_roll = 0.0
