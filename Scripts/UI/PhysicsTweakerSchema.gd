class_name PhysicsTweakerSchema
extends RefCounted

## Schema definition for the Physics Tweaker UI.
## Centralizes all tunable parameters to make the UI data-driven.

const TARGET_MOVEMENT = "movement"
const TARGET_PLAYER = "player"
const TARGET_CAMERA = "camera"
const TARGET_AUDIO = "audio"
const TARGET_GYM = "gym"

static func get_tabs() -> Dictionary:
	return {
		"Move": _get_movement_tab(),
		"Cam": _get_camera_tab(),
		"Audio": _get_audio_tab(),
		"Gym": _get_gym_tab()
	}

static func _get_movement_tab() -> Dictionary:
	return {
		"Ground": [
			_slider("Speed", "ground_speed", 1, 30, 6, 0.1, TARGET_MOVEMENT, "Max running speed on ground"),
			_slider("Accel", "ground_acceleration", 10, 200, 40, 1, TARGET_MOVEMENT, "How fast you reach max speed"),
			_slider("Friction", "ground_friction", 0, 20, 6, 0.1, TARGET_MOVEMENT, "How fast you stop when releasing keys"),
			_slider("Stop Spd", "stop_speed", 0, 5, 0.5, 0.1, TARGET_MOVEMENT, "Minimum speed threshold for stopping"),
		],
		"Air": [
			_slider("Jump Imp", "jump_impulse", 1, 20, 4.5, 0.1, TARGET_MOVEMENT, "Initial vertical velocity of jump"),
			_slider("Air Accel", "air_acceleration", 10, 2000, 500, 10, TARGET_MOVEMENT, "Turning control in mid-air (strafing)"),
			_slider("Air Lim", "air_speed_limit", 0, 10, 2, 0.1, TARGET_MOVEMENT, "Soft cap for air strafing gain"),
			_slider("Bhop Buf", "bhop_buffer_time", 0, 0.5, 0.1, 0.01, TARGET_MOVEMENT, "Time window to queue jump input before landing"),
			_slider("Coyote", "coyote_time", 0, 0.5, 0.15, 0.01, TARGET_MOVEMENT, "Grace period to jump after falling off ledge"),
			_slider("AutoJump", "auto_jump", 0, 2, 0, 1, TARGET_PLAYER, "Hold space to keep jumping"),
		],
		"Speed Caps": [
			_slider("Soft Lim", "soft_speed_limit", 5, 30, 12, 0.5, TARGET_MOVEMENT, "Soft speed limit (units/sec)"),
			_slider("Soft Drag", "soft_speed_drag", 0, 10, 2, 0.1, TARGET_MOVEMENT, "Drag applied when exceeding soft limit"),
		],
		"Wall Run": [
			_slider("Speed", "wall_run_speed", 5, 40, 12, 0.5, TARGET_MOVEMENT, "Target speed while wall running"),
			_slider("Gravity", "wall_run_gravity", 0, 20, 4, 0.1, TARGET_MOVEMENT, "Gravity pulling you down while on wall"),
			_slider("Climb", "wall_climb_speed", 0, 20, 4, 0.1, TARGET_MOVEMENT, "Vertical speed when holding jump on wall"),
			_slider("Jump F", "wall_jump_force", 0, 20, 8, 0.5, TARGET_MOVEMENT, "Push-off force when jumping from wall"),
			_slider("Min H", "min_wall_height", 0, 5, 1.5, 0.1, TARGET_MOVEMENT, "Minimum height off ground to start wall run"),
		],
		"Mantle": [
			_slider("Speed", "mantle_speed", 1, 30, 15, 0.5, TARGET_MOVEMENT, "Vertical climb speed"),
			_slider("Boost", "mantle_forward_boost", 0, 20, 5, 0.5, TARGET_MOVEMENT, "Forward push after climbing ledge"),
			_slider("Dur Lim", "mantle_duration_limit", 0, 2, 0.5, 0.1, TARGET_MOVEMENT, "Max time allowed in mantle state"),
		],
		"BPM Sync": [
			_slider("BPM (0=Off)", "target_bpm", 0, 180, 0, 1, TARGET_MOVEMENT, "Sync jump height to music beat (overrides Jump Imp)"),
		]
	}

static func _get_camera_tab() -> Dictionary:
	return {
		"FOV & Effects": [
			_slider("Base FOV", "base_fov", 60, 120, 75, 1, TARGET_CAMERA, "Field of view at rest"),
			_slider("Max FOV", "max_fov", 80, 160, 120, 1, TARGET_CAMERA, "Field of view at high speed"),
			_slider("Interp", "fov_interp_speed", 1, 20, 5, 0.5, TARGET_CAMERA, "How fast FOV changes"),
			_slider("Wall Roll", "wall_run_roll", 0, 45, 15, 1, TARGET_CAMERA, "Camera tilt angle while wall running"),
			_slider("Wall FOV", "wall_run_fov_bonus", 0, 30, 10, 1, TARGET_CAMERA, "Extra FOV added during wall run"),
			_check("Crosshair", "crosshair_enabled", true, TARGET_CAMERA, "Show/hide center crosshair"),
			_check("Vignette", "vignette_enabled", true, TARGET_CAMERA, "Darken edges to reduce motion sickness"),
		],
		"Input": [
			_slider("Mouse Sens", "look_sensitivity", 0.0001, 0.01, 0.002, 0.0001, TARGET_CAMERA, "Mouse look sensitivity"),
			_slider("Pad Sens", "controller_look_sensitivity", 0.1, 10, 2.0, 0.1, TARGET_CAMERA, "Gamepad stick sensitivity"),
		]
	}

static func _get_audio_tab() -> Dictionary:
	return {
		"Global": [
			_slider("Volume DB", "volume_db", -40, 0, -10, 1, TARGET_AUDIO, "Master volume for player SFX"),
		],
		"Footsteps": [
			_slider("Step Dist", "step_distance", 0.5, 5.0, 2.5, 0.1, TARGET_AUDIO, "Distance traveled between footstep sounds"),
			_slider("Pitch", "footstep_pitch_base", 0.5, 2.0, 1.0, 0.05, TARGET_AUDIO, "Base pitch of footsteps"),
			_slider("Variance", "footstep_pitch_variance", 0.0, 0.5, 0.2, 0.01, TARGET_AUDIO, "Random pitch variation amount"),
		],
		"Bhop Feedback": [
			_slider("Pitch Scale", "bhop_pitch_scale", 0.0, 0.2, 0.05, 0.01, TARGET_AUDIO, "Pitch increase per unit of speed gained"),
		]
	}

static func _get_gym_tab() -> Dictionary:
	return {
		"Flat Trainer": [
			_slider("Width", "flat_width", 1, 50, 12, 1, TARGET_GYM, "Runway Width"),
			_slider("Length", "flat_length", 10, 1000, 500, 10, TARGET_GYM, "Runway Length"),
		],
		"Gap Test": [
			_slider("Start Gap", "gap_start", 1, 10, 3, 0.5, TARGET_GYM, "First Jump Distance"),
			_slider("Increment", "gap_increment", 0, 2, 0.5, 0.1, TARGET_GYM, "Added distance per jump"),
			_slider("Plat W", "gap_width", 1, 10, 6, 0.5, TARGET_GYM, "Platform Width"),
			_slider("Plat L", "gap_length", 1, 10, 6, 0.5, TARGET_GYM, "Platform Length"),
		],
		"Wall Gauntlet": [
			_slider("Wall Dist", "wall_run_dist", 5, 20, 12, 0.5, TARGET_GYM, "Distance between walls"),
			_slider("Wall Len", "wall_run_length", 5, 30, 15, 0.5, TARGET_GYM, "Length of wall"),
			_slider("Wall Height", "wall_run_height", 1, 10, 4, 0.5, TARGET_GYM, "Wall vertical offset"),
		],
		"Procedural": [
			_line_edit("Seed (0=Rnd)", "gym_seed", "0", TARGET_GYM, "Random seed"),
			_slider("Diff Min", "proc_diff_min", 0, 1, 0.1, 0.05, TARGET_GYM, "Starting Difficulty"),
			_slider("Diff Max", "proc_diff_max", 0, 1, 0.6, 0.05, TARGET_GYM, "Ending Difficulty"),
			_slider("Scale", "proc_scale", 0.5, 3, 1, 0.1, TARGET_GYM, "Global Scale Multiplier"),
		],
		"Guide Walls": [
			_check("Enabled", "guide_wall_enabled", false, TARGET_GYM, "Show side walls"),
			_slider("Gap", "guide_wall_gap", 1, 20, 8, 1, TARGET_GYM, "Distance from edge"),
			_slider("Height", "guide_wall_height", 5, 50, 20, 1, TARGET_GYM, "Wall Height"),
		]
	}

# --- Helper Builders ---

static func _slider(label: String, prop: String, min_v: float, max_v: float, default: float, step: float, target: String, tooltip: String) -> Dictionary:
	return {
		"type": "slider",
		"label": label,
		"prop": prop,
		"min": min_v,
		"max": max_v,
		"default": default,
		"step": step,
		"target": target,
		"tooltip": tooltip
	}

static func _check(label: String, prop: String, default: bool, target: String, tooltip: String) -> Dictionary:
	return {
		"type": "check",
		"label": label,
		"prop": prop,
		"default": default,
		"target": target,
		"tooltip": tooltip
	}

static func _line_edit(label: String, prop: String, default: String, target: String, tooltip: String) -> Dictionary:
	return {
		"type": "line_edit",
		"label": label,
		"prop": prop,
		"default": default,
		"target": target,
		"tooltip": tooltip
	}
