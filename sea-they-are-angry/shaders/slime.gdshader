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

varying flat vec2 cell;
varying float age;
varying float odd;

void vertex() {
	float k = floor(INSTANCE_CUSTOM.x + 0.5);
	cell = vec2(mod(k, 4.0), floor(k / 4.0));
	age = always >= 0.0 ? always : max(0.0, now - INSTANCE_CUSTOM.y);
	odd = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec4 s = texture(shapes, (cell + clamp(UV, 0.004, 0.996)) * vec2(0.25, 0.5));
	// Outward from the middle, quickly and then slowly.
	float edge = 0.5 + 0.42 * exp(-age * 11.0) + 0.02 * exp(-age * 0.8);
	float there = smoothstep(edge - 0.022, edge + 0.022, s.a);
	if (there < 0.004) {
		discard;
	}
	float deep = smoothstep(edge, edge + 0.20, s.a);
	float dry = smoothstep(30.0, 85.0, age + 20.0 * odd);
	// Thin at the rim, where the stone shows through; murky, with clots in it, where it's deep.
	vec3 c = COLOR.rgb * tint.rgb * (0.80 + 0.4 * odd);
	c = mix(c, c * c * 1.6 + c * 0.22, deep * 0.9);
	c *= 1.0 - 0.45 * smoothstep(0.55, 0.85, s.b) * deep;
	ALBEDO = c * mix(1.0, 0.5, dry);
	ROUGHNESS = mix(0.10, 0.62, dry);
	SPECULAR = mix(0.55, 0.25, dry);
	NORMAL_MAP = vec3(s.rg, 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 0.55, dry);
	ALPHA = there * mix(mix(0.62, 0.96, deep), 0.8, dry) * COLOR.a * tint.a;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
	// Its shine is its own, held in: a street lamp slides over it and doesn't burn it white
	// (the lamps' shine is turned nearly off from overhead, for the wet street's sake).
	float h = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	float tight = mix(160.0, 14.0, ROUGHNESS);
	SPECULAR_LIGHT += min(pow(h, tight) * ATTENUATION * LIGHT_COLOR * (1.05 - ROUGHNESS) * 0.55, vec3(1.1));
}
