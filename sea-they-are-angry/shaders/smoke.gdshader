shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
// Thick smoke, dust and steam (GPU particles): billowing puffs from a sheet of four
// (art/source/textures/build_smoke.py), each lit as the lump it is by the lamps, the moon
// and the fire under it. It keeps its size and its turn, thins to rags from the edges in
// as its colour's alpha goes down, and doesn't show a line where it meets the ground.

uniform sampler2D puffs : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// How far (m) it thins out before it meets something solid.
uniform float soft = 0.55;
// Seen from overhead (1) it clears sooner: it's between you and what's under it.
uniform float overhead = 1.0;
// How far that goes for this one: all the way for a blast in the thick of a fight, hardly
// at all for smoke off a chimney or a roof, which is a plume from wherever it's seen.
instance uniform float clears = 1.0;
// 1: thin smoke off a fire or a chimney, its lumps run together; 0: a blast's billows.
instance uniform float wisp = 0.0;
// 1: gone, with the chimney it comes out of (Interior: the roof's off, to look inside).
instance uniform float gone = 0.0;

// How much of the sun or the moon a thin wisp takes (main.gd): by moonlight a chimney's
// smoke is a grey thing, not a white one.
global uniform float smoke_lit;
varying float moonlit;
varying flat vec2 cell;
varying flat vec2 turn;
varying float age;

void vertex() {
	mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	turn = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	vec2 p = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	VERTEX = vec3(turn.x * p.x - turn.y * p.y, turn.y * p.x + turn.x * p.y, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	float k = floor(fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) * 3.999);
	cell = vec2(mod(k, 2.0), floor(k * 0.5));
	age = INSTANCE_CUSTOM.y;
	moonlit = mix(1.0, smoke_lit, wisp);
}

void fragment() {
	// (A blurred copy, for the thin: kept clear of the next puff on the sheet.)
	vec4 s = texture(puffs, (cell + mix(clamp(UV, 0.004, 0.996), 0.06 + 0.88 * UV, wisp)) * 0.5, wisp * 3.6);
	float cut = 0.40 * (1.0 - COLOR.a) * (1.0 - wisp);
	float a = smoothstep(cut, cut + 0.55 + 0.4 * wisp, s.a) * COLOR.a;
	a *= mix(1.0, smoothstep(1.0, 0.25, length(UV * 2.0 - 1.0)), wisp);
	float d = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	a *= smoothstep(0.0, soft, VERTEX.z - behind.z / behind.w);
	// (Nor right across the camera's nose.)
	a *= smoothstep(0.4, 1.8, -VERTEX.z);
	a *= 1.0 - overhead * clears * 0.78 * smoothstep(0.10, 0.38, age);
	// (A chimney's, from above, is looked at down its own length: every puff in front of the
	// next, and white as paint.)
	a *= 1.0 - 0.62 * overhead * wisp;
	vec2 n = s.rg * 2.0 - 1.0;
	n = vec2(turn.x * n.x - turn.y * n.y, turn.y * n.x + turn.x * n.y);
	NORMAL = vec3(n, sqrt(max(0.02, 1.0 - dot(n, n))));
	ALBEDO = COLOR.rgb * mix(0.45, 1.25, s.b);
	ROUGHNESS = 1.0;
	ALPHA = a * (1.0 - gone);
}

void light() {
	// Light gets a good way round a puff, and through it.
	float d = clamp((dot(NORMAL, LIGHT) + 0.55) / 1.55, 0.0, 1.0);
	DIFFUSE_LIGHT += d * d * ATTENUATION * LIGHT_COLOR / PI * 1.5 * (LIGHT_IS_DIRECTIONAL ? moonlit : 1.0);
}
