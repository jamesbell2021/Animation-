shader_type spatial;
// Kirkhaven's paving: stone that has been rained on. The stones' own colour, relief and
// roughness (art/textures/scans), tinted by the vertices (Paving.HALF), and over them the
// wet: stone that holds water goes darker and smooth, so every lamp, window, muzzle flash
// and fire lies along the street in it; it fills the joints first, and in the low places
// it stands over all but the crowns, flat as glass.
// How wet the town is comes from the game (the global `wet`: a little by day, soaked at
// night).
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Red: how open to the sky it is (or, where the stones come out one by one, how firmly
// each is set); green: how rough; blue: how high it stands.
uniform sampler2D orh_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bump = 1.0;
uniform float dry_rough = 1.0;
uniform float scissor = 0.0;
// How readily water stands on it (setts between their crowns; a sloped pavement less).
uniform float hold = 1.0;
// How high most of it stands: water lies in whatever's lower.
uniform float usual = 0.62;
global uniform float wet;
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform float sea_y = -0.35;

#include "res://shaders/waves.gdshaderinc"

#include "res://shaders/stands.gdshaderinc"

#include "res://shaders/wet_shine.gdshaderinc"

varying vec3 wp;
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
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	// Broad patches of standing water, their rims broken by the stones themselves: the
	// crowns stand clear, the joints fill first.
	float n = noise(wp.xz * 0.42) * 0.6 + noise(wp.xz * 1.15 + 7.0) * 0.28 + noise(wp.xz * 3.7) * 0.12;
	float brim = n + (wet - 1.0) * 0.35 - 0.645;
	float water = clamp(usual + brim / 0.24, 0.0, 1.0);
	way_across = TANGENT;
	way_up = BINORMAL;
	way_out = NORMAL;
	fine = fine_copy(dx, dy);
	stood = found(UV, vec3(dot(VIEW, TANGENT), -dot(VIEW, BINORMAL), dot(VIEW, NORMAL)), length(VERTEX), fine, water * step(0.5, hold * level_here));
	vec2 at = stood.xy;
	vec3 orh = textureGrad(orh_tex, at, dx, dy).rgb;
	float open = orh.r;
	if (scissor > 0.0) {
		if (orh.r * COLOR.a < scissor) {
			discard;
		}
		open = smoothstep(0.0, 0.42, orh.b) * 0.65 + 0.35;
	}
	vec3 base = textureGrad(albedo_tex, at, dx, dy).rgb * COLOR.rgb * 1.95;
	float pool = smoothstep(-0.025, 0.025, brim + (usual - orh.b) * 0.24) * hold * level_here;
	// A stone's sides go down into the dirt, and the dark, between it and the next.
	base *= mix(1.0, mix(0.34, 1.0, smoothstep(0.06, 0.6, stood.z)), stood.w * (1.0 - pool));
	float damp = wet * mix(0.75, 1.0, n);
	// (The deeper it stands over them, the less of the stones comes up through it.)
	ALBEDO = base * mix(1.0, 0.5, damp) * mix(1.0, mix(0.8, 0.16, smoothstep(0.0, 0.42, water - orh.b)), pool);
	// (Not a mirror: any smoother and a lamp's image in it, or the moon's, is a white hole in
	// the street.)
	float rough = min(dry_rough * orh.g, 1.0);
	ROUGHNESS = mix(mix(rough, 0.16 + 0.24 * rough, damp), 0.17, pool);
	SPECULAR = mix(0.4, 0.43, damp);
	AO = mix(open, 1.0, pool);
	AO_LIGHT_AFFECT = 0.3;
	// Down the slips, the sea.
	if (wp.y < sea_y + 1.3) {
		vec3 wash = sea_wash(wp, sea_y, foam_tex);
		ALBEDO *= mix(1.0, 0.6, wash.x * (1.0 - damp * 0.6));
		ALBEDO = mix(ALBEDO, vec3(0.58, 0.62, 0.62), wash.y);
		ROUGHNESS = mix(mix(ROUGHNESS, 0.1, max(wash.z, wash.x * 0.6)), 0.85, wash.y);
	}
	NORMAL_MAP = textureGrad(normal_tex, at, dx, dy).rgb;
	NORMAL_MAP_DEPTH = bump * mix(1.0, 0.75, damp) * mix(1.0, 0.04, pool);
	f0 = 0.16 * SPECULAR * SPECULAR;
	moon = moon_glint * mix(1.0, 0.12, pool);
}
