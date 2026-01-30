extends Node
class_name PlayerAudioManager

## Manages player audio playback using a polyphonic pool.
## Supports pitch variation and dynamic pitch scaling for bhops.

const POOL_SIZE: int = 8

@export var config: PlayerAudioConfig

var _audio_pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _step_accumulator: float = 0.0


func _ready() -> void:
	_create_audio_pool()


func _create_audio_pool() -> void:
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		if config:
			player.volume_db = config.volume_db
		player.max_polyphony = 1
		add_child(player)
		_audio_pool.append(player)


## Play a sound from the pool with optional pitch
func play_sound(stream: AudioStream, pitch_scale: float = 1.0) -> void:
	if not stream:
		return
	
	var player := _audio_pool[_pool_index]
	_pool_index = (_pool_index + 1) % _audio_pool.size()
	
	player.stream = stream
	var random_variation := randf_range(0.9, 1.1)
	player.pitch_scale = pitch_scale * random_variation
	player.play()


## Update step accumulator and play footstep if threshold reached
func update_footsteps(delta: float, horizontal_speed: float, is_on_floor: bool) -> void:
	if not config:
		return
	
	if not is_on_floor or horizontal_speed < 0.1:
		_step_accumulator = 0.0
		return
	
	_step_accumulator += horizontal_speed * delta
	
	if _step_accumulator >= config.step_distance:
		_step_accumulator = 0.0
		var pitch := config.footstep_pitch_base + randf_range(-config.footstep_pitch_variance, config.footstep_pitch_variance)
		play_sound(config.footstep, pitch)


## Play jump sound
func play_jump() -> void:
	if config and config.jump:
		play_sound(config.jump, 1.0)


## Play land sound
func play_land() -> void:
	if config and config.land:
		play_sound(config.land, 1.0)


## Play bhop success sound with speed-based pitch
func play_bhop(speed: float, ground_speed: float) -> void:
	if not config or not config.bhop_success:
		return
	
	var pitch := 1.0 + (speed - ground_speed) * config.bhop_pitch_scale
	play_sound(config.bhop_success, pitch)
