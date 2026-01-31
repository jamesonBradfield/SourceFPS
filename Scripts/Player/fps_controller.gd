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
enum AutoJumpMode { OFF, HOLD, ALWAYS }
enum State { GROUND, AIR, WALL_RUN, MANTLE }

# --- CONFIGURATION ---
@export var movement_config: MovementConfig
@export var auto_jump: AutoJumpMode = AutoJumpMode.OFF
@export var input_device_id: int = -2 # -2=All, -1=KbMouse, 0+=Joypad ID

# --- COMPONENT REFERENCES ---
@onready var head: Node3D = $Head
@onready var camera_controller: CameraController = $Head
@onready var ray_left: RayCast3D = $RayCastLeft
@onready var ray_right: RayCast3D = $RayCastRight
# Audio/Logger are now optional/decoupled via signals, but we keep references for setup if needed
@onready var _audio_manager_node: Node = $AudioManager

# --- STATE VARIABLES ---
var _current_state: State = State.GROUND
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _was_on_floor_last_frame: bool = true

# Wall Run State
var _wall_run_normal: Vector3 = Vector3.ZERO
var _last_wall_normal: Vector3 = Vector3.ZERO
var _wall_run_cooldown_timer: float = 0.0

# Mantle State
var _mantle_target_pos: Vector3 = Vector3.ZERO
var _mantle_timer: float = 0.0

# --- INNER CLASSES ---
class UserCommand:
	var wish_dir: Vector3
	var jump_pressed: bool
	var jump_held: bool
	var crouch_toggled: bool
	var move_input: Vector2
	var look_input: Vector2
	var look_angle: Vector2 # x=yaw, y=pitch

	func _init(p_wish_dir: Vector3, p_jump_pressed: bool, p_jump_held: bool, p_crouch: bool, p_move: Vector2, p_look: Vector2, p_look_angle: Vector2) -> void:
		wish_dir = p_wish_dir
		jump_pressed = p_jump_pressed
		jump_held = p_jump_held
		crouch_toggled = p_crouch
		move_input = p_move
		look_input = p_look
		look_angle = p_look_angle

# --- INITIALIZATION ---
func _ready() -> void:
	# Networking Authority Setup
	# The node name is set to the Peer ID by the spawner.
	var peer_id = name.to_int()
	if peer_id != 0:
		set_multiplayer_authority(peer_id)
	
	# Local vs Remote configuration
	if is_multiplayer_authority():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		
		# Ensure our camera is active
		if camera_controller and camera_controller.camera:
			camera_controller.camera.current = true
	else:
		# Disable inputs and camera for remote players
		set_process_unhandled_input(false)
		
		if camera_controller:
			camera_controller.set_process(false) # Stop camera logic
			if camera_controller.camera:
				camera_controller.camera.current = false
				
			# Hide UI components from remote players (Crosshair, Vignette)
			# We'll add a method to CameraController to handle this cleanly
			if camera_controller.has_method("disable_visual_aids"):
				camera_controller.disable_visual_aids()

	if Engine.get_version_info().hex >= 0x040300:
		set_physics_interpolation_mode(Node.PHYSICS_INTERPOLATION_MODE_ON)
	
	auto_jump = AutoJumpMode.OFF
	
	_setup_raycasts()
	_ensure_config()
	_connect_tooling()

func _ensure_config() -> void:
	if not movement_config:
		movement_config = load("res://Scripts/Player/Resources/default_movement.tres")
		if not movement_config:
			movement_config = MovementConfig.new()

func _connect_tooling() -> void:
	# 1. Metrics Logger (Loose Coupling via Group)
	var logger = get_tree().get_first_node_in_group("metrics_logger")
	if logger:
		if logger.has_method("log_frame"):
			physics_frame_done.connect(logger.log_frame)
		
		# Optional: Log events
		if logger.has_method("log_event"):
			physics_event.connect(func(name, data): 
				var pos = data.get("pos", global_position)
				logger.log_event(name, pos, str(data))
			)
			
	# 2. Audio Manager (Decoupled Connection)
	if _audio_manager_node:
		# Jump
		if _audio_manager_node.has_method("play_jump"):
			jumped.connect(func(_pos): _audio_manager_node.play_jump())
			
		# Bhop
		if _audio_manager_node.has_method("play_bhop"):
			successful_bhop.connect(func(speed): _audio_manager_node.play_bhop(speed, movement_config.ground_speed))
			
		# Footsteps
		if _audio_manager_node.has_method("update_footsteps"):
			step_check.connect(_audio_manager_node.update_footsteps)

# --- INPUT HANDLING ---
func _unhandled_input(event: InputEvent) -> void:
	_handle_mouse_look(event)
	_handle_pause_toggle(event)

func _handle_mouse_look(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: return
	if not event is InputEventMouseMotion: return
	
	# Device filtering for mouse
	if input_device_id >= 0: return # Joypad mode ignores mouse
	
	if camera_controller:
		camera_controller.apply_mouse_look(event.relative, self)

func _handle_pause_toggle(event: InputEvent) -> void:
	if event.is_action_pressed("escape"):
		if not get_tree().paused:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	var look_input = _get_input_vector("look_left", "look_right", "look_up", "look_down")
	if camera_controller:
		camera_controller.apply_controller_look(look_input, delta, self)
		camera_controller.update_movement_state(velocity, movement_config.ground_speed, _current_state == State.WALL_RUN)

# --- PHYSICS PIPELINE ---
func _physics_process(delta: float) -> void:
	# 1. Authority Check
	if name.to_int() == multiplayer.get_unique_id():
		# 2. Data Gathering
		var cmd = _build_command(delta)
		
		# 3. Run Physics Step
		_run_physics_step(cmd, delta)
	else:
		# TODO: Add interpolation logic here
		pass

func _run_physics_step(cmd: UserCommand, delta: float) -> void:
	# 2. Global State Updates
	_process_timers(delta)
	_process_gravity(delta)
	
	# 3. State Execution (Guard Clauses)
	if _try_handle_mantle(delta, cmd): 
		_finalize_frame(delta, cmd)
		return
		
	if _try_handle_wall_run(delta, cmd):
		_finalize_frame(delta, cmd)
		return
		
	if _try_handle_ground_movement(delta, cmd):
		_finalize_frame(delta, cmd)
		return
	
	# 4. Fallback (Air Movement)
	_handle_air_movement(delta, cmd)
	
	# 5. Final Integration
	_finalize_frame(delta, cmd)

func _finalize_frame(delta: float, cmd: UserCommand) -> void:
	_was_on_floor_last_frame = is_on_floor()
	move_and_slide()
	_check_landing_effects()
	
	# Emit continuous signals (Tooling)
	physics_frame_done.emit(self, Vector2(cmd.move_input.length(), cmd.look_input.x))
	
	var h_speed = Vector3(velocity.x, 0, velocity.z).length()
	step_check.emit(delta, h_speed, is_on_floor())

# --- PIPELINE STAGE 1: DATA GATHERING ---
func _build_command(_delta: float) -> UserCommand:
	var move_input = _get_input_vector("left", "right", "up", "down")
	var look_input = _get_input_vector("look_left", "look_right", "look_up", "look_down")
	
	# Capture Look Angle
	var pitch = 0.0
	if camera_controller:
		pitch = camera_controller.rotation.x
	var look_angle = Vector2(rotation.y, pitch)
	
	# Calculate Wish Dir
	var wish_dir = (transform.basis * Vector3(move_input.x, 0, move_input.y)).normalized()
	
	# Jump Logic
	var jump_pressed = _is_action_just_pressed("jump")
	var jump_held = _is_action_pressed("jump")
	
	if auto_jump == AutoJumpMode.ALWAYS:
		jump_pressed = true
	elif auto_jump == AutoJumpMode.HOLD and jump_held:
		jump_pressed = true
		
	var crouch_toggled = false # Placeholder
	
	return UserCommand.new(wish_dir, jump_pressed, jump_held, crouch_toggled, move_input, look_input, look_angle)

# --- INPUT HELPER ---
func _get_input_vector(neg_x: String, pos_x: String, neg_y: String, pos_y: String) -> Vector2:
	if input_device_id == -2:
		return Input.get_vector(neg_x, pos_x, neg_y, pos_y)
		
	# Manual construction based on InputMap
	var x = _get_action_strength(pos_x) - _get_action_strength(neg_x)
	var y = _get_action_strength(pos_y) - _get_action_strength(neg_y)
	
	# Debug print for host
	if input_device_id == -1 and (abs(x) > 0 or abs(y) > 0):
		print("Host Input: ", Vector2(x, y))
		
	return Vector2(x, y)

func _get_action_strength(action: String) -> float:
	if input_device_id == -2: return Input.get_action_strength(action)
	
	var strength = 0.0
	for event in InputMap.action_get_events(action):
		if input_device_id == -1: # Keyboard/Mouse
			if event is InputEventKey:
				# Use keycode if physical is 0 (legacy/fallback)
				var code = event.physical_keycode if event.physical_keycode != 0 else event.keycode
				if Input.is_physical_key_pressed(code):
					return 1.0
			elif event is InputEventMouseButton:
				if Input.is_mouse_button_pressed(event.button_index):
					return 1.0
		elif input_device_id >= 0: # Joypad
			if event is InputEventJoypadButton and event.device == -1: # Generic match
				if Input.is_joy_button_pressed(input_device_id, event.button_index):
					return 1.0
			elif event is InputEventJoypadMotion and event.device == -1:
				var axis_val = Input.get_joy_axis(input_device_id, event.axis)
				if abs(axis_val) >= 0.2: # Deadzone
					# Handle direction
					if (event.axis_value < 0 and axis_val < 0) or (event.axis_value > 0 and axis_val > 0):
						strength = maxf(strength, abs(axis_val))
	return strength

func _is_action_pressed(action: String) -> bool:
	return _get_action_strength(action) > 0.5

func _is_action_just_pressed(action: String) -> bool:
	if input_device_id == -2: return Input.is_action_just_pressed(action)
	
	# Just Pressed is hard to poll manually without state history.
	# For now, we fallback to pressed check or implement a state tracker.
	# BUT, Input.is_action_just_pressed DOES work globally.
	# The risk is "cross-talk" (P1 jumping makes P2 jump).
	# For a robust solution, we'd need to track previous state.
	# For this prototype, let's try a simpler filter:
	
	if input_device_id == -1:
		# If any KB key for this action is JustPressed
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				if Input.is_physical_key_pressed(event.physical_keycode) and Input.is_action_just_pressed(action):
					return true 
					# Note: This is imperfect. It returns true if the KEY is down AND the ACTION was just pressed.
					# But since the Action is driven by the Key, it works.
					# Issue: If Joypad triggered the Action, this might return true if Key is held?
					# No, Input.is_action_just_pressed is a frame event.
	
	elif input_device_id >= 0:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				# Use the global check but filter logic?
				# Actually, Input.is_action_just_pressed doesn't expose WHICH device triggered it.
				pass
				
	# Fallback: Just return pressed state for now (Bunnyhopping might be auto-handled)
	# Or rely on the fact that if we separate KB and Joy, distinct actions won't overlap much.
	
	# PROPER FIX: State tracking
	var is_down = _is_action_pressed(action)
	var was_down = _action_state_prev.get(action, false)
	_action_state_prev[action] = is_down
	return is_down and not was_down

var _action_state_prev: Dictionary = {}

# --- PIPELINE STAGE 2: GLOBAL UPDATES ---
func _process_timers(delta: float) -> void:
	if _wall_run_cooldown_timer > 0:
		_wall_run_cooldown_timer = maxf(_wall_run_cooldown_timer - delta, 0.0)
	
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	
	if is_on_floor():
		_coyote_timer = movement_config.coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

func _process_gravity(delta: float) -> void:
	if _current_state == State.MANTLE:
		return 
		
	if _current_state == State.WALL_RUN:
		velocity.y -= movement_config.wall_run_gravity * delta
		return
	
	if not is_on_floor():
		var gravity_vec = SourcePhysics.get_gravity_vector()
		velocity += gravity_vec * delta

# --- PIPELINE STAGE 3: STATE EXECUTION ---

# --- MANTLE STATE ---
class MantleResult:
	var can_mantle: bool
	var target_pos: Vector3
	func _init(can: bool, pos: Vector3 = Vector3.ZERO): can_mantle = can; target_pos = pos

func can_mantle() -> MantleResult:
	if velocity.y > 1.0: return MantleResult.new(false)
	
	var space_state = get_world_3d().direct_space_state
	var head_origin = head.global_position
	var fwd = -head.global_transform.basis.z
	
	# 1. Chest Ray
	var chest_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.DOWN * 0.5, head_origin + Vector3.DOWN * 0.5 + fwd * 0.8)
	chest_query.exclude = [get_rid()]
	var chest_hit = space_state.intersect_ray(chest_query)
	if not chest_hit: return MantleResult.new(false)
	
	# 2. Head Ray
	var head_query = PhysicsRayQueryParameters3D.create(head_origin + Vector3.UP * 0.2, head_origin + Vector3.UP * 0.2 + fwd * 0.8)
	head_query.exclude = [get_rid()]
	var head_hit = space_state.intersect_ray(head_query)
	if head_hit: return MantleResult.new(false)
	
	# 3. Downward Ray
	var wall_norm = chest_hit.normal
	if wall_norm.y > 0.5: return MantleResult.new(false) # Slope
	
	var search_origin = chest_hit.position - (wall_norm * 0.3) + Vector3.UP * 1.0
	var down_query = PhysicsRayQueryParameters3D.create(search_origin, search_origin + Vector3.DOWN * 1.5)
	down_query.exclude = [get_rid()]
	var top_hit = space_state.intersect_ray(down_query)
	
	if top_hit:
		if top_hit.position.y - global_position.y > 2.5: return MantleResult.new(false)
		return MantleResult.new(true, top_hit.position)
		
	return MantleResult.new(false)

func _try_handle_mantle(delta: float, cmd: UserCommand) -> bool:
	# Check for Entry
	if _current_state != State.MANTLE:
		if not is_on_floor() and cmd.jump_held and _current_state != State.WALL_RUN:
			var result = can_mantle()
			if result.can_mantle:
				_transition_to(State.MANTLE)
				_mantle_target_pos = result.target_pos
				_mantle_timer = 0.0
	
	# Execution
	if _current_state == State.MANTLE:
		_execute_mantle(delta)
		return true
		
	return false

func _execute_mantle(delta: float) -> void:
	_mantle_timer += delta
	if _mantle_timer > movement_config.mantle_duration_limit:
		_transition_to(State.AIR)
		return
		
	var to_target = _mantle_target_pos - global_position
	var horizontal_dist = Vector2(to_target.x, to_target.z).length()
	
	if to_target.y > 0.1:
		velocity.y = to_target.y * movement_config.mantle_speed
		velocity.x *= 0.9
		velocity.z *= 0.9
	else:
		velocity.y = 0.5
		var fwd = -transform.basis.z
		velocity.x = fwd.x * movement_config.mantle_forward_boost
		velocity.z = fwd.z * movement_config.mantle_forward_boost
		
	if to_target.y <= 0.2 and horizontal_dist < 0.6:
		global_position.y = _mantle_target_pos.y + 0.1
		velocity.y = 0
		_transition_to(State.GROUND)

# --- WALL RUN STATE ---
class WallRunResult:
	var can_wall_run: bool
	var normal: Vector3
	var side: int
	func _init(can: bool, n: Vector3 = Vector3.ZERO, s: int = 0): can_wall_run = can; normal = n; side = s

func can_enter_wall_run(cmd: UserCommand) -> WallRunResult:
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
	var holding_forward = cmd.move_input.y < -0.1
	
	if not moving_fast or not holding_forward: return WallRunResult.new(false)
	
	return WallRunResult.new(true, wall_normal, side)

func _check_wall_run_sustain(cmd: UserCommand) -> bool:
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

func _try_handle_wall_run(delta: float, cmd: UserCommand) -> bool:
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
		
		# Wall Jump
		if cmd.jump_pressed:
			_perform_wall_jump(_wall_run_normal)
			_transition_to(State.AIR)
			return true
			
		_execute_wall_run(delta, cmd)
		return true
		
	return false

func _execute_wall_run(delta: float, cmd: UserCommand) -> void:
	var wall_tangent = _wall_run_normal.cross(Vector3.UP).normalized()
	var player_fwd = -head.global_transform.basis.z
	if wall_tangent.dot(player_fwd) < 0: wall_tangent = -wall_tangent
	
	# Stick to wall
	velocity -= _wall_run_normal * 10.0 * delta
	
	# Climb/Descend
	if cmd.jump_held:
		velocity.y = movement_config.wall_climb_speed
	
	# Accelerate
	velocity = SourcePhysics.accelerate(velocity, wall_tangent, movement_config.wall_run_speed, movement_config.ground_acceleration, delta)

# --- GROUND MOVEMENT ---
func _try_handle_ground_movement(delta: float, cmd: UserCommand) -> bool:
	if is_on_floor():
		if _current_state != State.GROUND:
			_transition_to(State.GROUND)
			
		# Check Jump
		if cmd.jump_pressed or _jump_buffer_timer > 0:
			_perform_jump()
			_transition_to(State.AIR)
			_handle_air_movement(delta, cmd)
			return true
			
		# Execute Ground Physics
		velocity = SourcePhysics.apply_friction(velocity, movement_config.stop_speed, movement_config.ground_friction, delta)
		velocity = SourcePhysics.accelerate(velocity, cmd.wish_dir, movement_config.ground_speed, movement_config.ground_acceleration, delta)
		return true
		
	return false

# --- AIR MOVEMENT ---
func _handle_air_movement(delta: float, cmd: UserCommand) -> void:
	if _current_state != State.AIR:
		_transition_to(State.AIR)
		
	# Coyote Jump
	if _coyote_timer > 0 and (cmd.jump_pressed or _jump_buffer_timer > 0):
		_perform_jump()
	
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
	
	# Wall jump uses standard jump sound?
	# Handled via jumped signal or physics_event
	jumped.emit(global_position)

func _check_landing_effects() -> void:
	if is_on_floor() and not _was_on_floor_last_frame:
		landed.emit(velocity)
		physics_event.emit("landed", {"velocity": velocity})

func _setup_raycasts() -> void:
	ray_left.enabled = true
	ray_right.enabled = true
	ray_left.target_position = Vector3(-1.0, 0, 0)
	ray_right.target_position = Vector3(1.0, 0, 0)
