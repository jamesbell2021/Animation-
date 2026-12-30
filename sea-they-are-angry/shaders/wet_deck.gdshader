shader_type spatial;
// Deck planking with the sea washing over it (the Mary Ann on the Escape): dark where
// it's wet, standing water lying along the seams and in the low places, and that water
// catching whatever lamp is lit over it. The vertices carry the planks' own tint.

uniform sampler2D planks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D planks_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D planks_orh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lift = 2.4;

varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 wood = texture(planks, UV).rgb * lift * pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	// Pools stretched fore and aft along the planks, deeper toward the scuppers.
	float pool = noise(vec2(at.x * 0.9, at.z * 2.6)) * 0.6 + noise(vec2(at.x * 2.3 + 4.0, at.z * 6.5)) * 0.3 + noise(at.xz * 11.0) * 0.1;
	pool += 0.16 * smoothstep(0.35, 1.1, abs(at.z));
	// (Its seams and its splits hold it.)
	vec3 orh = texture(planks_orh, UV).rgb;
	pool += 0.25 * (1.0 - smoothstep(0.1, 0.5, orh.b));
	float standing = smoothstep(0.56, 0.7, pool);
	// A slow run of it as she rolls.
	float run = noise(vec2(at.x * 3.0, at.z * 5.0 + sin(TIME * 0.8) * 0.8)) * standing;
	ALBEDO = wood * mix(0.62, 0.4, standing);
	ROUGHNESS = mix(0.5 * orh.g, 0.07, standing);
	SPECULAR = mix(0.45, 0.7, standing);
	NORMAL_MAP = mix(texture(planks_n, UV).rgb, vec3(0.5 + (run - 0.3) * 0.05, 0.5 + (run - 0.3) * 0.05, 1.0), standing * 0.9);
	NORMAL_MAP_DEPTH = 1.0;
}
