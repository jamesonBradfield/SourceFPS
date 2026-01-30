shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.4;
uniform float smoothness : hint_range(0.0, 1.0) = 0.5;
uniform vec4 color : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
	vec2 uv = UV - 0.5;
	float len = length(uv);
	float vignette = smoothstep(0.5 - smoothness, 0.5 + smoothness, len);
	// Output the vignette color with alpha based on intensity
	COLOR = vec4(color.rgb, vignette * intensity);
}
