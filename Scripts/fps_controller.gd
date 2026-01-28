extends CharacterBody3D

@export_group("Movement Stats")
@export var max_velocity: float = 6.0       
@export var ground_accel: float = 40.0      
@export var friction: float = 6.0           

@export_group("Air Stats")
@export var jump_velocity: float = 4.5
@export var air_accel: float = 100.0        
@export var air_cap: float = 0.85           

@export_group("Camera")
@export var mouse_sensitivity: float = 0.002

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
var wish_dir: Vector3
var camera_pitch: float = 0.0

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_pitch = clamp(camera_pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-89), deg_to_rad(89))
		head.rotation.x = camera_pitch

func _process(_delta: float) -> void:
	var input_dir = Input.get_vector("left", "right", "up", "down")
	wish_dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	# --- ADDED DEBUG CALL HERE ---
	_debug_draw()

func _physics_process(delta: float) -> void:
	# 1. Handle State
	if is_on_floor():
		apply_friction(delta)
		apply_gravity(delta)
		
		if Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
		else:
			accelerate(wish_dir, max_velocity, ground_accel, delta)
			
	else:
		apply_gravity(delta)
		accelerate(wish_dir, air_cap, air_accel, delta)

	move_and_slide()

# --- THE PHYSICS ENGINE ---

func apply_gravity(delta: float):
	velocity += get_gravity() * delta

func apply_friction(delta: float):
	var speed = velocity.length()
	if speed < 0.1:
		velocity = Vector3.ZERO
		return
		
	var drop = speed * friction * delta
	var new_speed = max(speed - drop, 0)
	
	if speed > 0:
		velocity *= new_speed / speed

func accelerate(direction: Vector3, max_v: float, accel: float, delta: float):
	var current_speed = velocity.dot(direction)
	var add_speed = max_v - current_speed
	
	if add_speed <= 0:
		return 
	
	var accel_speed = accel * delta * max_v
	var actual_accel = min(add_speed, accel_speed)
	
	velocity += direction * actual_accel


func _debug_draw():
	# --- CALCULATIONS ---
	
	# 1. Horizontal Velocity (Flattened)
	# We manually construct a vector using only X and Z
	var flat_vel = Vector3(velocity.x, 0, velocity.z)
	var speed_h = flat_vel.length()
	
	# 2. Horizontal Wish Dir (Flattened)
	# Even if you look up/down, this forces the arrow to stay on the ground
	var flat_wish = Vector3(wish_dir.x, 0, wish_dir.z).normalized()
	
	# 3. Strafe Efficiency
	var strafe_dot = 0.0
	if speed_h > 0.1 and flat_wish.length() > 0.1:
		strafe_dot = (flat_vel.normalized()).dot(flat_wish)

	# --- 2D HUD OVERLAY (DebugDraw2D) ---
	
	DebugDraw2D.set_text("Speed (Horizontal)", speed_h)
	var current_limit = max_velocity if is_on_floor() else air_cap
	DebugDraw2D.set_text("Current Limit", current_limit)
	
	if not is_on_floor() and speed_h > 1.0:
		DebugDraw2D.set_text("Strafe Angle (Dot)", strafe_dot)
		if abs(strafe_dot) < 0.2:
			DebugDraw2D.set_text("Strafe Status", "PERFECT", 0, Color.GOLD)
		elif abs(strafe_dot) < 0.5:
			DebugDraw2D.set_text("Strafe Status", "Good", 0, Color.GREEN)
		else:
			DebugDraw2D.set_text("Strafe Status", "Bad Angle", 0, Color.RED)
	else:
		DebugDraw2D.set_text("Strafe Status", "Grounded/Idle")

	# --- 3D WORLD VIZ (DebugDraw3D) ---
	
	# Draw slightly below the camera or at feet to keep view clean?
	# Let's draw at the feet (global_position)
	
	# GREEN ARROW: Flattened Velocity
	if speed_h > 0.1:
		DebugDraw3D.draw_arrow(global_position, global_position + flat_vel, Color.GREEN, 0.1)
	
	# RED ARROW: Flattened Wish Direction
	if flat_wish.length() > 0.1:
		# Multiplied by 3.0 so it's long enough to see against the green arrow
		DebugDraw3D.draw_arrow(global_position, global_position + (flat_wish * 3.0), Color.RED, 0.1)
