shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The water wound round where a great arm means to come down (sea_arm.gd): foam drawn in
// towards the middle, and a torn lip as wide as the blow. A flat card, a metre from middle
// to edge.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.62, 0.95, 0.9);
// How much there is of it (0 to 1), and how far it has turned (radians).
uniform float much = 0.0;
uniform float turned = 0.0;

// It's a mark for whoever's looking down on it: from the deck there's less of it.
varying float from_above;

void vertex() {
	from_above = smoothstep(0.28, 0.62, INV_VIEW_MATRIX[2].y);
}

vec2 turn(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float l = length(p);
	if (l > 1.0) {
		discard;
	}
	// The nearer the middle the further round it's been dragged, so it's drawn out in arms.
	float in_ = 1.0 - l;
	float a = texture(noise, turn(p, turned + 5.5 * in_) * 0.36).r;
	float b = texture(noise, turn(p, turned * 1.5 + 4.0 * in_) * 0.8 + 0.37).r;
	float foam = a * 0.62 + b * 0.38;
	float arms = smoothstep(0.48, 0.66, foam) * smoothstep(0.06, 0.4, l) * (1.0 - smoothstep(0.8, 0.96, l));
	float front = 0.9 + (texture(noise, turn(p, turned) / max(l, 0.001) * 0.19).r - 0.5) * 0.12;
	float lip = smoothstep(front - 0.15, front, l) * (1.0 - smoothstep(front, front + 0.06, l)) * (0.55 + 0.6 * foam);
	ALBEDO = tint * (0.75 + 0.7 * lip);
	ALPHA = clamp(much * (lip + arms * 0.62 + 0.12), 0.0, 0.95) * mix(0.3, 1.0, from_above);
}
