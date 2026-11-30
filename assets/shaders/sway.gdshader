shader_type canvas_item;
// Wind sway for trees, grass and flowers. The top of the sprite moves, the
// base stays put. Each instance gets its own phase from its world position.
uniform float strength = 3.0;
uniform float speed = 1.3;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	float top = 1.0 - UV.y;              // 1 at the top, 0 at the base
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + world.x * 0.0015);
	VERTEX.x += sin(TIME * speed + world.x * 0.013 + world.y * 0.007) * strength * top * top * gust;
}
