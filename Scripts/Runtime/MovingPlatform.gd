extends AnimatableBody3D

@export var distance: float = 4.0
@export var speed: float = 2.0
@export var axis: Vector3 = Vector3.RIGHT

var _start_pos: Vector3
var _time: float = 0.0

func _ready() -> void:
	_start_pos = position

func _physics_process(delta: float) -> void:
	_time += delta * speed
	var offset = sin(_time) * distance
	position = _start_pos + axis * offset
