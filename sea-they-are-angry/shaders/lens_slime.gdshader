shader_type canvas_item;
// One splat of slime on the glass (HordeGore.lens, HordeHud._show_lens). It's right up
// against the lens, so it's soft at its edges, and a lens itself: the street shows through
// it bent, blurred and stained, more where it lies thicker. Light gathers along its lower
// lip, and from the heaviest of it a bead or two run down the glass, with a film behind.

uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
// Four splats in a sheet (tools/make_lens_splats.py). Red: how thick it lies. For each
// column, green: how far down the bead there starts from; blue: how near it's the middle
// of one (nothing: none runs there).
uniform sampler2D sheet : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 stain = vec3(0.3, 0.4, 0.15);
// Which of the four, and a number of its own.
uniform vec2 tile = vec2(0.0);
uniform float own = 0.0;
// The rect is `tall` times as high as it is wide; the splat is the square at its top.
uniform float tall = 1.0;
// How far the longest bead has run (in widths of the rect), and how much is left of it all.
uniform float run = 0.0;
uniform float left = 1.0;

float thick(vec2 p) {
	vec2 q = clamp(p, 0.004, 0.996);
	float h = textureLod(sheet, (q + tile) * 0.5, 0.0).r;
	// (A bead never runs quite straight.)
	float x = clamp(p.x + (sin(p.y * 5.0 + own) + 0.4 * sin(p.y * 13.0 + own * 2.0)) * 0.008, 0.004, 0.996);
	vec2 from = textureLod(sheet, (vec2(x, 0.5) + tile) * 0.5, 0.0).gb;
	if (from.g > 0.004) {
		// No two of them as far.
		float far = run * (0.25 + 0.75 * fract(sin(from.r * 61.0 + own) * 43.7));
		float down = p.y - from.r;
		float aside = -log(max(from.g, 0.001));
		float k = clamp(down / max(far, 0.02), 0.0, 1.0);
		float film = exp(-aside * mix(0.8, 1.9, k)) * smoothstep(-0.03, 0.03, down) * (1.0 - smoothstep(far - 0.03, far + 0.01, down)) * mix(0.42, 0.24, k);
		float y = (down - far) / 0.045;
		float bead = exp(-(aside * 0.75 + y * y * (y > 0.0 ? 1.4 : 0.6))) * 0.62 * smoothstep(0.02, 0.10, far);
		h = max(h, max(film, bead));
	}
	return h * left;
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y * tall);
	float h = thick(p);
	COLOR = vec4(0.0);
	if (h > 0.01) {
		const float e = 0.010;
		vec2 slope = vec2(thick(p + vec2(e, 0.0)) - h, thick(p + vec2(0.0, e)) - h) / e;
		slope = clamp(slope * 0.05, vec2(-1.0), vec2(1.0));
		// Never smooth: it's full of skin and bubbles.
		vec2 grain = vec2(textureLod(noise, p * 0.7 + own, 1.0).r, textureLod(noise, p * 0.7 + own + 0.37, 1.0).r) - 0.5;
		slope += grain * 0.35 * h;
		float wide = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 bend = slope * vec2(1.0 / max(wide, 0.1), 1.0) * 0.07;
		vec3 through = textureLod(scr, SCREEN_UV - bend, 1.4 + 2.8 * smoothstep(0.0, 0.5, h)).rgb;
		// What light there is about here: slime takes some in and gives it out again.
		vec3 about = textureLod(scr, SCREEN_UV - bend * 0.5, 6.0).rgb;
		float bright = dot(about, vec3(0.3, 0.5, 0.2));
		// A stain, not a paint: it takes light away, its own colour least.
		vec3 tint = stain / max(max(stain.r, stain.g), max(stain.b, 0.02));
		tint = mix(tint, tint * tint, 0.45);
		float deep = smoothstep(0.0, 0.9, h);
		vec3 c = through * mix(vec3(1.0), tint * 0.55, deep);
		c += tint * bright * 0.13 * deep;
		vec3 n = normalize(vec3(-slope * 1.7, 1.0));
		float lip = dot(n.xy, normalize(vec2(0.25, 0.97)));
		c += tint * bright * 0.55 * max(lip, 0.0);
		c *= 1.0 - 0.40 * max(-lip, 0.0);
		// And wet: a small light on it where it's thick, a soft one round that.
		float s = max(dot(n, normalize(vec3(-0.35, -0.60, 0.72))), 0.0);
		c += vec3(1.0, 1.0, 0.92) * (pow(s, 80.0) * 0.8 + pow(s, 12.0) * 0.08) * smoothstep(0.10, 0.45, h) * (0.08 + 1.0 * bright);
		COLOR = vec4(c, smoothstep(0.01, 0.40, h) * 0.94);
	}
}
