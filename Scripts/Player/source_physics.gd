class_name SourcePhysics
extends RefCounted

## Static library for Quake/Source-style movement physics.
## Handles acceleration, friction, and gravity applications.

## Projects velocity onto wish_dir and applies acceleration up to wish_speed.
## This allows strafe-jumping by adding speed only when the projection is below the limit.
static func accelerate(current_velocity: Vector3, wish_dir: Vector3, wish_speed: float, accel: float, delta: float) -> Vector3:
	# Project current velocity onto the wish direction
	var current_speed := current_velocity.dot(wish_dir)
	
	# How much speed can we add?
	var add_speed := wish_speed - current_speed
	
	# If we're already going faster than wish_speed in this direction, don't add more
	if add_speed <= 0:
		return current_velocity
	
	# Calculate acceleration step
	# Quake uses accel * wish_speed * delta
	var accel_speed := accel * wish_speed * delta
	
	# Cap the acceleration so we don't overshoot the limit
	if accel_speed > add_speed:
		accel_speed = add_speed
	
	# Apply the change
	return current_velocity + (wish_dir * accel_speed)

## Applies ground friction to horizontal velocity component.
## Reduces speed based on friction value and stop_speed threshold.
static func apply_friction(current_velocity: Vector3, stop_speed: float, friction: float, delta: float) -> Vector3:
	var velocity_horizontal := Vector3(current_velocity.x, 0, current_velocity.z)
	var speed := velocity_horizontal.length()
	
	# If moving very slowly, just stop (prevents jitter)
	if speed < 0.1:
		return Vector3(0, current_velocity.y, 0)
	
	# Control speed is the max of actual speed and stop_speed
	# This ensures friction is applied even at low speeds (Quake behavior)
	var control := maxf(speed, stop_speed)
	var drop := control * friction * delta
	
	# Calculate new scaled speed
	var new_speed := maxf(speed - drop, 0.0)
	
	if speed > 0:
		new_speed /= speed
	
	# Apply to horizontal components only, preserve vertical
	return Vector3(
		current_velocity.x * new_speed,
		current_velocity.y,
		current_velocity.z * new_speed
	)

## Applies a soft speed limit to the horizontal velocity.
## If speed > limit, applies drag to bring it down.
static func apply_soft_cap(current_velocity: Vector3, limit: float, drag: float, delta: float) -> Vector3:
	var velocity_horizontal := Vector3(current_velocity.x, 0, current_velocity.z)
	var speed := velocity_horizontal.length()
	
	if speed <= limit:
		return current_velocity
	
	# Move speed towards limit
	var new_speed := move_toward(speed, limit, drag * delta)
	var scale := new_speed / speed
	
	return Vector3(
		current_velocity.x * scale,
		current_velocity.y,
		current_velocity.z * scale
	)

## Returns the global gravity vector from project settings.
static func get_gravity_vector() -> Vector3:
	return Vector3.DOWN * ProjectSettings.get_setting("physics/3d/default_gravity")
