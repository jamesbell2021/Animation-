shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
// What's happening to a creature, over its own skin, as the horde shows it (mob.gdshader).
// Burning (CharacterRig.burn), it chars in patches and the fire shows in the cracks between
// them; swelling to burst (CharacterRig.swell), it's lit up from inside.

instance uniform float burn = 0.0;
instance uniform float swell = 0.0;
// The middle of its body (its own space), and how big that is.
instance uniform vec4 core = vec4(0.0, 0.9, 0.0, 0.4);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

#include "res://shaders/swollen.gdshaderinc"

varying float from_above;
varying vec3 at;

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
	at = VERTEX;
}

void fragment() {
	float n = noise(UV * 30.0) * 0.65 + noise(UV * 74.0) * 0.35;
	float dark = smoothstep(0.0, 0.5, burn - n * 0.55) * 0.92;
	float crack = (1.0 - smoothstep(0.0, 0.02 + 0.035 * burn, abs(n - 0.5))) * smoothstep(0.15, 0.9, burn);
	crack *= 0.75 + 0.25 * sin(TIME * 23.0 + n * 40.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * burn;
	ALBEDO = vec3(0.035, 0.025, 0.02);
	ROUGHNESS = 0.85;
	float a = max(dark, max(crack, rim * 0.5));
	vec3 glow = vec3(1.0, 0.35, 0.08) * rim * 1.2 + mix(vec3(1.0, 0.14, 0.01), vec3(1.0, 0.45, 0.1), crack) * crack * 3.0;
	if (swell > 0.0) {
		float vein;
		vec3 inside = swollen_light(at, UV, core, clamp(dot(NORMAL, VIEW), 0.0, 1.0), swell, clamp(burn * 3.0, 0.0, 1.0), from_above, vein);
		glow += inside;
		a = max(a, max(vein * 0.7, 0.45 * clamp(max(inside.r, inside.g) * 1.5, 0.0, 1.0)));
		ROUGHNESS = mix(ROUGHNESS, 0.24, swell);
	}
	EMISSION = glow / max(a, 0.05);
	ALPHA = a;
}
