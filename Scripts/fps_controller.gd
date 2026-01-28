extends CharacterBody3D

## Standard FPS Controller with Quake-style movement physics
##
## Implements acceleration, friction, and air control similar to Quake/Source engine.
## Handles ground movement and air movement separately.
## 
## @tutorial(Source Engine Physics): https://adrianb.io/2015/02/14/bunnyhop.html

signal successful_bhop(speed: float)
signal landed(impact_velocity: Vector3)
signal jumped(position: Vector3)

@export_group("Movement Parameters")
@export var ground_speed: float = 6.0
@export var ground_acceleration: float = 40.0
@export var ground_friction: float = 6.0
@export var stop_speed: float = 0.5  # Minimum speed for friction to effectively stop the player

@export_group("Air Parameters")
@export var jump_impulse: float = 4.5
@export var air_acceleration: float = 500.0 # Increased for Titanfall-like sharp strafing
@export var air_speed_limit: float = 2.0 # Higher limit for more generous air control
@export var bhop_buffer_time: float = 0.1
@export var auto_jump: bool = false # Hold space to bunnyhop

@export_group("Camera")
@export var look_sensitivity: float = 0.002
@export var controller_look_sensitivity: float = 2.0

@onready var head: Node3D = $Head

var metrics_logger: MetricsLogger

# Private variables
var _camera_pitch: float = 0.0
var _jump_buffer_timer: float = 0.0
var _move_input: Vector2 = Vector2.ZERO
var _look_input: Vector2 = Vector2.ZERO
var _wish_dir: Vector3 = Vector3.ZERO
var _was_on_floor_last_frame: bool = true
var _last_position: Vector3 = Vector3.ZERO # Track last position for debug drawing

func _ready() -> void:
	# Connect our signals to local visualization methods
	successful_bhop.connect(_on_successful_bhop)
	landed.connect(_on_landed)
	
	# Create Logger
	metrics_logger = MetricsLogger.new()
	add_child(metrics_logger)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		rotate_y(-event.relative.x * look_sensitivity)
		_camera_pitch = clampf(_camera_pitch - event.relative.y * look_sensitivity, deg_to_rad(-89), deg_to_rad(89))
		head.rotation.x = _camera_pitch
	
	if event.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time


func _process(delta: float) -> void:
	# Get raw input vector
	_move_input = Input.get_vector("left", "right", "up", "down")
	
	# Auto Jump logic
	if auto_jump and Input.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time
	
	# Get look input from controller
	_look_input = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	
	# Apply controller look
	if _look_input.length_squared() > 0:
		rotate_y(-_look_input.x * controller_look_sensitivity * delta)
		_camera_pitch = clampf(_camera_pitch - _look_input.y * controller_look_sensitivity * delta, deg_to_rad(-89), deg_to_rad(89))
		head.rotation.x = _camera_pitch


func _physics_process(delta: float) -> void:
	_last_position = global_position # Store position before move
	
	# Log data before processing
	if metrics_logger:
		# Combine move and look inputs for logging context
		var combined_input = Vector2(_move_input.length(), _look_input.x) 
		metrics_logger.log_frame(self, combined_input)
	
	# Calculate wish direction based on camera rotation
	_wish_dir = (transform.basis * Vector3(_move_input.x, 0, _move_input.y)).normalized()
	
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	if is_on_floor():
		_handle_ground_physics(delta)
	else:
		_handle_air_physics(delta)
	
	_was_on_floor_last_frame = is_on_floor()
	move_and_slide()
	
	# Check for landing
	if is_on_floor() and not _was_on_floor_last_frame:
		landed.emit(velocity)


## Applies movement logic when the character is on the floor
func _handle_ground_physics(delta: float) -> void:
	if _jump_buffer_timer > 0:
		_perform_jump()
		# If we jumped, we immediately process air physics for this frame to allow air strafing/control immediately
		_handle_air_physics(delta) 
		return

	_apply_friction(delta)
	_accelerate(_wish_dir, ground_speed, ground_acceleration, delta)


## Applies movement logic when the character is in the air
func _handle_air_physics(delta: float) -> void:
	# Apply gravity
	if not is_on_floor(): # Double check just in case called from jump
		velocity += _get_gravity_vector() * delta
	
	_accelerate(_wish_dir, air_speed_limit, air_acceleration, delta)


## Executes jump logic and emits signals if speed threshold is met
func _perform_jump() -> void:
	if not _was_on_floor_last_frame:
		# Measure horizontal speed for BHOP success feedback
		var horizontal_speed := Vector3(velocity.x, 0, velocity.z).length()
		if horizontal_speed > ground_speed * 0.9: # Threshold for "fast" bunnyhop
			successful_bhop.emit(horizontal_speed)
	
	jumped.emit(global_position)
	velocity.y = jump_impulse
	_jump_buffer_timer = 0


## Standard Quake-style acceleration
##
## Adds speed to the velocity vector based on the wish direction and acceleration parameters.
## This function respects the current speed and only accelerates up to the wish_speed.
##
## Math:
## `current_speed = velocity . wish_dir` (Project velocity onto wish direction)
## `add_speed = wish_speed - current_speed` (Remaining speed to reach target)
## `accel_speed = accel * wish_speed * delta` (Potential speed increase this frame)
## `velocity += wish_dir * min(accel_speed, add_speed)` (Apply acceleration)
func _accelerate(wish_dir: Vector3, wish_speed: float, accel: float, delta: float) -> void:
	# Current speed in the wish direction (Projected scalar)
	# v_proj = v . d
	var current_speed := velocity.dot(wish_dir)
	
	# How much speed we want to add to reach the wish_speed
	# delta_v = v_target - v_current
	var add_speed := wish_speed - current_speed
	
	if add_speed <= 0:
		return
	
	# Determine acceleration amount for this frame
	# v_step = a * v_target * dt
	var accel_speed := accel * wish_speed * delta
	
	# Cap the acceleration so we don't overshoot the limit
	if accel_speed > add_speed:
		accel_speed = add_speed
	
	# Apply the velocity change in the wish direction
	# v_new = v_old + d * v_step
	velocity += wish_dir * accel_speed


## Standard Quake-style friction
##
## Decelerates the character when on the ground.
##
## Math:
## `speed = |velocity|`
## `control = max(speed, stop_speed)`
## `drop = control * friction * delta`
## `new_speed = max(speed - drop, 0)`
## `velocity *= new_speed / speed`
func _apply_friction(delta: float) -> void:
	var velocity_horizontal := Vector3(velocity.x, 0, velocity.z)
	var speed := velocity_horizontal.length()
	
	if speed < 0.1:
		return
	
	# Bleed off some speed, but if we have less than the bleed threshold, bleed the threshold amount.
	# control: Defines the base value for friction calculation. It ensures that even at low speeds, 
	# a minimum friction (based on stop_speed) is applied to bring the player to a complete stop.
	var control := maxf(speed, stop_speed)
	
	# drop: The amount of speed to lose this frame.
	var drop := control * ground_friction * delta
	
	# new_speed: The calculated speed after friction is applied, clamped to 0.
	var new_speed := maxf(speed - drop, 0.0)
	
	if speed > 0:
		new_speed /= speed
	
	# Apply friction scaling to horizontal velocity
	velocity.x *= new_speed
	velocity.z *= new_speed


func _get_gravity_vector() -> Vector3:
	return Vector3.DOWN * ProjectSettings.get_setting("physics/3d/default_gravity")


# --- Debug Visualization Signals ---

func _on_successful_bhop(speed: float) -> void:
	# Draw a line from where we were to where we are, indicating a successful hop
	# We use global_position (current) and _last_position isn't enough for the full arc,
	# but for a simple "bhop connection" line, we can draw a line.
	# Actually, let's draw a line from the PREVIOUS jump position?
	# For now, let's just draw a sphere and speed text.
	# DebugDraw3D.draw_sphere(global_position, 0.5, Color.CYAN, 5.0)
	# DebugDraw3D.draw_text(global_position + Vector3.UP * 1.5, "BHOP! %.1f" % speed, 32, Color.CYAN, 10.0)
	pass

func _on_landed(impact_velocity: Vector3) -> void:
	# DebugDraw3D.draw_arrow(global_position, global_position + impact_velocity.normalized(), Color.RED, 0.2, true, 2.0)
	pass
