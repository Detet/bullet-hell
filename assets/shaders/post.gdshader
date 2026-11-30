shader_type canvas_item;
// Screen-wide mood: gentle color grade + vignette.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.45;
uniform float saturation = 1.08;
uniform vec3 shadow_tint = vec3(0.02, 0.05, 0.08);
uniform vec3 highlight_tint = vec3(1.04, 1.0, 0.92);

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = c * mix(vec3(1.0), highlight_tint, smoothstep(0.3, 1.0, l)) + shadow_tint * (1.0 - l);
	vec2 d = SCREEN_UV - 0.5;
	float v = 1.0 - dot(d, d) * vignette * 2.2;
	COLOR = vec4(c * clamp(v, 0.0, 1.0), 1.0);
}
