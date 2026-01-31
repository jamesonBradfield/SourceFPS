class_name FPSController
extends CharacterBody3D

## First-Person Controller with Quake-style physics.
## Uses SourcePhysics library for core math and MovementConfig for tuning.
## Refactored for Zero-Boilerplate and Tool-Assisted Development.

# --- SIGNALS ---
signal state_changed(from: State, to: State)
signal physics_event(event_name: String, data: Dictionary)
# Legacy/Specific signals for audio/visuals
signal successful_bhop(speed: float)
signal landed(impact_velocity: Vector3)
signal jumped(position: Vector3)

# Continuous Signals (for decoupling)
signal physics_frame_done(player: FPSController, input: Vector2)
signal step_check(delta: float, speed: float, grounded: bool)

# --- ENUMS & CONSTANTS ---
enum State { GROUND, AIR, WALL_RUN, CLAMBER }

# --- CONFIGURATION ---
@export var movement_config: MovementConfig
@export var input_device_id: int = -2:
	set(value):
		input_device_id = value
		if input_handler: input_handler.input_device_id = value
		
@export var auto_jump: int = 0: 
	set(value):
		auto_jump = value
		if input_handler: input_handler.set("auto_jump", value)

# --- COMPONENT REFERENCES ---
@onready var head: Node3D = $Head
@onready var camera_controller: CameraController = $Head
@onready var ray_left: RayCast3D = $RayCastLeft
@onready var ray_right: RayCast3D = $RayCastRight
@onready var _audio_manager_node: PlayerAudioManager = $AudioManager

# --- NEW COMPONENTS ---
var input_handler: InputHandler
@export var command_override: UserCmd
@export var network_sync: MultiplayerSynchronizer

# --- NETWORK STATE (Shadow State) ---
@export var _network_pos: Vector3
@export var _network_vel: Vector3

# --- STATE VARIABLES ---
var _current_state: State = State.GROUND
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _was_on_floor_last_frame: bool = true
var _prev_jump_state: bool = false # For edge detection

# Wall Run State
var _wall_run_normal: Vector3 = Vector3.ZERO
var _last_wall_normal: Vector3 = Vector3.ZERO
var _wall_run_cooldown_timer: float = 0.0

# Clamber State
var _clamber_target_pos: Vector3 = Vector3.ZERO
var _clamber_timer: float = 0.0

# --- INITIALIZATION ---
func _ready() -> void:
	# Setup InputHandler
	input_handler = InputHandler.new()
	input_handler.name = "InputHandler"
	# CRITICAL: Forward the stored device ID (set before _ready by NetworkManager)
	input_handler.input_device_id = input_device_id
	add_child(input_handler)
	
	print("[FPSController] Ready with input_device_id: %d" % input_device_id)
	
	# Networking Authority Setup
	var peer_id = name.to_int()
	if peer_id != 0:
		set_multiplayer_authority(peer_id)
	
	# Local vs Remote configuration
	if is_multiplayer_authority():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if camera_controller and camera_controller.camera:
			camera_controller.camera.current = true
			
		# Local: 2D Audio (Non-spatial)
		if _audio_manager_node and _audio_manager_node.has_method("set_spatial"):
			_audio_manager_node.set_spatial(false)
	else:
		# Disable inputs and camera for remote players
		set_process_unhandled_input(false)
		input_handler.set_process_unhandled_input(false)
		
		# Remote: 3D Audio (Spatial)
		if _audio_manager_node and _audio_manager_node.has_method("set_spatial"):
			_audio_manager_node.set_spatial(true)
		
		if camera_controller:
			camera_controller.set_process(false)
			if camera_controller.camera:
				camera_controller.camera.current = false
			if camera_controller.has_method("disable_visual_aids"):
				camera_controller.disable_visual_aids()

	if Engine.get_version_info().hex >= 0x040300:
		set_physics_interpolation_mode(Node.PHYSICS_INTERPOLATION_MODE_ON)
	
	_setup_raycasts()
	# load config or if we can't create a new one
	_ensure_config()
	# connect audio functions to events from input (gotta check if the audio manager distinguishes the events from each player).
	_connect_tooling()

# seems solid if the raycasts exist by now, should throw an error if they don't
func _setup_raycasts() -> void:
	ray_left.enabled = true
	ray_right.enabled = true
	ray_left.target_position = Vector3(-1.0, 0, 0)
	ray_right.target_position = Vector3(1.0, 0, 0)

# on first look seems solid
func _ensure_config() -> void:
	if not movement_config:
		# should throw an error if this doesn't exist, it should exist.
		movement_config = load("res://Scripts/Player/Resources/default_movement.tres")
		if not movement_config:
			movement_config = MovementConfig.new()

# don't really like the has_method convention here it implies we want to direct call, but don't know our codebase, it's bad practice.
func _connect_tooling() -> void:
	var logger = get_tree().get_first_node_in_group("metrics_logger")
	if logger:
		if logger.has_method("log_frame"):
			physics_frame_done.connect(logger.log_frame)
		if logger.has_method("log_event"):
			physics_event.connect(func(name, data): 
				var pos = data.get("pos", global_position)
				logger.log_event(name, pos, str(data))
			)
	# need to be sure both audio_managers aren't recieving this input (havent seen any code to differentiate the controllers yet) (should also be 3d, (place sounds at the controller that makes them)).
	if _audio_manager_node:
		#other than the above seems like this is sound, though I'd like a neater case statement and less repitition
		if _audio_manager_node.has_method("play_jump"):
			jumped.connect(func(_pos): _audio_manager_node.play_jump())
		if _audio_manager_node.has_method("play_bhop"):
			successful_bhop.connect(func(speed): _audio_manager_node.play_bhop(speed, movement_config.ground_speed))
		if _audio_manager_node.has_method("update_footsteps"):
			step_check.connect(_audio_manager_node.update_footsteps)

# --- INPUT HANDLING ---
func _unhandled_input(event: InputEvent) -> void:
	_handle_pause_toggle(event)

func _handle_pause_toggle(event: InputEvent) -> void:
	# Filter by device: reject joypad events from wrong controller
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if input_device_id >= 0 and event.device != input_device_id:
			return
		if input_device_id == -1:  # Keyboard-only player ignores all joypad
			return
	
	if event.is_action_pressed("escape"):
		# Toggle Pause (Local only, does not freeze physics/network)
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			input_handler.set_process_unhandled_input(false)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			input_handler.set_process_unhandled_input(true)

func _process(delta: float) -> void:
	# Camera update for smoothing / bob
	if camera_controller:
		camera_controller.update_movement_state(velocity, movement_config.ground_speed, _current_state == State.WALL_RUN)

# --- PHYSICS PIPELINE ---
func _physics_process(delta: float) -> void:
	# 1. Authority Check
	if not is_multiplayer_authority():
		_process_net_interpolation(delta)
		return

	# 2. Input Fetch
	var cmd: UserCmd
	
	# If Paused (Mouse Visible) - Do NOT fetch new inputs
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		cmd = UserCmd.new()
		cmd.look_angle = Vector2(rotation.y, head.rotation.x) # Maintain look
	elif command_override:
		cmd = command_override
	else:
		cmd = input_handler.fetch_command(global_rotation.y)
	
	# 3. Physics Step
	_run_physics_step(cmd, delta)
	
	# 4. Network Sync
	_network_pos = global_position
	_network_vel = velocity
# this is to remove the jitter of (unevenly spaced network events), we need to interpolate this "visual representation" because sometimes the network sends a snapshot out of sync, it can't be relied upon.
# complex interps use bezier curves for better visuals of "player dummies" but this essentially turns a teleporting mess into a smooth movement.
func _process_net_interpolation(delta: float) -> void:
	# Simple linear interpolation for remote peers
	# In a real production environment, use a jitter buffer or snapshot interpolation
	global_position = global_position.lerp(_network_pos, 20.0 * delta)
	# Velocity is synced for visuals (animation trees etc), not physics integration
	velocity = velocity.lerp(_network_vel, 20.0 * delta)

func _run_physics_step(cmd: UserCmd, delta: float) -> void:
	# Apply Look Angles
	# UserCmd.look_angle contains absolute [yaw, pitch]
	rotation.y = cmd.look_angle.x
	if head:
		head.rotation.x = cmd.look_angle.y
	
	# 2. Global State Updates
	_process_timers(delta)
	_process_gravity(delta)
	
	# 3. State Execution (Guard Clauses)
	# Use derived jump pressed state? Or pass it?
	# We'll use cmd.jump vs _prev_jump_state inside the handlers or calculate here.
	# For cleaner code, we check here:
	# I understand these are mutually exclusive, but it took a bit, we need to explicitly state in the above comment that or else someone might refactor in a lapse of judgement and end up parsing wallrunning while grounded.	
	if _try_handle_clamber(delta, cmd): 
		_finalize_frame(delta, cmd)
		return
		
	if _try_handle_wall_run(delta, cmd):
		_finalize_frame(delta, cmd)
		return
		
	if _try_handle_ground_movement(delta, cmd):
		_finalize_frame(delta, cmd)
		return
	
	# 4. Fallback (Air Movement) this fallback makes sense, but seems like a messy workaround that will break if we decide on more complex air logic.
	_handle_air_movement(delta, cmd)
	
	# 5. Final Integration
	_finalize_frame(delta, cmd)

func _finalize_frame(delta: float, cmd: UserCmd) -> void:
	#data caching, nice!
	_was_on_floor_last_frame = is_on_floor()
	move_and_slide()
	_check_landing_effects()
	
	# Store previous input state
	_prev_jump_state = cmd.jump
	
	# Emit continuous signals (Tooling)
	physics_frame_done.emit(self, Vector2(cmd.wish_dir.length(), cmd.look_angle.x))
	
	var h_speed = Vector3(velocity.x, 0, velocity.z).length()
	step_check.emit(delta, h_speed, is_on_floor())

#just a simple wrapper for other physics stuff. (I honestly really like the idea of a dynamic signal like this!)
func _check_landing_effects() -> void:
	if is_on_floor() and not _was_on_floor_last_frame:
		landed.emit(velocity)
		physics_event.emit("landed", {"velocity": velocity})


# --- PIPELINE STAGE 2: GLOBAL UPDATES ---
# milquetoast logic, not even gonna comment this as it just seems like logic
func _process_timers(delta: float) -> void:
	if _wall_run_cooldown_timer > 0:
		_wall_run_cooldown_timer = maxf(_wall_run_cooldown_timer - delta, 0.0)
	
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	if is_on_floor():
		_coyote_timer = movement_config.coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

func _process_gravity(delta: float) -> void:
	if _current_state == State.CLAMBER:
		return 
		
	if _current_state == State.WALL_RUN:
		velocity.y -= movement_config.wall_run_gravity * delta
		return
	
	if not is_on_floor():
		var gravity_vec = SourcePhysics.get_gravity_vector()
		velocity += gravity_vec * delta

# --- PIPELINE STAGE 3: STATE EXECUTION ---
# I honestly couldn't come up with something this decoupled if I tried, props to gemini! I love this.
# --- CLAMBER STATE ---
class ClamberResult:
	var can_clamber: bool
	var target_pos: Vector3
	func _init(can: bool, pos: Vector3 = Vector3.ZERO): can_clamber = can; target_pos = pos

func can_clamber() -> ClamberResult:
	if velocity.y > 1.0: return ClamberResult.new(false)
	
	var space_state = get_world_3d().direct_space_state
	var head_origin = head.global_position
	var fwd = -head.global_transform.basis.z
	
	# 1. Chest Ray
	var chest_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.DOWN * 0.5, head_origin + Vector3.DOWN * 0.5 + fwd * 0.8)
	chest_query.exclude = [get_rid()]
	var chest_hit = space_state.intersect_ray(chest_query)
	if not chest_hit: return ClamberResult.new(false)
	
	# 2. Head Ray
	var head_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.UP * 0.2, head_origin + Vector3.UP * 0.2 + fwd * 0.8)
	head_query.exclude = [get_rid()]
	var head_hit = space_state.intersect_ray(head_query)
	if head_hit: return ClamberResult.new(false)
	
	# 3. Downward Ray
	var wall_norm = chest_hit.normal
	if wall_norm.y > 0.5: return ClamberResult.new(false) # Slope
	
	var search_origin = chest_hit.position - (wall_norm * 0.3) + Vector3.UP * 1.0
	var down_query = PhysicsRayQueryParameters3D.create(search_origin, search_origin + Vector3.DOWN * 1.5)
	down_query.exclude = [get_rid()]
	var top_hit = space_state.intersect_ray(down_query)
	
	if top_hit:
		if top_hit.position.y - global_position.y > 2.5: return ClamberResult.new(false)
		return ClamberResult.new(true, top_hit.position)
		
	return ClamberResult.new(false)

func _try_handle_clamber(delta: float, cmd: UserCmd) -> bool:
	# Check for Entry (seems we don't really understand what a clamber is, that is my bad I didn't really intend for it as a feature, but love what it is. Just intended to have a way to save momentum on barely clipping a platform.)
	if _current_state != State.CLAMBER:
		if not is_on_floor() and cmd.jump and _current_state != State.WALL_RUN: # Clamber on hold? or press? usually hold is fine 
			var result = can_clamber()
			if result.can_clamber:
				_transition_to(State.CLAMBER)
				_clamber_target_pos = result.target_pos
				_clamber_timer = 0.0
	
	# Execution
	if _current_state == State.CLAMBER:
		_execute_clamber(delta)
		return true
		
	return false

func _execute_clamber(delta: float) -> void:
	_clamber_timer += delta
	if _clamber_timer > movement_config.clamber_duration_limit:
		_transition_to(State.AIR)
		return
		
	var to_target = _clamber_target_pos - global_position
	var horizontal_dist = Vector2(to_target.x, to_target.z).length()
	
	if to_target.y > 0.1:
		velocity.y = to_target.y * movement_config.clamber_speed
		velocity.x *= 0.9
		velocity.z *= 0.9
	else:
		velocity.y = 0.5
		var fwd = -transform.basis.z
		velocity.x = fwd.x * movement_config.clamber_forward_boost
		velocity.z = fwd.z * movement_config.clamber_forward_boost
		
	if to_target.y <= 0.2 and horizontal_dist < 0.6:
		global_position.y = _clamber_target_pos.y + 0.1
		velocity.y = 0
		_transition_to(State.GROUND)

# --- WALL RUN STATE ---
class WallRunResult:
	var can_wall_run: bool
	var normal: Vector3
	var side: int
	func _init(can: bool, n: Vector3 = Vector3.ZERO, s: int = 0): can_wall_run = can; normal = n; side = s

func can_enter_wall_run(cmd: UserCmd) -> WallRunResult:
	if _wall_run_cooldown_timer > 0: return WallRunResult.new(false)
	if velocity.y >= 2.0: return WallRunResult.new(false)
	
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
	
	if not is_near_wall: return WallRunResult.new(false)
	
	var wall_tangent = wall_normal.cross(Vector3.UP).normalized()
	var player_fwd = -head.global_transform.basis.z
	if wall_tangent.dot(player_fwd) < 0: wall_tangent = -wall_tangent
	
	var speed_along_wall = velocity.dot(wall_tangent)
	var moving_fast = speed_along_wall > 4.0
	
	# Check if moving somewhat forward relative to wall (not just strafing away)
	# We don't have move_input vector anymore, just wish_dir.
	# If wish_dir aligns with wall tangent?
	var holding_forward = cmd.wish_dir.dot(wall_tangent) > 0.1
	
	if not moving_fast or not holding_forward: return WallRunResult.new(false)
	
	return WallRunResult.new(true, wall_normal, side)

func _check_wall_run_sustain(cmd: UserCmd) -> bool:
	if is_on_floor(): return false
	
	var wall_normal := Vector3.ZERO
	var is_still_near := false
	
	if ray_left.is_colliding():
		wall_normal = ray_left.get_collision_normal()
		is_still_near = true
	elif ray_right.is_colliding():
		wall_normal = ray_right.get_collision_normal()
		is_still_near = true
	
	if not is_still_near: return false
	
	var player_fwd = -head.global_transform.basis.z
	if player_fwd.dot(wall_normal) > 0.5: return false # Turned away
	
	_wall_run_normal = wall_normal
	return true

func _try_handle_wall_run(delta: float, cmd: UserCmd) -> bool:
	# Check Entry
	if _current_state != State.WALL_RUN and not is_on_floor():
		var result = can_enter_wall_run(cmd)
		if result.can_wall_run:
			_transition_to(State.WALL_RUN)
			_wall_run_normal = result.normal
			if camera_controller:
				camera_controller.apply_roll(result.side * camera_controller.wall_run_roll)
	
	# Execution
	if _current_state == State.WALL_RUN:
		if not _check_wall_run_sustain(cmd):
			_transition_to(State.AIR)
			return false
		
		# Wall Jump (Press Only)
		var jump_pressed = cmd.jump and not _prev_jump_state
		if jump_pressed:
			_perform_wall_jump(_wall_run_normal)
			_transition_to(State.AIR)
			return true
			
		_execute_wall_run(delta, cmd)
		return true
		
	return false

func _execute_wall_run(delta: float, cmd: UserCmd) -> void:
	var wall_tangent = _wall_run_normal.cross(Vector3.UP).normalized()
	var player_fwd = -head.global_transform.basis.z
	if wall_tangent.dot(player_fwd) < 0: wall_tangent = -wall_tangent
	
	# Stick to wall
	velocity -= _wall_run_normal * 10.0 * delta
	
	# Climb/Descend
	if cmd.jump: # Hold to climb
		velocity.y = movement_config.wall_climb_speed
	
	# Accelerate
	velocity = SourcePhysics.accelerate(velocity, wall_tangent, movement_config.wall_run_speed, movement_config.ground_acceleration, delta)

# --- GROUND MOVEMENT ---
func _try_handle_ground_movement(delta: float, cmd: UserCmd) -> bool:
	if is_on_floor():
		if _current_state != State.GROUND:
			_transition_to(State.GROUND)
			
		# Check Jump
		var jump_pressed = cmd.jump and not _prev_jump_state
		if jump_pressed or _jump_buffer_timer > 0:
			_perform_jump()
			_transition_to(State.AIR)
			_handle_air_movement(delta, cmd)
			return true
			
		# Execute Ground Physics
		velocity = SourcePhysics.apply_friction(velocity, movement_config.stop_speed, movement_config.ground_friction, delta)
		# Crucial: using cmd.wish_dir
		velocity = SourcePhysics.accelerate(velocity, cmd.wish_dir, movement_config.ground_speed, movement_config.ground_acceleration, delta)
		return true
		
	return false

# --- AIR MOVEMENT ---
func _handle_air_movement(delta: float, cmd: UserCmd) -> void:
	if _current_state != State.AIR:
		_transition_to(State.AIR)
		
	# Coyote Jump
	var jump_pressed = cmd.jump and not _prev_jump_state
	if _coyote_timer > 0 and (jump_pressed or _jump_buffer_timer > 0):
		_perform_jump()
	
	# Crucial: using cmd.wish_dir
	velocity = SourcePhysics.accelerate(velocity, cmd.wish_dir, movement_config.air_speed_limit, movement_config.air_acceleration, delta)
	velocity = SourcePhysics.apply_soft_cap(velocity, movement_config.soft_speed_limit, movement_config.soft_speed_drag, delta)

# --- ACTIONS & EVENTS ---
func _transition_to(new_state: State) -> void:
	if _current_state == new_state: return
	
	var old_state = _current_state
	_current_state = new_state
	state_changed.emit(old_state, new_state)
	physics_event.emit("state_changed", {"from": old_state, "to": new_state})
	
	# Exit Logic
	if old_state == State.WALL_RUN:
		_last_wall_normal = Vector3.ZERO
		if camera_controller: camera_controller.reset_roll()
		
	# Enter Logic
	if new_state == State.GROUND and camera_controller:
		camera_controller.reset_roll()

func _perform_jump() -> void:
	velocity.y = movement_config.jump_impulse
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	
	jumped.emit(global_position)
	physics_event.emit("jumped", {"pos": global_position})
	
	var h_speed = Vector3(velocity.x, 0, velocity.z).length()
	if h_speed > movement_config.ground_speed + 1.0:
		successful_bhop.emit(h_speed)
		physics_event.emit("bhop", {"speed": h_speed})

func _perform_wall_jump(wall_normal: Vector3) -> void:
	velocity += wall_normal * movement_config.wall_jump_force
	velocity.y = movement_config.jump_impulse
	_wall_run_cooldown_timer = 0.5
	
	jumped.emit(global_position)

