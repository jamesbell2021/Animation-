shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The kraken's head, lids and beak (KrakenBody). The normal map is in the model's own
// space, not tangent space (art/source/characters/build_kraken.py).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pale : source_color = vec3(1.0);
/// 0 to 1: the pale flash of a blow landing.
uniform float flash = 0.0;
/// The mantle fills and empties: -1 to 1.
uniform float breath = 0.0;
/// How far the bag of the mantle hangs behind the rest of it as it moves (metres).
uniform vec3 drag = vec3(0.0);
/// Water streaming off it, 0 to 1.
uniform float wet = 0.0;
uniform float clock = 0.0;
/// Only the head itself breathes and hangs, not its lids and beak.
uniform float soft = 0.0;
/// How high the sea stands round it (world y), in twelve places from its back round by its
/// left side (KrakenBody._step_white): it breaks white there.
const int PLACES = 12;
uniform float water[12];

/// Metres of weed hanging free that UV2's whole height stands for (build_kraken.py).
const float HANG_MOST = 4.0;

varying vec3 at;
varying float over;

void vertex() {
	vec3 v = VERTEX;
	float bag = smoothstep(-1.2, 5.0, v.z) * smoothstep(-0.2, 3.2, v.y) * soft;
	// (Out from the middle of the bag, not along the skin's own normals: they part at every
	// seam in the skin, and so did the skin, till you could see through it.)
	VERTEX += normalize(v - vec3(0.0, 1.4, 2.4)) * (0.16 * breath * bag);
	VERTEX += drag * bag * bag;
	// Weed goes with the hide where it lies on it. Where it hangs free it hangs straight
	// down whichever way the head is turned (stiff, it stood out like blades when it reared
	// up), and swings.
	float hang = UV2.y * HANG_MOST * soft;
	vec3 down = normalize(vec3(0.0, -1.0, 0.0) * mat3(MODEL_MATRIX));
	VERTEX += (down - vec3(0.0, -1.0, 0.0)) * hang;
	VERTEX += (vec3(sin(clock * 1.3 + v.x * 2.0), 0.0, cos(clock * 1.1 + v.z * 2.0)) * 0.07 + drag * 0.35) * hang;
	VERTEX += vec3(sin(clock * 1.7 + v.z * 3.0), 0.0, cos(clock * 1.5 + v.x * 3.0)) * 0.03 * UV2.x * soft;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float round = (atan(v.x, v.z - 1.5) / TAU + 1.0) * float(PLACES);
	int i = int(round);
	over = soft > 0.5 ? at.y - mix(water[i % PLACES], water[(i + 1) % PLACES], fract(round)) : 100.0;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

#include "res://shaders/froth.gdshaderinc"

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec4 m = texture(normal_tex, UV);
	// (The barnacles and the weed go by the mesh's own.)
	vec3 own = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(m.xyz * 2.0 - 1.0, 0.0))).xyz);
	NORMAL = normalize(mix(NORMAL, own, step(0.5, m.a)));
	vec3 up = normalize((vec4(NORMAL, 0.0) * VIEW_MATRIX).xyz);
	// Water runs down it in sheets and strings.
	float across = (at.x - at.z) * 5.0 + 2.2 * grain(at.xz * 0.9 + at.y * 0.6);
	float run = grain(vec2(across, at.y * 0.4 + clock * 2.6)) * 0.65 + grain(vec2(across * 2.7, at.y * 0.9 + clock * 4.1)) * 0.35;
	run = smoothstep(0.6, 0.86, run) * wet * smoothstep(0.95, 0.5, abs(up.y));
	ALBEDO = mix(t.rgb * pale, vec3(0.55, 0.64, 0.68), run * 0.2);
	ROUGHNESS = mix(t.a, 0.14, max(run, wet * 0.3));
	SPECULAR = 0.45;
	// (Smooth from edge to edge, a strap of weed as wet as the skin was a white tube.)
	float grown = 1.0 - step(0.5, m.a);
	ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.6), grown);
	RIM = 0.35 * (1.0 - 0.8 * grown);
	RIM_TINT = 0.5;
	// (Its own colours lit up, so the shape of it still shows.)
	EMISSION = (t.rgb * 0.9 + vec3(0.05, 0.047, 0.04)) * flash;
	// From overhead, at night, it was a black hole in black water: what light there is in the
	// cloud lies along the wet of it.
	float above = smoothstep(0.45, 0.75, INV_VIEW_MATRIX[2].y);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO *= 1.0 + 1.2 * above;
	EMISSION += vec3(0.040, 0.062, 0.084) * above * (0.10 + edge * edge);
	float white = froth(over, at.xz, clock, 0.75);
	ALBEDO = mix(ALBEDO, FROTH, white);
	ROUGHNESS = mix(ROUGHNESS, 0.9, white);
	EMISSION *= 1.0 - white;
}
