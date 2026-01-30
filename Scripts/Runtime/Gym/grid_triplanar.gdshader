shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// World-Aligned Grid Shader
// Uses Triplanar mapping to ensure grid is always distinct regardless of object scale.

uniform vec4 grid_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform vec4 base_color : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform float grid_scale : hint_range(0.1, 10.0) = 1.0;
uniform float line_thickness : hint_range(0.01, 0.5) = 0.05;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec3 pos, float scale) {
	vec3 wrapped = abs(pos * scale);
	vec3 local = fract(wrapped);
	
	// Anti-aliased lines
	vec3 fw = fwidth(pos * scale);
	vec3 lines = smoothstep(vec3(0.5) - line_thickness * fw, vec3(0.5) + line_thickness * fw, abs(local - 0.5));
	
	// Combine axes
	return 1.0 - min(min(lines.x, lines.y), lines.z);
}

void fragment() {
	float g = grid(world_pos, grid_scale);
	ALBEDO = mix(base_color.rgb, grid_color.rgb, g);
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
}
