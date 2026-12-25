// A body swelled tight and about to go: the skin's stretched thin over what's in it, which
// glows and churns, brightest where you look straight into the thick of it, with the veins
// standing dark across it. (Needs noise(vec2).)

// `p` is where on the body, in its own space; `mid` the middle of it (xyz) and how big
// that is (w); `seen` how squarely it's looked at; `k` how near it is to going (0 to 1);
// `hot` 1 if it's the light or a fire that's doing it. Returns the light in it, and how
// much of a vein there is here.
vec3 swollen_light(vec3 p, vec2 uv, vec4 mid, float seen, float k, float hot, float above, out float vein) {
	vec3 q = (p - mid.xyz) / mid.w;
	float deep = exp(-mix(1.5, 2.6, hot) * dot(q, q));
	// (From overhead it's the head and shoulders that are seen: they glow too.)
	deep = mix(deep, max(deep, 0.5), above * (1.0 - 0.6 * hot));
	float churn = noise(uv * 9.0 + vec2(TIME * 0.9, -TIME * 1.3)) * 0.6 + noise(uv * 21.0 - vec2(TIME * 1.1, TIME * 0.7)) * 0.4;
	// Veins: thick ones, and threads between them.
	float a = abs(noise(uv * 17.0 + 4.7) * 0.68 + noise(uv * 47.0) * 0.32 - 0.5);
	float b = abs(noise(uv * 39.0 + 1.3) * 0.75 + noise(uv * 90.0) * 0.25 - 0.5);
	vein = max(1.0 - smoothstep(0.006, 0.030, a), 0.55 * (1.0 - smoothstep(0.004, 0.030, b))) * smoothstep(0.05, 0.5, k);
	// It beats, faster and faster.
	float beat = 0.78 + 0.22 * sin(k * k * 30.0);
	float lit = k * beat * deep * (0.12 + 0.88 * pow(seen, 1.4)) * (0.35 + 1.0 * churn);
	vec3 thin = mix(vec3(0.20, 0.44, 0.05), vec3(0.95, 0.20, 0.02), hot);
	vec3 heart = mix(vec3(0.95, 1.0, 0.42), vec3(1.0, 0.66, 0.26), hot);
	return mix(thin, heart, smoothstep(0.22, 0.80, lit)) * lit * 2.7 * (1.0 - 0.8 * vein);
}
