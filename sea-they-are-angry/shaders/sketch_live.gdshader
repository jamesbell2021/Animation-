shader_type canvas_item;
// The live picture redrawn as the keeper's log draws it: pencil on ruled cream paper,
// outlines from an edge detector, tone as hatching, the line boiling a little as a
// drawn film's does. A full-screen ColorRect on a CanvasLayer over the 3D carries it
// (scenes/ui/horde_intro.gd). `amount` is 1 for the drawing and 0 for the picture as
// it is; between them the colour soaks in through the paper in patches.
// (shaders/sketch.gdshader makes the log's stills; this is its cheap cousin for a
// moving frame: one pass, nine taps.)

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
// A night frame is nearly black: lift it before it is read for tone.
uniform float gain = 3.2;
uniform float gamma = 0.62;
// Changes a few times a second.
uniform float boil = 0.0;
uniform float lamp_flicker = 1.0;
// Where the log's line is written (its corner and its size, on a page 900 high): the
// drawing leaves room for it.
uniform vec4 words = vec4(0.0);
uniform vec3 paper : source_color = vec3(0.925, 0.893, 0.80);
uniform vec3 graphite : source_color = vec3(0.17, 0.17, 0.19);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return v;
}
float tone(vec2 uv) {
	vec3 c = texture(screen, uv).rgb;
	return pow(clamp(dot(c, vec3(0.299, 0.587, 0.114)) * gain, 0.0, 1.0), gamma);
}

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	float unit = res.y / 900.0;
	vec2 u = SCREEN_UV * res / unit;
	vec3 live = texture(screen, SCREEN_UV).rgb;
	// Where the colour has soaked through.
	float soak = fbm(u * 0.004) * 0.8 + 0.1;
	float through = smoothstep(amount - 0.18, amount + 0.18, soak);
	through = mix(through, 1.0, step(amount, 0.001));
	through = mix(through, 0.0, step(0.999, amount));
	if (through >= 0.999) {
		COLOR = vec4(live, 1.0);
	} else {
		vec2 jit = (vec2(vnoise(u * 0.03 + boil * 17.3), vnoise(u * 0.03 + boil * 31.7 + 9.0)) - 0.5) * 2.4 * unit * SCREEN_PIXEL_SIZE;
		vec2 uv = SCREEN_UV + jit;
		vec2 d = SCREEN_PIXEL_SIZE * 1.4 * max(unit, 1.0);
		float tl = tone(uv + vec2(-d.x, -d.y));
		float tc = tone(uv + vec2(0.0, -d.y));
		float tr = tone(uv + vec2(d.x, -d.y));
		float ml = tone(uv + vec2(-d.x, 0.0));
		float mc = tone(uv);
		float mr = tone(uv + vec2(d.x, 0.0));
		float bl = tone(uv + vec2(-d.x, d.y));
		float bc = tone(uv + vec2(0.0, d.y));
		float br = tone(uv + vec2(d.x, d.y));
		float gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
		float gy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
		float edge = smoothstep(0.10, 0.55, length(vec2(gx, gy)));
		edge *= 0.65 + 0.35 * vnoise(u * 0.09 + boil);
		// Hatching: one way for the mid-tones, crossed for the darks, pressed harder
		// the darker it is; the strokes break and wander.
		float t = (tl + tc + tr + ml + mc + mr + bl + bc + br) / 9.0;
		float wander = (vnoise(u * 0.012 + boil * 3.1) - 0.5) * 9.0;
		float a1 = abs(fract((u.x + u.y + wander) / 7.0) - 0.5) * 2.0;
		float a2 = abs(fract((u.x - u.y + wander) / 8.0) - 0.5) * 2.0;
		float broken = 0.55 + 0.45 * vnoise(vec2((u.x + u.y) * 0.3, (u.x - u.y) * 0.012) + boil * 5.0);
		float h1 = (1.0 - smoothstep(0.0, 0.62, a1)) * smoothstep(0.78, 0.30, t) * broken;
		float h2 = (1.0 - smoothstep(0.0, 0.55, a2)) * smoothstep(0.40, 0.08, t) * broken;
		float mark = clamp(edge * 0.85 + h1 * 0.5 + h2 * 0.5, 0.0, 1.0);
		// The drawing gives out toward the margins.
		vec2 e = (SCREEN_UV - 0.5) * vec2(2.0, 2.1);
		float within = 1.0 - smoothstep(0.72, 1.12, length(e) + (fbm(u * 0.01) - 0.5) * 0.3);
		mark *= within;
		vec2 half_w = words.zw * 0.5;
		float clear_of = length(max(abs(u - words.xy - half_w) - half_w, vec2(0.0))) + (vnoise(u * 0.045) - 0.5) * 26.0;
		mark *= mix(1.0, smoothstep(2.0, 52.0, clear_of), step(1.0, words.z));
		// The page: its tooth, its rules, the lamp's pool on it.
		vec3 pg = paper;
		pg *= 1.0 - (fbm(u * 0.006) - 0.5) * 0.09;
		pg -= (vnoise(u * 0.9) - 0.5) * 0.022;
		float r = abs(fract((u.y - 92.0) / 46.0 + 0.5) - 0.5) * 46.0;
		pg = mix(pg, vec3(0.50, 0.60, 0.72), (1.0 - smoothstep(0.4, 1.3, r)) * 0.26);
		vec3 drawn = mix(pg, graphite, mark * 0.88);
		vec2 ld = (SCREEN_UV - vec2(0.44, 0.40)) / vec2(0.74, 0.86);
		float pool = clamp(exp(-dot(ld, ld) * 1.5) * 1.1 * lamp_flicker, 0.0, 1.0);
		drawn *= mix(vec3(0.20, 0.14, 0.10), vec3(1.0, 0.975, 0.92), smoothstep(0.0, 0.85, pool));
		// Where the colour comes through, a wet edge.
		float lip = through * (1.0 - through) * 4.0;
		COLOR = vec4(mix(drawn, live, through) * (1.0 - lip * 0.18), 1.0);
	}
}
