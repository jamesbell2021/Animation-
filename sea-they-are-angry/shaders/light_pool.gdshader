shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Where the harbour light falls (HordeLight). The light itself lights the street; this is
// what hangs in it: a hot middle, the rings the lens is cut in, lying faintly across the
// stones and swimming a little, and a soft lip, so its edge can be seen and steered.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 color : source_color = vec3(1.0, 0.86, 0.6);
uniform float level = 1.0;

varying float from_above;

void vertex() {
	from_above = smoothstep(0.35, 0.65, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float slow = texture(noise, p * 0.30 + TIME * vec2(0.031, -0.023)).r - 0.5;
	float quick = texture(noise, p * 0.85 + TIME * vec2(-0.09, 0.11)).r;
	float r = length(p) + slow * 0.05;
	float inside = 1.0 - smoothstep(0.78, 0.93, r);
	float core = exp(-r * r * 3.4);
	float rings = pow(0.5 + 0.5 * cos(r * 41.0), 3.0) * smoothstep(0.12, 0.45, r);
	float lip = smoothstep(0.70, 0.86, r) * (1.0 - smoothstep(0.86, 0.97, r));
	float k = inside * (0.06 + 0.30 * core + 0.085 * rings * (0.5 + quick)) + lip * 0.17 * (0.6 + 0.8 * quick);
	ALBEDO = color * k * level * mix(0.25, 1.0, from_above);
}
