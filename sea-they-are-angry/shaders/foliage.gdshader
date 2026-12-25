shader_type spatial;
// What grows or hangs as part of a bigger mesh: garden plants, sea thrift, washing on a
// line, a flag. The vertex colour's alpha says how much each point gives, in metres of
// stem or cloth from where it's held (0 stays put); the wind is wind.gdshaderinc's.
render_mode cull_back;

// 0 a plant; 1 cloth pegged by its top edge; 2 a flag held by its hoist.
uniform int hung = 0;
uniform float sway = 1.0;
uniform float rough = 0.95;

#include "res://shaders/wind.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float give = COLOR.a;
	float gust = wind_gust(w.xz) * sway;
	float st = clamp(storm, 0.0, 1.2);
	vec3 move = vec3(0.0);
	if (hung == 0) {
		vec2 push = wind_push(w.xz, gust) * sway * give * 0.75;
		// Leaves flutter on their own stalks.
		float f = sin(wind_t * 8.0 + w.x * 23.0 + w.z * 19.0 + w.y * 31.0) * (0.015 + 0.05 * gust + 0.05 * st);
		move = vec3(push.x, f * give - length(push) * 0.25, push.y);
	} else if (hung == 1) {
		// It blows out from the line, a wave running down it to the hem.
		float out_ = clamp(0.10 + 0.55 * gust + 0.75 * st, 0.0, 1.15) * sway;
		float ripple = sin(wind_t * (4.0 + 2.0 * st) - give * 7.0 + (w.x + w.z) * 2.2) * (0.05 + 0.13 * gust + 0.10 * st) * sway;
		float a = clamp(out_ + ripple, -0.25, 1.35);
		move = vec3(WIND_ALONG.x * sin(a), 1.0 - cos(a), WIND_ALONG.y * sin(a)) * give;
	} else {
		// Along its own length, waves that grow from the hoist to the fly.
		vec3 across = normalize(MODEL_MATRIX[2].xyz);
		float a = wind_t * (7.0 + 4.0 * st) - give * 6.5;
		move = across * (sin(a) * 0.16 + sin(a * 1.7 + w.y * 3.0) * 0.06) * give * (0.55 + 0.6 * gust);
		move.y -= give * give * 0.22 * (1.0 - clamp(0.25 + gust + st, 0.0, 1.0));
	}
	VERTEX += inverse(mat3(MODEL_MATRIX)) * move;
}

void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
