shader_type spatial;
render_mode specular_disabled;
// One ground for the whole map. The arena floor fades into the darker forest
// floor over a ragged edge, and two noise scales break up texture tiling.
uniform sampler2D ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D floor_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 arena_size;
uniform vec3 ground_tint = vec3(0.62, 0.66, 0.6);
uniform vec3 floor_tint = vec3(0.72, 0.72, 0.68);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float big = texture(noise_tex, p / 40.0).r;
	float mid = texture(noise_tex, p / 11.0 + vec2(0.37, 0.61)).r;
	// metres inside the arena edge (negative outside)
	float edge = min(min(p.x, p.y), min(arena_size.x - p.x, arena_size.y - p.y));
	float k = smoothstep(-3.0, 5.0, -edge + (big - 0.5) * 8.0);
	vec3 g = mix(texture(ground_tex, p / 8.0).rgb, texture(ground_tex, p / 21.0 + 0.5).rgb, 0.45) * ground_tint;
	vec3 f = mix(texture(floor_tex, p / 8.0).rgb, texture(floor_tex, p / 19.0 + 0.3).rgb, 0.45) * floor_tint;
	vec3 col = mix(g, f, k);
	col *= mix(0.72, 1.18, big) * mix(0.9, 1.06, mid);
	// damp moss patches and dry earth patches
	col = mix(col, col * vec3(0.78, 1.02, 0.84), smoothstep(0.58, 0.78, mid) * 0.6);
	col = mix(col, col * vec3(1.12, 0.98, 0.82), smoothstep(0.62, 0.82, 1.0 - mid) * 0.35 * (1.0 - k));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
