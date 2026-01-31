extends CharacterBody3D

## First-Person Controller with Quake-style physics.
## Uses SourcePhysics library for core math and MovementConfig for tuning.

signal successful_bhop(speed: float)
signal landed(impact_velocity: Vector3)
signal jumped(position: Vector3)

enum AutoJumpMode { OFF, HOLD, ALWAYS }
enum State { GROUND, AIR, WALL_RUN, MANTLE }

@export var movement_config: MovementConfig
@export var auto_jump: AutoJumpMode = AutoJumpMode.OFF

@onready var head: Node3D = $Head
@onready var camera_controller: CameraController = $Head
@onready var audio_manager: PlayerAudioManager = $AudioManager
@onready var ray_left: RayCast3D = $RayCastLeft
@onready var ray_right: RayCast3D = $RayCastRight

var metrics_logger: MetricsLogger

var _current_state: State = State.GROUND
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _move_input: Vector2 = Vector2.ZERO
var _look_input: Vector2 = Vector2.ZERO
var _wish_dir: Vector3 = Vector3.ZERO
var _was_on_floor_last_frame: bool = true

var _wall_run_normal: Vector3 = Vector3.ZERO
var _last_wall_normal: Vector3 = Vector3.ZERO
var _wall_run_cooldown_timer: float = 0.0

var _mantle_target_pos: Vector3 = Vector3.ZERO
var _mantle_timer: float = 0.0

# --- PROXY ACCESSORS FOR PHYSICS TWEAKER UI COMPATIBILITY ---
# These allow the runtime UI to get/set values on the player, passing them to the resource.

var ground_speed: float:
	get: return movement_config.ground_speed if movement_config else 6.0
	set(v): if movement_config: movement_config.ground_speed = v

var ground_acceleration: float:
	get: return movement_config.ground_acceleration if movement_config else 40.0
	set(v): if movement_config: movement_config.ground_acceleration = v

var ground_friction: float:
	get: return movement_config.ground_friction if movement_config else 6.0
	set(v): if movement_config: movement_config.ground_friction = v

var stop_speed: float:
	get: return movement_config.stop_speed if movement_config else 0.5
	set(v): if movement_config: movement_config.stop_speed = v

var jump_impulse: float:
	get: return movement_config.jump_impulse if movement_config else 4.5
	set(v): if movement_config: movement_config.jump_impulse = v

var air_acceleration: float:
	get: return movement_config.air_acceleration if movement_config else 500.0
	set(v): if movement_config: movement_config.air_acceleration = v

var air_speed_limit: float:
	get: return movement_config.air_speed_limit if movement_config else 2.0
	set(v): if movement_config: movement_config.air_speed_limit = v

var bhop_buffer_time: float:
	get: return movement_config.bhop_buffer_time if movement_config else 0.1
	set(v): if movement_config: movement_config.bhop_buffer_time = v

var coyote_time: float:
	get: return movement_config.coyote_time if movement_config else 0.15
	set(v): if movement_config: movement_config.coyote_time = v

var soft_speed_limit: float:
	get: return movement_config.soft_speed_limit if movement_config else 12.0
	set(v): if movement_config: movement_config.soft_speed_limit = v

var soft_speed_drag: float:
	get: return movement_config.soft_speed_drag if movement_config else 2.0
	set(v): if movement_config: movement_config.soft_speed_drag = v


var wall_run_speed: float:
	get: return movement_config.wall_run_speed if movement_config else 12.0
	set(v): if movement_config: movement_config.wall_run_speed = v

var wall_run_gravity: float:
	get: return movement_config.wall_run_gravity if movement_config else 4.0
	set(v): if movement_config: movement_config.wall_run_gravity = v

var wall_jump_force: float:
	get: return movement_config.wall_jump_force if movement_config else 8.0
	set(v): if movement_config: movement_config.wall_jump_force = v

var wall_climb_speed: float:
	get: return movement_config.wall_climb_speed if movement_config else 4.0
	set(v): if movement_config: movement_config.wall_climb_speed = v

var min_wall_height: float:
	get: return movement_config.min_wall_height if movement_config else 1.5
	set(v): if movement_config: movement_config.min_wall_height = v

var mantle_speed: float:
	get: return movement_config.mantle_speed if movement_config else 15.0
	set(v): if movement_config: movement_config.mantle_speed = v

var mantle_forward_boost: float:
	get: return movement_config.mantle_forward_boost if movement_config else 5.0
	set(v): if movement_config: movement_config.mantle_forward_boost = v

var mantle_duration_limit: float:
	get: return movement_config.mantle_duration_limit if movement_config else 0.5
	set(v): if movement_config: movement_config.mantle_duration_limit = v

# Camera accessors
var base_fov: float:
	get: return camera_controller.base_fov if camera_controller else 75.0
	set(v): if camera_controller: camera_controller.base_fov = v

var wall_run_roll: float:
	get: return camera_controller.wall_run_roll if camera_controller else 15.0
	set(v): if camera_controller: camera_controller.wall_run_roll = v


func _ready() -> void:
	if Engine.get_version_info().hex >= 0x040300:
		set_physics_interpolation_mode(Node.PHYSICS_INTERPOLATION_MODE_ON)
	
	# Ensure correct initial state
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	auto_jump = AutoJumpMode.OFF
	
	_setup_raycasts()
	_connect_signals()
	_setup_metrics_logger()
	
	# Default config if missing
	if not movement_config:
		movement_config = load("res://Scripts/Player/Resources/default_movement.tres")
		if not movement_config:
			movement_config = MovementConfig.new() # Fallback to code defaults


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		if camera_controller:
			camera_controller.apply_mouse_look(event.relative, self)
	
	if event.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time
	
	if event.is_action_pressed("escape"):
		if not get_tree().paused:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_move_input = Input.get_vector("left", "right", "up", "down")
	
	if auto_jump == AutoJumpMode.ALWAYS:
		_jump_buffer_timer = bhop_buffer_time
	elif auto_jump == AutoJumpMode.HOLD and Input.is_action_pressed("jump"):
		_jump_buffer_timer = bhop_buffer_time
	
	_look_input = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if camera_controller:
		camera_controller.apply_controller_look(_look_input, delta, self)
		camera_controller.update_movement_state(velocity, ground_speed, _current_state == State.WALL_RUN)


func _physics_process(delta: float) -> void:
	if _wall_run_cooldown_timer > 0:
		_wall_run_cooldown_timer = maxf(_wall_run_cooldown_timer - delta, 0.0)
	
	_log_metrics()
	_update_footsteps(delta)
	
	_wish_dir = (transform.basis * Vector3(_move_input.x, 0, _move_input.y)).normalized()
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	
	_handle_state_transitions(delta)

	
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
	
	if is_on_floor() and not _was_on_floor_last_frame:
		landed.emit(velocity)


func _log_metrics() -> void:
	if not metrics_logger:
		return
	var combined_input := Vector2(_move_input.length(), _look_input.x)
	metrics_logger.log_frame(self, combined_input)


func _update_footsteps(delta: float) -> void:
	if not audio_manager:
		return
	var h_speed := Vector3(velocity.x, 0, velocity.z).length()
	audio_manager.update_footsteps(delta, h_speed, is_on_floor())


func _change_state(new_state: State) -> void:
	if _current_state == new_state:
		return
	
	# Exit current state
	if _current_state == State.WALL_RUN:
		_last_wall_normal = Vector3.ZERO
		if camera_controller:
			camera_controller.reset_roll()
	
	_current_state = new_state
	
	# Enter new state
	match _current_state:
		State.GROUND:
			if camera_controller:
				camera_controller.reset_roll()
		State.MANTLE:
			_mantle_timer = 0.0
		State.WALL_RUN:
			pass


func _handle_state_transitions(_delta: float) -> void:
	match _current_state:
		State.GROUND:
			if not is_on_floor():
				_change_state(State.AIR)
				return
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
			if not _check_wall_run_sustain():
				_change_state(State.AIR)
				return


func _handle_ground_physics(delta: float) -> void:
	if _jump_buffer_timer > 0:
		_perform_jump()
		_handle_air_physics(delta)
		return
	
	# DELEGATE TO SOURCEPHYSICS
	velocity = SourcePhysics.apply_friction(velocity, stop_speed, ground_friction, delta)
	velocity = SourcePhysics.accelerate(velocity, _wish_dir, ground_speed, ground_acceleration, delta)


func _handle_air_physics(delta: float) -> void:
	# Coyote Jump
	if _coyote_timer > 0 and _jump_buffer_timer > 0:
		_perform_jump()
		return

	if not is_on_floor():
		velocity += SourcePhysics.get_gravity_vector() * delta
	
	# DELEGATE TO SOURCEPHYSICS
	velocity = SourcePhysics.accelerate(velocity, _wish_dir, air_speed_limit, air_acceleration, delta)
	
	# Soft Speed Cap (prevents infinite bhop acceleration)
	velocity = SourcePhysics.apply_soft_cap(velocity, soft_speed_limit, soft_speed_drag, delta)


func _check_wall_run_entry() -> bool:
	if _wall_run_cooldown_timer > 0:
		return false
	
	var is_near_wall := false
	var wall_normal := Vector3.ZERO
	var side := 0
	
	if ray_left.is_colliding():
		wall_normal = ray_left.get_collision_normal()
		is_near_wall = true
		side = -1
	elif ray_right.is_colliding():
		wall_normal = ray_right.get_collision_normal()
		is_near_wall = true
		side = 1
	
	if not is_near_wall:
		return false
	
	var wall_tangent := wall_normal.cross(Vector3.UP).normalized()
	var player_fwd := -head.global_transform.basis.z
	
	if wall_tangent.dot(player_fwd) < 0:
		wall_tangent = -wall_tangent
	
	var speed_along_wall := velocity.dot(wall_tangent)
	var moving_fast_along_wall := speed_along_wall > 4.0
	var holding_forward := _move_input.y < -0.1
	
	if velocity.y >= 2.0:
		return false
	
	if not moving_fast_along_wall or not holding_forward:
		return false
	
	_wall_run_normal = wall_normal
	if camera_controller:
		camera_controller.apply_roll(side * wall_run_roll)
	return true


func _check_wall_run_sustain() -> bool:
	var wall_normal := Vector3.ZERO
	var is_still_near := false
	
	if ray_left.is_colliding():
		wall_normal = ray_left.get_collision_normal()
		is_still_near = true
	elif ray_right.is_colliding():
		wall_normal = ray_right.get_collision_normal()
		is_still_near = true
	
	if not is_still_near:
		return false
		
	# Check if we turned away
	var player_fwd := -head.global_transform.basis.z
	if player_fwd.dot(wall_normal) > 0.5:
		return false
		
	_wall_run_normal = wall_normal
	
	if is_on_floor():
		return false
		
	if Input.is_action_just_pressed("jump"):
		_perform_wall_jump(wall_normal)
		return false
		
	return true


func _handle_wall_run_physics(delta: float) -> void:
	# Custom gravity for wall run
	velocity.y -= wall_run_gravity * delta
	
	var wall_tangent := _wall_run_normal.cross(Vector3.UP).normalized()
	var player_fwd := -head.global_transform.basis.z
	if wall_tangent.dot(player_fwd) < 0:
		wall_tangent = -wall_tangent
	
	var speed_along_wall := velocity.dot(wall_tangent)
	var speed_factor := clampf(speed_along_wall / ground_speed, 0.5, 2.0)
	
	# Stick to wall
	velocity -= _wall_run_normal * 10.0 * delta
	
	# Climb/descend input
	if Input.is_action_pressed("jump"):
		velocity.y = wall_climb_speed
	
	# Accelerate along wall
	velocity = SourcePhysics.accelerate(velocity, wall_tangent, wall_run_speed, ground_acceleration, delta)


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


func _perform_jump() -> void:
	velocity.y = jump_impulse
	_coyote_timer = 0.0 # Prevent double coyote jumps
	jumped.emit(global_position)
	
	var h_speed := Vector3(velocity.x, 0, velocity.z).length()
	if h_speed > ground_speed + 1.0:
		if audio_manager:
			audio_manager.play_bhop(h_speed, ground_speed)
		successful_bhop.emit(h_speed)
	else:
		if audio_manager:
			audio_manager.play_jump()


func _perform_wall_jump(wall_normal: Vector3) -> void:
	velocity += wall_normal * wall_jump_force
	velocity.y = jump_impulse
	_wall_run_cooldown_timer = 0.5
	if audio_manager:
		audio_manager.play_jump()


func _setup_raycasts() -> void:
	ray_left.enabled = true
	ray_right.enabled = true
	ray_left.target_position = Vector3(-1.0, 0, 0) # Adjust based on player width
	ray_right.target_position = Vector3(1.0, 0, 0)


func _connect_signals() -> void:
	# Optional: Connect config changed signal if we add one to MovementConfig
	pass


func _setup_metrics_logger() -> void:
	# Try to find logger in scene
	var logger = get_tree().get_first_node_in_group("metrics_logger")
	if logger:
		metrics_logger = logger as MetricsLogger
	else:
		# Or create one if not found (legacy support)
		pass
