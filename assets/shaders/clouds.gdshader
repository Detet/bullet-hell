shader_type canvas_item;
// Soft cloud shadows drifting over the map.
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec2 wind = vec2(0.006, 0.003);
uniform float darkness = 0.16;

void fragment() {
	float n = texture(noise, UV * 2.0 + TIME * wind).r;
	float n2 = texture(noise, UV * 3.3 - TIME * wind * 0.6).r;
	float c = smoothstep(0.45, 0.8, n * 0.65 + n2 * 0.35);
	COLOR = vec4(0.02, 0.04, 0.08, c * darkness);
}
