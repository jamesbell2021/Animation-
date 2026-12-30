shader_type spatial;
// The horde's skin: one material for every creature of a kind, so a crowd draws
// cheaply. Each body sets its own flash (a blow landing), burn and sink through
// instance uniforms. A cold rim light picks their outlines out of the dark.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
// How wet each part is (green), as the model's own material has it.
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform float rough_most = 0.8;
// How much lighter than it's painted.
uniform float lift = 1.12;
uniform vec3 rim_color : source_color = vec3(0.45, 0.75, 0.9);
uniform float rim_power = 3.4;
uniform float rim_energy = 0.3;
instance uniform float flash = 0.0;
instance uniform float burn = 0.0;
instance uniform float fade = 0.0;
// How near it is to bursting, swelled by the light or by itself.
instance uniform float swell = 0.0;
// The middle of its body (its own space), and how big that is.
uniform vec4 core = vec4(0.0, 1.0, 0.0, 0.38);
instance uniform vec3 tint : source_color = vec3(1.0);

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
#include "res://shaders/cloth.gdshaderinc"

// The weave of what they've on shows on those within so many metres.
const float WOVEN = 13.0;

varying float from_above;
varying vec3 at;

void vertex() {
	at = VERTEX;
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint;
	float rough = texture(rough_tex, UV).g * rough_most;
	vec3 slope = texture(normal_tex, UV).rgb;
	// Sodden wool, canvas and oilskin (cloth.gdshaderinc), or as much of them as is left.
	if (cloth_wide > 0.0) {
		vec2 n = slope.rg * 2.0 - 1.0;
		vec2 s = n / sqrt(max(1.0 - dot(n, n), 0.04));
		float woven;
		float spec;
		float wool;
		float metal;
		dressed(UV, 0.45, relief < 0.5 ? 0.0 : smoothstep(WOVEN, WOVEN * 0.6, -VERTEX.z), c, s, woven, spec, wool, metal);
		rough = min(rough, mix(rough, woven, 0.5));
		slope = vec3(s / sqrt(1.0 + dot(s, s)) * 0.5 + 0.5, 1.0);
	}
	// Burning, it chars in patches, and the fire shows down the splits in it.
	vec3 fire = vec3(0.0);
	if (burn > 0.0) {
		vec2 burnt = burnt_skin(UV, burn, length(fwidth(UV)));
		c = mix(c, vec3(0.035, 0.025, 0.02), burnt.x * 0.92);
		fire = burnt_fire(burnt.y);
	}
	// Lifted a little: they are dark things on dark ground, and must be seen.
	float toward = dot(NORMAL, VIEW);
	float edge = 1.0 - clamp(toward, 0.0, 1.0);
	// Not on what faces away altogether (the underside of a hat's brim), and less of it near
	// to, where there's all the rest of it to see.
	float rim = pow(edge, rim_power) * smoothstep(-0.30, -0.02, toward) * mix(0.35, 1.0, smoothstep(3.0, 11.0, -VERTEX.z));
	// A blow landing lights it from overhead, warmly, as the shot would, so it reads in a crowd,
	// with its own skin still showing (it was a plaster cast). From the ground there's the shot,
	// the slime and the stagger to see: only its very edges catch.
	float hit = flash * mix(0.02 + 0.22 * edge * edge * edge, 0.10 + 0.50 * edge * edge, from_above);
	ALBEDO = mix(c * lift + vec3(0.006, 0.01, 0.014), vec3(1.0, 0.86, 0.66), hit * 0.25);
	ROUGHNESS = rough;
	NORMAL_MAP = slope;
	EMISSION = rim_color * rim * rim_energy + (c * 2.6 + vec3(0.30, 0.21, 0.13)) * hit * 1.15 + vec3(1.0, 0.22, 0.03) * burn * rim * 0.8 + fire;
	if (swell > 0.0) {
		float vein;
		vec3 inside = swollen_light(at, UV, core, 1.0 - edge, swell, clamp(burn * 3.0, 0.0, 1.0), from_above, vein);
		ALBEDO *= mix(vec3(1.0), vec3(0.92, 1.05, 0.72), swell) * (1.0 - 0.7 * vein);
		ROUGHNESS = mix(ROUGHNESS, 0.24, swell);
		EMISSION += inside;
	}
	if (fade > 0.0) {
		// Going: eaten away in patches, burnt through at their edges if it's alight, and
		// melting if it isn't.
		float n = smoothstep(0.2, 0.8, noise(UV * 23.0) * 0.6 + noise(UV * 67.0) * 0.4);
		if (n < fade * 1.02) {
			discard;
		}
		float lip = 1.0 - smoothstep(0.0, 0.14, n - fade);
		ALBEDO = mix(ALBEDO, mix(vec3(0.05, 0.075, 0.02), vec3(0.02), burn), lip * 0.9);
		ROUGHNESS = mix(ROUGHNESS, 0.2, lip * (1.0 - burn));
		EMISSION = EMISSION * (1.0 - lip) + vec3(1.0, 0.33, 0.06) * lip * lip * burn * 3.5;
	}
}
