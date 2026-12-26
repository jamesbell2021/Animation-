shader_type spatial;
render_mode cull_back, depth_draw_never;
// Slime on the stones (HordeGore): thick, round at its edge and wet. A pool spreads from
// where it fell, lies there shining under whatever light there is, and in a minute or so
// dries dark. One sheet of shapes (art/source/textures/build_slime.py): which one, when it
// was laid and how it differs come with each instance; its colour is the creature's.

uniform sampler2D shapes : filter_linear_mipmap, repeat_disable;
// The gore's own clock (s).
uniform float now = 0.0;
// For one that's simply there (a tar trap): this old, always, and this colour.
uniform float always = -1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying flat vec2 cell;
varying float age;
varying float odd;
varying vec3 wp;
// How much it shines, and how near the eye it is (0 to 1).
varying float shine;
varying float by;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float lumps(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float k = floor(INSTANCE_CUSTOM.x + 0.5);
	cell = vec2(mod(k, 4.0), floor(k / 4.0));
	age = always >= 0.0 ? always : max(0.0, now - INSTANCE_CUSTOM.y);
	odd = INSTANCE_CUSTOM.z;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 s = texture(shapes, (cell + clamp(UV, 0.004, 0.996)) * vec2(0.25, 0.5));
	// Outward from the middle, quickly and then slowly.
	float edge = 0.5 + 0.42 * exp(-age * 11.0) + 0.02 * exp(-age * 0.8);
	float there = smoothstep(edge - 0.022, edge + 0.022, s.a);
	// Past the edge of the quay there's nothing under it, and it doesn't hang in the air.
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	there *= 1.0 - smoothstep(0.10, 0.22, wp.y - (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).y);
	if (there < 0.004) {
		discard;
	}
	float deep = smoothstep(edge, edge + 0.20, s.a);
	float dry = smoothstep(30.0, 85.0, age + 20.0 * odd);
	// It's bright when it's new, and in a few seconds has sunk in and gone dull: a quay where
	// fifty have died is dark with it, and the next ones coming show against it.
	float sunk = smoothstep(1.5, 13.0, age + 5.0 * odd);
	// Thin at the rim, where the stone shows through; murky, with clots in it, where it's deep.
	vec3 c = COLOR.rgb * tint.rgb * (0.80 + 0.4 * odd);
	c = mix(c, c * c * 1.6 + c * 0.22, deep * 0.9);
	c *= 1.0 - 0.45 * smoothstep(0.55, 0.85, s.b) * deep;
	// Seen along the ground a wet thing gives back the dark more than its own colour.
	float graze = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	graze *= graze;
	c = mix(c, vec3(dot(c, vec3(0.35, 0.5, 0.15))) * vec3(1.05, 0.95, 0.72), 0.35 * sunk);
	ALBEDO = c * mix(0.84, 0.43, sunk) * mix(1.0, 0.7, dry) * mix(1.0, 0.45, graze * (1.0 - dry));
	ROUGHNESS = mix(0.10, 0.62, dry);
	shine = mix(1.0, 0.35, sunk);
	SPECULAR = mix(0.55, 0.25, dry);
	// Close to, it has a skin: slow swells in it and a few blisters, that far off are only its
	// shine. (By where it lies, not by the pool: ten on top of each other make one mess.)
	float near = 1.0 - smoothstep(3.0, 16.0, -VERTEX.z);
	by = near;
	vec2 bend = vec2(0.0);
	if (near > 0.0) {
		vec2 q = wp.xz * 3.1;
		vec2 r = wp.xz * 7.3 + 9.0;
		float h = lumps(q);
		float f = lumps(r);
		bend = vec2(h - lumps(q + vec2(0.2, 0.0)), h - lumps(q + vec2(0.0, 0.2))) * 1.5
			+ vec2(f - lumps(r + vec2(0.2, 0.0)), f - lumps(r + vec2(0.0, 0.2))) * 0.5;
		// Thick and thin, dark and pale.
		ALBEDO *= 1.0 + near * (1.1 * (h - 0.5) + 0.5 * (f - 0.5));
	}
	NORMAL_MAP = vec3(s.rg + bend * near * mix(1.0, 0.5, dry), 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 0.55, dry);
	ALPHA = there * mix(mix(0.62, 0.96, max(deep, 0.6 * graze)), 0.8, dry) * COLOR.a * tint.a;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
	// Its shine is its own (the lamps' is turned nearly off from overhead, for the wet street's
	// sake). From up there it's a few small glints, paler than the lamp they come from, and
	// fewer as it sinks in: broad, and the lamp's own yellow, they made gold leaf of every pool
	// under a street lamp. Close to, a lamp slides over it, and doesn't burn it white.
	float h = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	float tight = mix(mix(420.0, 180.0, by), 14.0, ROUGHNESS);
	vec3 pale = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.34, 0.33, 0.33))), mix(0.55, 0.30, by));
	SPECULAR_LIGHT += min(pow(h, tight) * ATTENUATION * pale * (1.05 - ROUGHNESS) * 0.5, vec3(mix(0.5, 0.9, by))) * shine;
}
