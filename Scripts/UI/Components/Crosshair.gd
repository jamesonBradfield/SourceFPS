extends Control
class_name Crosshair

## Simple procedural crosshair for aiming reference.
## Reduces motion sickness by providing a static focal point.

@export var line_color: Color = Color.WHITE
@export var crosshair_size: float = 4.0
@export var thickness: float = 2.0
@export var gap: float = 2.0
@export var dot_enabled: bool = true

func _draw() -> void:
	var center = crosshair_size / 2.0
	var offset = Vector2(center, center)
	
	# Draw Dot
	if dot_enabled:
		draw_circle(Vector2.ZERO, thickness / 2.0, line_color)
	
	# Draw Lines (Cross)
	# Left
	draw_line(Vector2(-crosshair_size - gap, 0), Vector2(-gap, 0), line_color, thickness)
	# Right
	draw_line(Vector2(gap, 0), Vector2(crosshair_size + gap, 0), line_color, thickness)
	# Up
	draw_line(Vector2(0, -crosshair_size - gap), Vector2(0, -gap), line_color, thickness)
	# Down
	draw_line(Vector2(0, gap), Vector2(0, crosshair_size + gap), line_color, thickness)

func _process(_delta: float) -> void:
	queue_redraw()
