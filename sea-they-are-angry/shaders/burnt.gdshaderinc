// Burnt skin, wherever it's drawn (charred, mob): it goes black in patches and splits into
// plates, as a log does in a grate, and the fire shows down the splits: hot here, nearly
// out there, and breathing as embers do. (Needs noise(vec2).)

vec2 burnt_point(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// `gone`: how burnt it is (0 to 1); `px`: how big a pixel is there, in UV (so the splits
// don't sparkle far off). Returns x: how black it's gone; y: how hot what shows is.
vec2 burnt_skin(vec2 uv, float gone, float px) {
	float patches = noise(uv * 30.0) * 0.65 + noise(uv * 74.0) * 0.35;
	float black = smoothstep(0.0, 0.5, gone - patches * 0.55);
	// The plates: whichever two of the points strewn about are nearest, it splits between.
	vec2 p = uv * 46.0;
	px *= 46.0;
	p += (vec2(noise(p * 0.9), noise(p * 0.9 + 37.0)) - 0.5) * 1.1 + (vec2(noise(p * 2.9 + 11.0), noise(p * 2.9 + 53.0)) - 0.5) * 0.5;
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float one = 8.0;
	float two = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 d = g + burnt_point(cell + g) - f;
			float m = dot(d, d);
			if (m < one) {
				two = one;
				one = m;
			} else if (m < two) {
				two = m;
			}
		}
	}
	float gap = sqrt(two) - sqrt(one);
	// Where it's hot: a slow breath that wanders over it, and a flicker.
	float breath = noise(uv * 8.0 + vec2(TIME * 0.5, -TIME * 0.7)) * 0.7 + noise(uv * 19.0 - vec2(TIME * 0.9, TIME * 0.4)) * 0.3;
	float heat = smoothstep(0.40, 0.74, breath + gone * 0.06) * (0.86 + 0.14 * sin(TIME * 19.0 + patches * 31.0));
	float wide = mix(0.03, 0.17, heat) * gone;
	float split = (1.0 - smoothstep(0.0, wide + px, gap)) * min(1.0, (wide + 0.02) / (wide + px + 0.001) * 1.4);
	// And the glow of it on the plates' own edges.
	float about = exp(-gap * 5.0) * heat * 0.34;
	return vec2(black, max(split * mix(0.20, 1.0, heat), about) * smoothstep(0.12, 0.85, gone));
}

// The light of it: a dull red, to orange, to nearly white at its hottest.
vec3 burnt_fire(float h) {
	vec3 c = mix(vec3(0.50, 0.022, 0.003), vec3(1.0, 0.16, 0.012), smoothstep(0.05, 0.60, h));
	return mix(c, vec3(1.0, 0.36, 0.06), smoothstep(0.60, 1.0, h)) * h * (0.8 + 1.5 * h);
}
