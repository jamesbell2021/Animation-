shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The whole screen as it would have come off a VHS tape and out of a television (Tape puts
// it over everything). A recorder kept a picture's brightness rather soft and its colour very
// soft indeed, a little late and a little low: so the two go their own ways here, and are put
// together again at the end, with what the tape and the tube did to them.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float worn = 0.0;               // 0 a good tape, 1 one that's been hired out for years
uniform int beat = 0;                   // which picture this is, twenty-five to the second
uniform float clock = 0.0;              // seconds
uniform vec2 track = vec2(-1.0, 0.0);   // where the tracking's out (0 the top, 1 the foot), how badly
uniform float settle = 0.0;             // 1 as it starts, and down to 0 as it steadies
uniform float still = 0.0;              // 1 while it's paused

float rnd(int a, int b, int c) {
	uint h = uint(a) * 374761393u + uint(b) * 668265263u + uint(c) * 2246822519u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h ^= h >> 16u;
	return float(h & 0xFFFFFFu) / 16777216.0;
}

// Noise the way a tape has it: in dashes along the line, `len` long. -0.5 to 0.5.
float dashes(float x, int row, int t, float len) {
	float p = x / len;
	int i = int(floor(p));
	float f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(rnd(i, row, t), rnd(i + 1, row, t), f) - 0.5;
}

float bright(vec2 at) {
	return dot(textureLod(screen, at, 0.0).rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 size = 1.0 / px;
	vec2 at = FRAGCOORD.xy;
	// One of a television's 576 lines, in our pixels: everything's measured in those, so that
	// it looks the same in any window.
	float unit = size.y / 576.0;
	int row = int(at.y / unit);
	float down = at.y / size.y;

	// ---- where each line starts ----
	float slip = (rnd(row, 7, beat) - 0.5) * mix(0.5, 1.5, worn);
	slip += sin(down * 23.0 + clock * 2.3) * sin(down * 7.0 - clock * 1.1) * mix(0.35, 1.3, worn);
	// The top of the picture leans, and never quite settles.
	float top = max(0.0, 1.0 - down / 0.045);
	slip += top * top * mix(3.0, 15.0, worn) * (0.7 + 0.3 * sin(clock * 3.1) + 0.25 * sin(clock * 7.7));
	// The recorder changes from one head to the other in the last few lines.
	float foot = smoothstep(1.0 - 0.014, 1.0, down);
	slip += foot > 0.0 ? 9.0 + 46.0 * foot + 16.0 * rnd(row, 3, beat) : 0.0;
	// Tracking: a band that's come away from the rest.
	float band = track.y * smoothstep(0.055, 0.0, abs(down - track.x));
	band = max(band, still * 0.75 * smoothstep(0.018, 0.0, abs(down - 0.955)));
	slip += band * ((rnd(row / 2, 5, beat) - 0.3) * 34.0 + 12.0 * sin(down * 160.0 + clock * 9.0));
	slip += settle * settle * (46.0 * sin(down * 8.0 + clock * 21.0) + (rnd(row / 3, 9, beat) - 0.5) * 40.0);
	vec2 uv = SCREEN_UV + vec2(slip * unit * px.x, 0.0);

	// ---- brightness ----
	float soft = unit * mix(0.8, 1.25, worn) * px.x;
	float y = bright(uv) * 0.36
		+ (bright(uv - vec2(soft, 0.0)) + bright(uv + vec2(soft, 0.0))) * 0.24
		+ (bright(uv - vec2(soft * 2.0, 0.0)) + bright(uv + vec2(soft * 2.0, 0.0))) * 0.08;
	// It was sharpened up again on the way out, so edges have a pale line by them and a dark
	// one, and a ghost of themselves a little to the right.
	float wide = dot(textureLod(screen, uv, 2.6).rgb, vec3(0.299, 0.587, 0.114));
	y += (y - wide) * mix(0.55, 0.4, worn);
	y -= (bright(uv - vec2(5.0 * unit * px.x, 0.0)) - wide) * 0.11;

	// ---- colour ----
	vec2 late = vec2(mix(4.2, 8.5, worn), 1.6) * unit * px;
	float run = unit * mix(3.6, 5.6, worn) * px.x;
	vec2 hue = vec2(0.0);
	float all = 0.0;
	for (int i = -3; i <= 3; i++) {
		float k = exp(-float(i * i) / 5.0);
		vec3 c = textureLod(screen, uv - late + vec2(float(i) * run, 0.0), 2.0).rgb;
		float cy = dot(c, vec3(0.299, 0.587, 0.114));
		hue += vec2(c.b - cy, c.r - cy) * k;
		all += k;
	}
	hue /= all;

	// ---- the tape's own noise: most of it in the dark, and in the colour ----
	float hiss = dashes(at.x, row, beat, unit * 2.0) * 0.62 + dashes(at.x, row / 2, beat + 91, unit * 8.0) * 0.38;
	y += hiss * mix(0.075, 0.14, worn) * (1.0 - 0.6 * clamp(y, 0.0, 1.0));
	hue += vec2(dashes(at.x, row / 3, beat + 17, unit * 24.0), dashes(at.x, row / 3, beat + 53, unit * 24.0)) * mix(0.05, 0.12, worn);
	// Where the tape's lost its coat: a white dash with a tail.
	float gone = mix(0.0004, 0.0045, worn) + band * 0.05 + settle * 0.03;
	if (rnd(row / 2, 23, beat) < gone) {
		float along = at.x - rnd(row / 2, 29, beat) * size.x;
		float len = unit * (10.0 + 60.0 * rnd(row / 2, 31, beat));
		y = mix(y, 1.0, step(0.0, along) * smoothstep(len, 0.0, along) * 0.8);
	}
	float snow = smoothstep(0.02, 0.30, dashes(at.x, row, beat + 7, unit * 3.4));
	float lost = max(band, foot * 0.7);
	y = mix(y, snow * 0.85, lost * 0.7);
	hue *= 1.0 - lost * 0.85;

	// ---- and out of the television ----
	// Black was never black, white didn't go far, and reds were too red.
	y = 0.04 + clamp(y, 0.0, 1.08) * 0.97;
	hue *= mix(1.22, 1.0, worn);
	vec3 col = vec3(y + hue.y * 1.03, y - 0.194 * hue.x - 0.509 * hue.y, y + hue.x);
	// Bright things light up the glass round them.
	col += max(textureLod(screen, uv, 4.5).rgb - 0.3, vec3(0.0)) * 0.13;
	// The lines the picture's drawn in: a whole number of our pixels each, or they'd beat.
	float rows = max(2.0, round(size.y / 288.0));
	float gap = 0.5 - 0.5 * cos(6.2832 * mod(floor(at.y), rows) / rows);
	col *= 1.0 - gap * 0.17 * (1.0 - 0.55 * clamp(y, 0.0, 1.0));
	// The tube: darker to its edges, with round corners.
	vec2 off = (at * px - 0.5) * 2.0;
	col *= 1.0 - 0.17 * dot(off * off, off * off) * 0.5;
	float round_by = 0.05 * size.y;
	vec2 q = abs(at - size * 0.5) - size * 0.5 + round_by;
	col *= 1.0 - smoothstep(-2.0, 0.5, length(max(q, vec2(0.0))) - round_by);
	COLOR = vec4(col, 1.0);
}
