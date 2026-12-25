shader_type spatial;
// The ring round a keeper's feet, for the view from overhead: in their colour, with a dark
// edge so that it can be seen on anything, and a point on it the way they're aiming. It lies
// over what lies on the ground (slime, a kerb) and under whoever's standing in it.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
// To the middle of its line (m).
uniform float radius = 0.54;
// The arrowhead, towards its own -z: how much of one.
uniform float pointing : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

// How high something can stand on the ground and still have the ring drawn over it (m).
const float LOW = 0.32;

varying vec3 here;
varying flat float ground;

void vertex() {
	here = VERTEX;
	ground = MODEL_MATRIX[3].y;
}

void fragment() {
	float line = abs(length(here.xz) - radius) - 0.036;
	// The arrowhead stands off the ring: 0.26 across, 0.2 long.
	vec2 p = vec2(abs(here.x), -here.z - radius - 0.085);
	float head = max(p.x * 0.838 + p.y * 0.545 - 0.109, -p.y);
	float edge = min(line, mix(1.0, head, step(0.5, pointing)));
	float soft = max(fwidth(edge), 0.0005);
	float core = 1.0 - smoothstep(-soft, soft, edge);
	float dark = 0.62 * (1.0 - smoothstep(0.015, 0.085, edge));
	// What's there on the ground, or standing on it.
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float top = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).y;
	float clear = 1.0 - smoothstep(LOW, LOW + 0.12, top - ground);
	ALBEDO = mix(vec3(0.008, 0.010, 0.016), color.rgb * 1.35, core);
	ALPHA = max(core, dark) * clear * color.a;
}
