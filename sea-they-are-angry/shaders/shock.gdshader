shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A shock running out over the ground (HordeFx.ring): a thin bright lip, broken up as it
// goes, with its light trailing in behind it. A flat card, a metre from middle to edge.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
// How far through its life (0 to 1).
instance uniform float age = 0.0;
instance uniform float seed = 0.0;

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
	float front = 0.90 + rag * 0.17 * (0.35 + age);
	float lip = smoothstep(front - 0.13, front, l) * (1.0 - smoothstep(front, front + 0.05, l));
	lip *= mix(1.0, smoothstep(0.30, 0.62, gap), 0.35 + 0.6 * age);
	float skirt = pow(clamp(l / front, 0.0, 1.0), 4.0) * (1.0 - smoothstep(front - 0.05, front, l));
	float left = (1.0 - age) * (1.0 - age);
	ALBEDO = tint.rgb * tint.a * left * (lip * 0.85 + skirt * 0.22);
}
