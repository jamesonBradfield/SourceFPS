extends Resource
class_name PlayerAudioConfig

## Audio configuration for player sound effects.
## Swap between sound packs (e.g., "Metal", "Concrete", "Grass") at runtime.

@export_group("Movement Sounds")
@export var footstep: AudioStream
@export var jump: AudioStream
@export var land: AudioStream
@export var bhop_success: AudioStream

@export_group("Volume & Pitch")
@export var volume_db: float = -10.0
@export var footstep_pitch_base: float = 1.0
@export var footstep_pitch_variance: float = 0.2  ## Random +/- variance
@export var bhop_pitch_scale: float = 0.05  ## Pitch increase per unit of speed above baseline

@export_group("Footstep Timing")
@export var step_distance: float = 2.5  ## Distance traveled between footstep sounds
