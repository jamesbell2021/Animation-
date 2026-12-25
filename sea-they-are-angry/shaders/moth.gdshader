shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// A moth in a lamp's light (Ambience's _swarm_of_moths): two pairs of wings that beat, a
// furred body, turning as it goes round. A square card for each, facing whoever looks.

uniform vec3 pale : source_color = vec3(0.84, 0.72, 0.53);
uniform vec3 dark : source_color = vec3(0.42, 0.30, 0.18);

varying float beat;

float of(float n) {
	return fract(sin(n * 91.345) * 47453.545);
}

void vertex() {
	float who = float(INSTANCE_ID) + 1.0;
	float a = of(who) * TAU + sin(TIME * (1.7 + of(who + 7.0) * 1.6) + who * 3.0) * 1.3;
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = vec3(cos(a) * VERTEX.x - sin(a) * VERTEX.y, sin(a) * VERTEX.x + cos(a) * VERTEX.y, 0.0) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	beat = abs(sin(TIME * (34.0 + 14.0 * of(who + 3.0)) + who));
}

float leaf(vec2 p, vec2 at, vec2 size, float turn) {
	p -= at;
	p = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x) / size;
	return 1.0 - smoothstep(0.72, 1.0, length(p));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// As the wings come up they're seen edge on.
	vec2 w = vec2(abs(p.x) / mix(0.38, 1.0, beat), p.y);
	float fore = leaf(w, vec2(0.47, -0.22), vec2(0.50, 0.27), -0.42);
	float hind = leaf(w, vec2(0.33, 0.26), vec2(0.34, 0.27), 0.55);
	float body = leaf(p, vec2(0.0, 0.02), vec2(0.10, 0.44), 0.0);
	float wing = max(fore, hind * 0.92);
	vec3 c = pale * mix(1.0, 0.68, smoothstep(0.62, 0.92, length(w)));
	c = mix(c, dark, body * 0.8 + 0.35 * fore * smoothstep(0.10, 0.0, abs(length(w - vec2(0.1, -0.1)) - 0.52)));
	ALBEDO = c * COLOR.rgb;
	ALPHA = max(wing * 0.86, body) * COLOR.a;
}
