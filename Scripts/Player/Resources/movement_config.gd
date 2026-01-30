extends Resource
class_name MovementConfig

## Reusable physics configuration for FPS movement.
## Swap between presets (e.g., "Quake", "Titanfall", "Casual") at runtime or in editor.

@export_group("Ground Movement")
@export var ground_speed: float = 6.0
@export var ground_acceleration: float = 40.0
@export var ground_friction: float = 6.0
@export var stop_speed: float = 0.5

@export_group("Air Movement")
@export var jump_impulse: float = 4.5
@export var air_acceleration: float = 500.0
@export var air_speed_limit: float = 2.0
@export var bhop_buffer_time: float = 0.1
@export var coyote_time: float = 0.15

@export_group("Speed Caps")
## Soft limit for speed. Exceeding this triggers drag.
@export var soft_speed_limit: float = 12.0
## Drag applied when exceeding soft limit (units/sec).
@export var soft_speed_drag: float = 2.0


@export_group("Wall Run")
@export var wall_run_speed: float = 12.0
@export var wall_run_gravity: float = 4.0
@export var wall_jump_force: float = 8.0
@export var wall_climb_speed: float = 4.0
@export var min_wall_height: float = 1.5

@export_group("Mantle / Ledge Assist")
@export var mantle_speed: float = 15.0
@export var mantle_forward_boost: float = 5.0
@export var mantle_duration_limit: float = 0.5

@export_group("BPM Tuning")
## Set > 0 to auto-calculate jump_impulse for perfect beat syncing.
## Formula: jump_impulse = (gravity * time_per_beat) / 2.0
@export var target_bpm: float = 0.0:
	set(v):
		target_bpm = v
		if target_bpm > 0:
			_update_jump_impulse()

func _update_jump_impulse() -> void:
	# Use default gravity if not overridden by project settings
	var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	if gravity == null: gravity = 9.8
	
	var time_per_beat = 60.0 / target_bpm
	# Airborne for 1 beat implies time_up + time_down = time_per_beat
	# time_up = time_per_beat / 2
	# v = g * t => jump_force = gravity * (time_per_beat / 2)
	jump_impulse = (gravity * time_per_beat) / 2.0
