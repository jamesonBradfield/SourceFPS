extends Node
class_name MetricsLogger

## High-performance background logger for physics data.
## Uses a dedicated thread to flush data to disk to avoid stalling the physics loop.

@export var log_file_path: String = "user://physics_log.csv"
@export var buffer_size: int = 300 # Flush approx every 5 seconds (at 60Hz)

var _file: FileAccess
var _buffer: Array[PackedStringArray] = []
var _worker_thread: Thread
var _semaphore: Semaphore = Semaphore.new()
var _exit_thread: bool = false
var _mutex: Mutex = Mutex.new()
var _is_logging: bool = false

func _ready() -> void:
	# Don't start automatically, wait for user command
	pass

func start_logging() -> void:
	if _is_logging: return
	
	print("Starting Physics Logger...")
	_file = FileAccess.open(log_file_path, FileAccess.WRITE)
	if not _file:
		push_error("Failed to open log file: " + log_file_path)
		return
		
	# Write CSV Header
	_file.store_csv_line(PackedStringArray([
		"timestamp_usec",
		"pos_x", "pos_y", "pos_z",
		"vel_x", "vel_y", "vel_z",
		"speed", "speed_h",
		"input_x", "input_y",
		"is_on_floor"
	]))
	
	_is_logging = true
	_exit_thread = false
	
	if not _worker_thread:
		_worker_thread = Thread.new()
		_worker_thread.start(_thread_function)

func stop_logging() -> void:
	if not _is_logging: return
	
	print("Stopping Physics Logger...")
	_is_logging = false
	
	# Flush remaining data
	_mutex.lock()
	_exit_thread = true # Signal thread to finish current loop and exit
	_mutex.unlock()
	
	_semaphore.post() # Wake up thread one last time
	if _worker_thread.is_alive():
		_worker_thread.wait_to_finish()
	
	_worker_thread = null
	
	if _file:
		_file.close()
		_file = null
	
	print("Log saved to: ", ProjectSettings.globalize_path(log_file_path))

## Call this inside _physics_process of your player
func log_frame(player: CharacterBody3D, input_vector: Vector2) -> void:
	if not _is_logging: return
	
	var time = Time.get_ticks_usec()
	var pos = player.global_position
	var vel = player.velocity
	var speed = vel.length()
	var speed_h = Vector3(vel.x, 0, vel.z).length()
	
	var data = PackedStringArray([
		str(time),
		"%.4f" % pos.x, "%.4f" % pos.y, "%.4f" % pos.z,
		"%.4f" % vel.x, "%.4f" % vel.y, "%.4f" % vel.z,
		"%.4f" % speed, "%.4f" % speed_h,
		"%.2f" % input_vector.x, "%.2f" % input_vector.y,
		"1" if player.is_on_floor() else "0"
	])
	
	_mutex.lock()
	_buffer.append(data)
	var should_flush = _buffer.size() >= buffer_size
	_mutex.unlock()
	
	if should_flush:
		_semaphore.post() # Wake up the worker thread to flush

func _thread_function() -> void:
	while true:
		_semaphore.wait() # Wait for signal to flush
		
		_mutex.lock()
		var should_exit = _exit_thread
		var data_to_write = _buffer.duplicate()
		_buffer.clear()
		_mutex.unlock()
		
		if _file:
			for line in data_to_write:
				_file.store_csv_line(line)
			_file.flush() # Ensure data is written to disk
		
		if should_exit:
			break

func _exit_tree() -> void:
	stop_logging()
