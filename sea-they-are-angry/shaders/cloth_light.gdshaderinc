// How a person takes the light (person.gdshader): the engine's own way (Lambert, and GGX for the
// shine), and wool's besides. What's fuzzy catches a light along its edges, even one from behind
// it, and goes from light to dark more gently than what's hard. fragment() says `fuzz`,
// `fuzz_colour`, `shine0` (how much it throws back of what it's looked at straight on) and `flesh`.

varying float fuzz;
varying vec3 fuzz_colour;
varying vec3 shine0;
varying float flesh;

void light() {
	float nl = dot(NORMAL, LIGHT);
	float nv = clamp(dot(NORMAL, VIEW), 0.001, 1.0);
	vec3 much = LIGHT_COLOR * ATTENUATION;
	float round_ = 0.20 * fuzz;
	DIFFUSE_LIGHT += much * clamp((nl + round_) / ((1.0 + round_) * (1.0 + round_)), 0.0, 1.0) / PI;
	// Blood under the skin: it doesn't go straight to black where it turns from the light.
	DIFFUSE_LIGHT += much * vec3(0.17, 0.045, 0.025) * flesh * smoothstep(-0.35, 0.05, nl) * smoothstep(0.55, 0.05, nl) / PI;
	vec3 half_way = VIEW + LIGHT;
	half_way /= max(length(half_way), 0.0001);
	float nh = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float on = clamp(nl, 0.0, 1.0);
	if (on > 0.0) {
		float lh = clamp(dot(LIGHT, half_way), 0.0, 1.0);
		float a = max(ROUGHNESS * ROUGHNESS, 0.002);
		float k = a / (1.0 - nh * nh + a * a * nh * nh);
		float g = 0.5 / max(mix(2.0 * on * nv, on + nv, a), 0.0001);
		float away = 1.0 - lh;
		away *= away * away * away * away;
		vec3 f = shine0 + (clamp(16.5 * shine0.g, 0.0, 1.0) - shine0) * away;
		SPECULAR_LIGHT += much * SPECULAR_AMOUNT * min(on * k * k / PI * g, 6.0) * f;
	}
	if (fuzz > 0.01) {
		// Fibres standing up off it: they shine where they're seen from the side.
		float over = max(1.0 - nh * nh, 0.0078);
		float d = (2.0 + 2.4) * pow(over, 1.2) / (2.0 * PI);
		float lit = clamp((nl + 0.30) / 1.30, 0.0, 1.0);
		SPECULAR_LIGHT += much * fuzz * fuzz_colour * d * lit / (4.0 * (lit + nv - lit * nv) + 0.02);
	}
}
