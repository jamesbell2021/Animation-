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
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform float sea_y = -0.35;

#include "res://shaders/waves.gdshaderinc"

// How much of the moon (or the sun) lies in damp stone. (In standing water, where the whole of
// it was a white hole in the street at your feet, an eighth of that. A directional light's
// own light_specular does nothing.)
uniform float moon_glint = 0.65;

varying vec3 wp;
// For light(): what it throws back of a light it's looked at straight, and the moon's share.
varying float f0;
varying float moon;
// 1 where the ground is level. Water runs off a slope: the slips, the brae.
varying float level_here;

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
	level_here = smoothstep(0.978, 0.995, normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y);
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
	float pool = smoothstep(0.62, 0.70, level + (wet - 1.0) * 0.35) * hold * level_here;
	float damp = wet * mix(0.75, 1.0, n);
	ALBEDO = base * mix(1.0, 0.5, damp) * mix(1.0, 0.42, pool);
	// (Not a mirror: any smoother and a lamp's image in it, or the moon's, is a white hole in
	// the street.)
	ROUGHNESS = mix(mix(dry_rough, 0.34, damp), 0.2, pool);
	SPECULAR = mix(0.4, 0.43, damp);
	// Down the slips, the sea.
	if (wp.y < sea_y + 1.3) {
		vec3 wash = sea_wash(wp, sea_y, foam_tex);
		ALBEDO *= mix(1.0, 0.6, wash.x * (1.0 - damp * 0.6));
		ALBEDO = mix(ALBEDO, vec3(0.58, 0.62, 0.62), wash.y);
		ROUGHNESS = mix(mix(ROUGHNESS, 0.1, max(wash.z, wash.x * 0.6)), 0.85, wash.y);
	}
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = bump * mix(1.0, 0.75, damp) * mix(1.0, 0.04, pool);
	f0 = 0.16 * SPECULAR * SPECULAR;
	moon = moon_glint * mix(1.0, 0.12, pool);
}

// The engine's own (Lambert, and GGX for the shine), but for the moon's share of the shine.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	DIFFUSE_LIGHT += LIGHT_COLOR * (nl / PI) * ATTENUATION;
	vec3 half_way = VIEW + LIGHT;
	half_way /= max(length(half_way), 0.0001);
	float nh = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, half_way), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.001);
	float k = a / (1.0 - nh * nh + a * a * nh * nh);
	float d = k * k / PI;
	float g = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	float away = 1.0 - lh;
	float f = f0 + (clamp(16.5 * f0, 0.0, 1.0) - f0) * away * away * away * away * away;
	SPECULAR_LIGHT += LIGHT_COLOR * (nl * d * g * f) * ATTENUATION * SPECULAR_AMOUNT * (LIGHT_IS_DIRECTIONAL ? moon : 1.0);
}
