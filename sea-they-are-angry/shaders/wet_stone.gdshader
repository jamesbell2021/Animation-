shader_type spatial;
// Kirkhaven's paving: stone that has been rained on. The stones' own texture, tinted by
// the vertices (Paving.HALF), and over it the wet: stone that holds water goes darker
// and smooth, so every lamp, window, muzzle flash and fire lies along the street in it,
// and in the low places the water stands and is flat as glass.
// How wet the town is comes from the game (the global `wet`: a little by day, soaked at
// night).
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bump = 1.0;
uniform float dry_rough = 0.86;
uniform float scissor = 0.0;
// How readily water stands on it (setts between their crowns; a sloped pavement less).
uniform float hold = 1.0;
global uniform float wet;

varying vec3 wp;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a * COLOR.a < scissor) {
		discard;
	}
	vec3 base = t.rgb * COLOR.rgb * 1.95;
	// Broad patches of standing water, their rims broken by the stones themselves: the
	// pale crowns stand clear, the joints fill first.
	float lum = dot(t.rgb, vec3(0.33));
	float n = noise(wp.xz * 0.42) * 0.6 + noise(wp.xz * 1.15 + 7.0) * 0.28 + noise(wp.xz * 3.7) * 0.12;
	float level = n + (0.2 - lum) * 0.55;
	float pool = smoothstep(0.62, 0.70, level + (wet - 1.0) * 0.35) * hold;
	float damp = wet * mix(0.75, 1.0, n);
	ALBEDO = base * mix(1.0, 0.5, damp) * mix(1.0, 0.42, pool);
	ROUGHNESS = mix(mix(dry_rough, 0.34, damp), 0.045, pool);
	SPECULAR = mix(0.4, 0.62, damp);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = bump * mix(1.0, 0.75, damp) * mix(1.0, 0.04, pool);
}
