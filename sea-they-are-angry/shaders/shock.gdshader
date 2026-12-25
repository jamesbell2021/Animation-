shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A shock running out over the ground (HordeFx.ring): a thin bright lip, broken up as it
// goes, with its light trailing in behind it. A flat card, a metre from middle to edge.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
// How far through its life (0 to 1).
instance uniform float age = 0.0;
instance uniform float seed = 0.0;

// It's a mark for whoever's looking down on it: from the ground it's hardly there.
varying float from_above;

void vertex() {
	from_above = smoothstep(0.42, 0.68, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float l = length(p);
	if (l > 1.0) {
		discard;
	}
	// Ragged round its edge and patchy along it.
	vec2 way = p / max(l, 0.001);
	float rag = texture(noise, way * 0.19 + seed).r - 0.5;
	float gap = texture(noise, way * 0.41 + seed * 1.7 + vec2(0.0, age * 0.12)).r;
	float front = 0.88 + rag * 0.26 * (0.5 + age);
	float lip = smoothstep(front - 0.16, front, l) * (1.0 - smoothstep(front, front + 0.07, l));
	// (In pieces from the start: whole, a few at once look like hoops.)
	lip *= mix(1.0, smoothstep(0.34, 0.66, gap), 0.75 + 0.25 * age);
	float skirt = pow(clamp(l / front, 0.0, 1.0), 4.0) * (1.0 - smoothstep(front - 0.05, front, l));
	float left = (1.0 - age) * (1.0 - age);
	ALBEDO = tint.rgb * tint.a * left * (lip * 0.55 + skirt * 0.26) * mix(0.18, 1.0, from_above);
}
