shader_type spatial;
// The horde's skin: one material for every creature of a kind, so a crowd draws
// cheaply. Each body sets its own flash (a blow landing), burn and sink through
// instance uniforms. A cold rim light picks their outlines out of the dark.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 rim_color : source_color = vec3(0.45, 0.75, 0.9);
uniform float rim_power = 3.4;
uniform float rim_energy = 0.3;
instance uniform float flash = 0.0;
instance uniform float burn = 0.0;
instance uniform float fade = 0.0;
instance uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint;
	c = mix(c, vec3(0.06, 0.04, 0.03), burn * 0.75);
	// Lifted a little: they are dark things on dark ground, and must be seen.
	ALBEDO = mix(c * 1.12 + vec3(0.006, 0.01, 0.014), vec3(1.0), flash * 0.6);
	ROUGHNESS = 0.8;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_color * rim * rim_energy + vec3(1.0, 0.95, 0.85) * flash * 1.6 + vec3(1.0, 0.35, 0.08) * burn * 0.9;
	if (fade > 0.0) {
		// Sinking away: dissolve by a screen-door pattern, bottom of the screen first.
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n < fade) {
			discard;
		}
	}
}
