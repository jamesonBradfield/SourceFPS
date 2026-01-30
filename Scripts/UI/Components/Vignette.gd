extends ColorRect
class_name Vignette

## Dynamic vignette effect.
## Darkens edges of the screen to reduce motion sickness.

@export var intensity: float = 0.4
@export var smoothness: float = 0.5
@export var vignette_color: Color = Color.BLACK

func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://Scripts/UI/Components/vignette.gdshader")
	
func _process(_delta: float) -> void:
	if material:
		material.set_shader_parameter("intensity", intensity)
		material.set_shader_parameter("smoothness", smoothness)
		material.set_shader_parameter("color", vignette_color)
