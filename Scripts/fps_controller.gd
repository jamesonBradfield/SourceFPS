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

enum AutoJumpMode { OFF, HOLD, ALWAYS }
enum State { GROUND, AIR, WALL_RUN, MANTLE }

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
@export var auto_jump: AutoJumpMode = AutoJumpMode.OFF

@export_group("Wall Run")
@export var wall_run_speed: float = 12.0
@export var wall_run_gravity: float = 4.0
@export var wall_jump_force: float = 8.0
@export var wall_run_roll: float = 15.0 # Degrees
@export var wall_run_fov_bonus: float = 10.0
@export var wall_climb_speed: float = 4.0 # Initial vertical boost
@export var min_wall_height: float = 1.5 # How much wall must exist ABOVE the knee hit to be valid

@export_group("Mantle / Ledge Assist")
@export var mantle_speed: float = 15.0
@export var mantle_forward_boost: float = 5.0
@export var mantle_duration_limit: float = 0.5 # Max time in mantle state to prevent getting stuck

@export_group("Camera")
@export var look_sensitivity: float = 0.002
@export var controller_look_sensitivity: float = 2.0
@export var base_fov: float = 75.0
@export var max_fov: float = 120.0
@export var fov_interp_speed: float = 5.0

@export_group("Audio")
@export var sound_footstep: AudioStream
@export var sound_jump: AudioStream
@export var sound_land: AudioStream
@export var sound_bhop: AudioStream
@export var sound_db: float = -10.0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray_left: RayCast3D = $RayCastLeft
@onready var ray_right: RayCast3D = $RayCastRight

var metrics_logger: MetricsLogger

# Private variables
var _current_state: State = State.GROUND
var _camera_pitch: float = 0.0
var _jump_buffer_timer: float = 0.0
var _move_input: Vector2 = Vector2.ZERO
var _look_input: Vector2 = Vector2.ZERO
var _wish_dir: Vector3 = Vector3.ZERO
var _was_on_floor_last_frame: bool = true
var _last_position: Vector3 = Vector3.ZERO # Track last position for debug drawing
var _step_distance: float = 0.0
var _audio_pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0

# Wall Run state
var _wall_run_normal: Vector3 = Vector3.ZERO
var _last_wall_normal: Vector3 = Vector3.ZERO
var _camera_roll: float = 0.0
var _wall_run_cooldown_timer: float = 0.0 # Timer to prevent instant re-attach

# Mantle state
var _mantle_target_pos: Vector3 = Vector3.ZERO
var _mantle_timer: float = 0.0

func _ready() -> void:
	# Enable Physics Interpolation (Fixes Jitter on high refresh rate monitors)
	if Engine.get_version_info().hex >= 0x040300: # Godot 4.3+
		set_physics_interpolation_mode(Node.PHYSICS_INTERPOLATION_MODE_ON)
	
	# Create Wall Detection Rays
	ray_left = RayCast3D.new()
	ray_left.target_position = Vector3.LEFT * 1.0
	ray_left.enabled = true
	add_child(ray_left)
	ray_left.name = "RayCastLeft"

	ray_right = RayCast3D.new()
	ray_right.target_position = Vector3.RIGHT * 1.0
	ray_right.enabled = true
	add_child(ray_right)
	ray_right.name = "RayCastRight"
	# Connect our signals to local visualization methods
	successful_bhop.connect(_on_successful_bhop)
	landed.connect(_on_landed)
	jumped.connect(_on_jumped)
	
	# Create Logger
	metrics_logger = MetricsLogger.new()
	add_child(metrics_logger)
	
	# Create Audio Pool (Polyphony Hack)
	for i in 8:
		var player = AudioStreamPlayer.new()
		player.volume_db = sound_db
		player.max_polyphony = 1
		add_child(player)
		_audio_pool.append(player)
	
	# Initial capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		
		# Jitter Fix: Ignore excessively large relative motions that occur during window resizing/focus gain
		if event.relative.length_squared() > 40000: # 200px^2 threshold
			return
			
		rotate_y(-event.relative.x * look_sensitivity)
		_camera_pitch = clampf(_camera_pitch - event.relative.y * look_sensitivity, deg_to_rad(-89), deg_to_rad(89))
		head.rotation.x = _camera_pitch
	
	if event.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time
	
	# Manual Pause Toggle (replaces mouse_focus_handler.gd)
	if event.is_action_pressed("escape"):
		# Only toggle if we aren't already paused by game logic (NieceRandomizer)
		if not get_tree().paused:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	# Get raw input vector
	_move_input = Input.get_vector("left", "right", "up", "down")
	
	# Auto Jump logic
	if auto_jump == AutoJumpMode.ALWAYS:
		_jump_buffer_timer = bhop_buffer_time
	elif auto_jump == AutoJumpMode.HOLD and Input.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time
	
	# Get look input from controller
	_look_input = Input.get_vector("look_left", "look_right", "look_up", "look_down")

	
	# Apply controller look
	if _look_input.length_squared() > 0:
		rotate_y(-_look_input.x * controller_look_sensitivity * delta)
		_camera_pitch = clampf(_camera_pitch - _look_input.y * controller_look_sensitivity * delta, deg_to_rad(-89), deg_to_rad(89))
		head.rotation.x = _camera_pitch
	
	# Apply Camera Roll (Wall Run Tilt)
	camera.rotation.z = lerpf(camera.rotation.z, deg_to_rad(_camera_roll), 10.0 * delta)
	
	# Dynamic FOV
	if camera:
		var speed_fraction = velocity.length() / ground_speed
		var target_fov = base_fov
		if _current_state == State.WALL_RUN:
			target_fov += wall_run_fov_bonus
		elif speed_fraction > 1.0:
			target_fov = clampf(base_fov + (speed_fraction - 1.0) * 20.0, base_fov, max_fov)
		
		camera.fov = lerpf(camera.fov, target_fov, fov_interp_speed * delta)


func _physics_process(delta: float) -> void:
	_last_position = global_position # Store position before move
	
	# Cooldown Timer
	if _wall_run_cooldown_timer > 0:
		_wall_run_cooldown_timer = maxf(_wall_run_cooldown_timer - delta, 0.0)
	
	# Log data before processing
	if metrics_logger:
		# Combine move and look inputs for logging context
		var combined_input = Vector2(_move_input.length(), _look_input.x) 
		metrics_logger.log_frame(self, combined_input)
	
	# Footstep Logic
	if is_on_floor() and velocity.length() > 0.1:
		_step_distance += velocity.length() * delta
		if _step_distance > 2.5: # 2.5 meters per step
			_step_distance = 0.0
			_play_sound(sound_footstep, 0.8 + randf() * 0.4) # vary pitch
	else:
		_step_distance = 0.0 # Reset stride if stopped/airborne
	
	# Calculate wish direction based on camera rotation
	_wish_dir = (transform.basis * Vector3(_move_input.x, 0, _move_input.y)).normalized()
	
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	# --- State Transition Logic ---
	_handle_state_transitions(delta)
	
	# --- State Execution Logic ---
	match _current_state:
		State.GROUND:
			_handle_ground_physics(delta)
		State.AIR:
			_handle_air_physics(delta)
		State.WALL_RUN:
			_handle_wall_run_physics(delta)
		State.MANTLE:
			_handle_mantle_physics(delta)
	
	_was_on_floor_last_frame = is_on_floor()
	move_and_slide()
	
	# Check for landing
	if is_on_floor() and not _was_on_floor_last_frame:
		landed.emit(velocity)

func _change_state(new_state: State) -> void:
	if _current_state == new_state: return
	
	# Exit Logic
	match _current_state:
		State.WALL_RUN:
			_last_wall_normal = Vector3.ZERO
			_camera_roll = 0.0
	
	_current_state = new_state
	
	# Enter Logic
	match _current_state:
		State.GROUND:
			_camera_roll = 0.0
		State.MANTLE:
			_mantle_timer = 0.0
			# Vertical velocity is managed by mantle physics
		State.WALL_RUN:
			# Initial wall run setup (tilt, etc) is handled by the checker currently
			pass

func _handle_state_transitions(_delta: float) -> void:
	match _current_state:
		State.GROUND:
			if not is_on_floor():
				_change_state(State.AIR)
				return
				
			# Check jump (transition handled in physics, but logic could be here)
			# Currently jump logic is inside _handle_ground_physics which effectively keeps us 
			# in GROUND for one frame then move_and_slide makes is_on_floor false -> AIR next frame.
			
		State.AIR:
			if is_on_floor():
				_change_state(State.GROUND)
				return
			
			if _check_wall_run_entry():
				_change_state(State.WALL_RUN)
				return
				
			if _check_mantle_entry():
				_change_state(State.MANTLE)
				return
				
		State.WALL_RUN:
			if is_on_floor():
				_change_state(State.GROUND)
				return
				
			# Check for wall run exit conditions (fall off, jump off)
			if not _check_wall_run_sustain():
				_change_state(State.AIR)
				return

## Applies movement logic when the character is on the floor
func _handle_ground_physics(delta: float) -> void:
	if _jump_buffer_timer > 0:
		_perform_jump()
		# If we jumped, we immediately process air physics for this frame to allow air strafing/control immediately
		# In state machine, we can force a transition or just call air physics this one time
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


func _check_wall_run_entry() -> bool:
	if _wall_run_cooldown_timer > 0: return false
	
	var is_near_wall = false
	var wall_normal = Vector3.ZERO
	var side = 0
	
	if ray_left.is_colliding():
		wall_normal = ray_left.get_collision_normal()
		is_near_wall = true
		side = -1
	elif ray_right.is_colliding():
		wall_normal = ray_right.get_collision_normal()
		is_near_wall = true
		side = 1
		
	if is_near_wall:
		# Project velocity onto wall plane
		var wall_tangent = wall_normal.cross(Vector3.UP).normalized()
		var player_fwd = -head.global_transform.basis.z
		
		# If tangent opposes player look, flip it
		if wall_tangent.dot(player_fwd) < 0:
			wall_tangent = -wall_tangent
			
		var speed_along_wall = velocity.dot(wall_tangent)
		
		var moving_fast_along_wall = speed_along_wall > 4.0
		var holding_forward = _move_input.y < -0.1
		
		if velocity.y < 2.0 and (moving_fast_along_wall or holding_forward):
			# HEIGHT CHECK:
			# Ensure the wall exists at least 'min_wall_height' above the hit point
			# to avoid snapping to small ledges/stairs.
			var height_check_start = global_position + (wall_normal * 0.5) + (Vector3.UP * min_wall_height)
			var height_check_dir = -wall_normal * 2.0
			
			var space_state = get_world_3d().direct_space_state
			var query = PhysicsRayQueryParameters3D.create(height_check_start, height_check_start + height_check_dir)
			query.collision_mask = collision_mask # Use same mask as player
			
			var height_hit = space_state.intersect_ray(query)
			
			if not height_hit.is_empty():
				# Wall is tall enough!
				_wall_run_normal = wall_normal
				
				# Tilt Camera
				_camera_roll = side * wall_run_roll
				
				# Apply Climb Boost
				var speed_factor = clampf(speed_along_wall / ground_speed, 0.5, 2.0)
				velocity.y = wall_climb_speed * speed_factor
				
				return true
			
	return false

func _check_wall_run_sustain() -> bool:
	# Push against wall slightly to keep raycast active
	velocity -= _wall_run_normal * 1.0
	
	# WALL LENGTH CHECK:
	# Use the active ray to check if we are about to run out of wall
	# If the ray is no longer colliding, we are at the end.
	var is_still_colliding = false
	if _wall_run_normal.dot(ray_left.target_position) > 0: # Left wall
		# ray_left target is LEFT, so dot with normal (which points OUT)
		# Wait, if wall is on left, normal points RIGHT.
		# Ray Left points LEFT.
		# Let's just check which ray was used.
		# A simpler way: Check both rays again.
		pass
	
	# Re-check side rays to verify wall presence
	# We rely on _handle_wall_run_physics pushing us INTO the wall to maintain this collision.
	# If the wall ends, the ray will miss.
	
	var wall_still_there = false
	if ray_left.is_colliding() or ray_right.is_colliding():
		wall_still_there = true
		
	if not wall_still_there:
		_wall_run_cooldown_timer = 0.5
		return false
	
	# Check if we should fall off (moving too slow)
	if velocity.length() < 1.0:
		_wall_run_cooldown_timer = 0.5
		return false
		
	# Wall Jump logic acts as an exit condition
	if Input.is_action_just_pressed("jump"):
		# Calculate Wall Jump Impulse
		# Titanfall 2 Style: 
		# 1. Additive impulse away from wall (doesn't kill forward speed)
		# 2. Additive impulse up
		
		# Wall normal pushes us away
		var jump_push = _wall_run_normal * wall_jump_force
		# Upward boost
		var jump_up = Vector3.UP * wall_jump_force
		
		# Apply additive impulse
		velocity += jump_push + jump_up
		
		# Ensure we have at least some vertical pop (in case we were falling fast)
		if velocity.y < wall_jump_force:
			velocity.y = wall_jump_force
			
		_wall_run_cooldown_timer = 0.5 # 0.5s cooldown before you can grab same wall
		jumped.emit(global_position)
		return false
		
	return true

func _handle_wall_run_physics(delta: float) -> void:
	# Gravity
	velocity.y -= wall_run_gravity * delta
	
	# Stick to wall
	var wall_tangent = _wall_run_normal.cross(Vector3.UP).normalized()
	
	# Determine direction based on player facing
	var player_fwd = -head.global_transform.basis.z
	if wall_tangent.dot(player_fwd) < 0:
		wall_tangent = -wall_tangent
		
	# Move along wall
	# MOMENTUM PRESERVATION FIX:
	# Don't clamp speed to wall_run_speed if we are already going faster
	# But ensure we have at least wall_run_speed
	var current_h_speed = Vector3(velocity.x, 0, velocity.z).length()
	var target_speed = maxf(current_h_speed, wall_run_speed)
	
	velocity.x = wall_tangent.x * target_speed
	velocity.z = wall_tangent.z * target_speed


func _check_mantle_entry() -> bool:
	if velocity.y > 1.0: return false # Don't mantle while rising fast
	
	var space_state = get_world_3d().direct_space_state
	var head_origin = head.global_position
	var fwd = -head.global_transform.basis.z
	
	# 1. Chest Ray (should hit)
	var chest_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.DOWN * 0.5, head_origin + Vector3.DOWN * 0.5 + fwd * 0.8)
	chest_query.exclude = [get_rid()]
	var chest_hit = space_state.intersect_ray(chest_query)
	
	if not chest_hit: return false
	
	# 2. Head Ray (should NOT hit)
	var head_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.UP * 0.2, head_origin + Vector3.UP * 0.2 + fwd * 0.8)
	head_query.exclude = [get_rid()]
	var head_hit = space_state.intersect_ray(head_query)
	
	if head_hit: return false
	
	# 3. Downward Ray to find ledge top
	var wall_norm = chest_hit.normal
	if wall_norm.y > 0.5: return false # It's a slope
	
	var search_origin = chest_hit.position - (wall_norm * 0.3) + Vector3.UP * 1.0
	var down_query = PhysicsRayQueryParameters3D.create(search_origin, search_origin + Vector3.DOWN * 1.5)
	down_query.exclude = [get_rid()]
	var top_hit = space_state.intersect_ray(down_query)
	
	if top_hit:
		# Check distance to avoid mantling things too far away
		if top_hit.position.y - global_position.y > 2.5: return false
		
		_mantle_target_pos = top_hit.position
		return true
		
	return false


func _handle_mantle_physics(delta: float) -> void:
	_mantle_timer += delta
	if _mantle_timer > mantle_duration_limit:
		_change_state(State.AIR)
		return
		
	var to_target = _mantle_target_pos - global_position
	var horizontal_dist = Vector2(to_target.x, to_target.z).length()
	
	# Pull up if still below ledge
	if to_target.y > 0.1:
		velocity.y = to_target.y * mantle_speed
		# Damp horizontal velocity to avoid flying past it
		velocity.x *= 0.9
		velocity.z *= 0.9
	else:
		# Pull forward over the lip
		velocity.y = 0.5 # Tiny bit of up to clear friction
		var fwd = -transform.basis.z
		velocity.x = fwd.x * mantle_forward_boost
		velocity.z = fwd.z * mantle_forward_boost
		
	# Exit conditions
	if to_target.y <= 0.2 and horizontal_dist < 0.6:
		# Snap to top slightly and finish
		global_position.y = _mantle_target_pos.y + 0.1
		velocity.y = 0
		_change_state(State.GROUND)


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

func _play_sound(stream: AudioStream, pitch_scale: float = 1.0) -> void:
	if not stream: return
	
	# Find a player in the pool to use
	var player = _audio_pool[_pool_index]
	_pool_index = (_pool_index + 1) % _audio_pool.size()
	
	player.stream = stream
	# Add a small random variation (±10%) to the base pitch
	var random_variation = randf_range(0.9, 1.1)
	player.pitch_scale = pitch_scale * random_variation
	player.play()

# --- Debug Visualization Signals ---

func _on_successful_bhop(speed: float) -> void:
	_play_sound(sound_bhop, 1.0 + (speed - ground_speed) * 0.05) # Pitch up with speed!
	
	# Draw a line from where we were to where we are, indicating a successful hop
	# We use global_position (current) and _last_position isn't enough for the full arc,
	# but for a simple "bhop connection" line, we can draw a line.
	# Actually, let's draw a line from the PREVIOUS jump position?
	# For now, let's just draw a sphere and speed text.
	DebugDraw3D.draw_sphere(global_position, 0.5, Color.CYAN, 5.0)
	DebugDraw3D.draw_text(global_position + Vector3.UP * 1.5, "BHOP! %.1f" % speed, 32, Color.CYAN, 10.0)

func _on_landed(impact_velocity: Vector3) -> void:
	_play_sound(sound_land)
	# DebugDraw3D.draw_arrow(global_position, global_position + impact_velocity.normalized(), Color.RED, 0.2, true, 2.0)

func _on_jumped(pos: Vector3) -> void:
	_play_sound(sound_jump)
	if metrics_logger:
		metrics_logger.log_event("JUMP", pos)

func handle_death(pos: Vector3) -> void:
	if metrics_logger:
		metrics_logger.log_event("DEATH", pos)
