shader_type canvas_item;
// One splat of slime on the glass (HordeGore.lens, HordeHud._show_lens). It's right up
// against the lens, so it's far out of focus: soft at its edges, and a lens itself. The
// street shows through it bent, blurred and stained, more where it lies thicker; light
// gathers along its lower lip; and a drip or two creep down from it.

uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
// Four splats in a sheet (tools/make_lens_splats.py): how thick it lies.
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 stain = vec3(0.3, 0.4, 0.15);
// Which of the four, and a number of its own.
uniform vec2 tile = vec2(0.0);
uniform float own = 0.0;
// The rect is `tall` times as high as it is wide; the splat is the square at its top.
uniform float tall = 1.0;
// How far the drip has run (in widths of the rect), and how much of it is left.
uniform float run = 0.0;
uniform float left = 1.0;

float drip(vec2 p, float x, float far, float w) {
	float down = clamp(p.y - 0.5, 0.0, far);
	float k = down / max(far, 0.001);
	// Broad where it leaves the heap, a film where it's run, and a bead at the end of it.
	float wide = w * mix(1.7, 0.5, smoothstep(0.0, 0.5, k));
	float a = 1.0 - smoothstep(0.0, wide, length(vec2(p.x - x - sin(p.y * 9.0 + own + x * 20.0) * 0.016, p.y - 0.5 - down)));
	float b = 1.0 - smoothstep(0.0, w * 1.05, length((p - vec2(x + sin((0.5 + far) * 9.0 + own + x * 20.0) * 0.016, 0.5 + far)) * vec2(1.0, 0.62)));
	return max(a * mix(0.42, 0.16, k), b * 0.6);
}

float thick(vec2 p) {
	vec2 q = clamp(p, 0.02, 0.98);
	vec2 edge = smoothstep(vec2(0.0), vec2(0.1), p) * smoothstep(vec2(0.0), vec2(0.1), 1.0 - p);
	vec2 at = (q + tile) * 0.5;
	// The heap of it, and the thin skirt that ran out from that.
	float h = (textureLod(sheet, at, 3.7).r * 0.75 + textureLod(sheet, at, 2.4).r * 0.35) * edge.x * edge.y;
	// (Three of them, none from the middle, no two as long.)
	h = max(h, drip(p, 0.38 + 0.05 * sin(own * 3.1), run * 0.62, 0.042));
	h = max(h, drip(p, 0.58 + 0.04 * cos(own * 1.7), run, 0.05));
	h = max(h, drip(p, 0.68 + 0.03 * sin(own * 2.3), run * 0.34, 0.032));
	return h * left;
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y * tall);
	float h = thick(p);
	COLOR = vec4(0.0);
	if (h > 0.012) {
		const float e = 0.022;
		vec2 slope = vec2(thick(p + vec2(e, 0.0)) - thick(p - vec2(e, 0.0)), thick(p + vec2(0.0, e)) - thick(p - vec2(0.0, e)));
		// Never smooth: it's full of skin and bubbles.
		vec2 grain = vec2(texture(noise, p * 0.9 + own).r, texture(noise, p * 0.9 + own + 0.37).r) - 0.5;
		slope += grain * 0.20 * h;
		float wide = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 bend = slope * vec2(1.0 / max(wide, 0.1), 1.0) * 0.26;
		vec3 through = textureLod(scr, SCREEN_UV - bend, 2.2 + 2.4 * h).rgb;
		// What light there is about here: slime takes some in and gives it out again.
		vec3 about = textureLod(scr, SCREEN_UV - bend, 6.0).rgb;
		float bright = dot(about, vec3(0.3, 0.5, 0.2));
		// A stain, not a paint: its own colour, with some of what comes through kept.
		vec3 tint = stain / max(dot(stain, vec3(0.3, 0.5, 0.2)), 0.03);
		tint = mix(vec3(1.0), min(tint, vec3(2.2)), 0.62);
		float deep = smoothstep(0.0, 0.8, h);
		vec3 c = through * mix(vec3(1.0), tint * 0.60, deep);
		c += tint * (0.006 + 0.20 * bright) * deep;
		vec3 n = normalize(vec3(-slope * 4.0, 1.0));
		float lip = dot(n.xy, normalize(vec2(0.35, 0.94)));
		c *= 1.0 - 0.40 * clamp(-lip, 0.0, 1.0);
		c += tint * (0.015 + 0.42 * bright) * clamp(lip, 0.0, 1.0) * 0.6;
		// And wet: a soft light on it, small where it's thick.
		float s = max(dot(n, normalize(vec3(-0.42, -0.62, 0.66))), 0.0);
		c += vec3(0.95, 1.0, 0.92) * (pow(s, 60.0) * 0.30 + pow(s, 12.0) * 0.07) * (0.25 + 1.6 * bright);
		COLOR = vec4(c, smoothstep(0.012, 0.24, h) * 0.96);
	}
}
