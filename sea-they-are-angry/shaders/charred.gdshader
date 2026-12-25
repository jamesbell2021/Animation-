shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
// What's happening to a creature, over its own skin, as the horde shows it (mob.gdshader).
// Burning (CharacterRig.burn), it chars in patches and the fire shows in the cracks between
// them; swelling to burst (CharacterRig.swell), it's lit up from inside.

instance uniform float burn = 0.0;
instance uniform float swell = 0.0;
// The middle of its body (its own space), and how big that is.
instance uniform vec4 core = vec4(0.0, 0.9, 0.0, 0.4);
// The bumps of the skin it's over.
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;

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
#include "res://shaders/burnt.gdshaderinc"

varying float from_above;
varying vec3 at;

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
	at = VERTEX;
}

void fragment() {
	vec2 burnt = burn > 0.0 ? burnt_skin(UV, burn, length(fwidth(UV))) : vec2(0.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * burn;
	ALBEDO = vec3(0.035, 0.025, 0.02);
	ROUGHNESS = 0.7;
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = 1.4;
	float a = max(burnt.x * 0.92, max(min(burnt.y * 1.6, 1.0), rim * 0.15));
	vec3 glow = vec3(1.0, 0.22, 0.03) * rim * 0.3 + burnt_fire(burnt.y);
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
