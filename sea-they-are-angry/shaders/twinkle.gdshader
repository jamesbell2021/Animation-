shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A light catching on something that can be picked up: a pin-prick, and every couple of
// seconds a flash with four thin rays that turns a little as it goes. Always faces the
// camera, and keeps to its own time wherever it lies.

uniform vec3 color : source_color = vec3(1.0, 0.9, 0.7);

varying float flash;
varying float turn;

void vertex() {
	float own = fract(NODE_POSITION_WORLD.x * 0.731 + NODE_POSITION_WORLD.z * 0.417);
	float t = fract(TIME * 0.42 + own);
	float off = (t - 0.5) / 0.055;
	flash = exp(-off * off);
	turn = (t - 0.5) * 3.0 + own;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float l = length(p);
	vec2 a = abs(p);
	float ray = max(exp(-a.y * 42.0) * pow(max(0.0, 1.0 - a.x), 2.4), exp(-a.x * 42.0) * pow(max(0.0, 1.0 - a.y), 2.4));
	float pin = exp(-l * l * 420.0);
	ALBEDO = color * (pin * (0.35 + 1.6 * flash) + ray * 1.25 * flash) * step(l, 1.0);
}
