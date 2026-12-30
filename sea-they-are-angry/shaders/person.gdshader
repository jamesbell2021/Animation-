shader_type spatial;
// People: the keepers, the villagers, and the dead who were people once. Their own colours and
// folds, with real cloth over them (cloth.gdshaderinc). CharacterRig gives it to whoever it makes
// (Clothes.of); the horde's crowd has mob.gdshader, which has the same cloth.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// How wet each part is (green), if its own maker says so part by part (the creatures do).
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float rough_own = 0.0;
uniform float rough_most = 0.88;
uniform vec4 tint : source_color = vec4(1.0);
// Lit from within: what colour and how brightly, and whether by its own pattern or all over.
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_much = 0.0;
uniform float glow_own = 0.0;
// Streaming with water, just out of the sea.
uniform float streaming = 0.0;

#include "res://shaders/cloth.gdshaderinc"
#include "res://shaders/cloth_light.gdshaderinc"

void fragment() {
	vec3 own = texture(albedo_tex, UV).rgb;
	vec3 c = own * tint.rgb;
	vec2 n = texture(normal_tex, UV).rg * 2.0 - 1.0;
	vec2 s = n / sqrt(max(1.0 - dot(n, n), 0.04));
	float rough = rough_most;
	float spec = 0.5;
	float metal = 0.0;
	fuzz = 0.0;
	flesh = 0.0;
	if (cloth_wide > 0.0) {
		float wool;
		dressed(UV, streaming * 0.6, 1.0, c, s, rough, spec, wool, metal);
		fuzz = wool;
		flesh = texture(cloth_tex, UV).r < 15.5 / 255.0 ? 1.0 : 0.0;
	}
	if (rough_own > 0.0) {
		float r = texture(rough_tex, UV).g * rough_most;
		rough = cloth_wide > 0.0 ? min(r, mix(r, rough, 0.5)) : r;
		fuzz *= smoothstep(0.35, 0.8, rough);
	}
	rough *= 1.0 - 0.45 * streaming;
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	s /= sqrt(1.0 + dot(s, s));
	NORMAL_MAP = vec3(s * 0.5 + 0.5, 1.0);
	shine0 = mix(vec3(0.16 * spec * spec), c, metal);
	fuzz_colour = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))), c, 0.6) * 0.9 + 0.012;
	EMISSION = glow * glow_much * mix(vec3(1.0), own, glow_own);
	if (streaming > 0.0) {
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		EMISSION += (c * 0.7 + 0.10) * edge * edge * edge * 0.25 * streaming;
	}
}
