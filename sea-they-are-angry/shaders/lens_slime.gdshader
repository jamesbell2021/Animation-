shader_type canvas_item;
// One splat of slime on the glass (HordeGore.lens, HordeHud._show_lens). It's right up
// against the lens, so it's out of focus, soft at its edges, and works as a lens itself:
// the street behind is bent, blurred and stained by it, more where it lies thicker, light
// gathers along its lower lip, and it shines. A drip or two creep down from it.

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
	float wide = w * mix(1.0, 0.45, k);
	float a = 1.0 - smoothstep(0.0, wide, length(vec2(p.x - x - sin(p.y * 9.0 + own) * 0.012, p.y - 0.5 - down)));
	float b = 1.0 - smoothstep(0.0, w * 1.15, length((p - vec2(x + sin((0.5 + far) * 9.0 + own) * 0.012, 0.5 + far)) * vec2(1.0, 0.75)));
	return max(a * 0.6, b * 0.85);
}

float thick(vec2 p) {
	vec2 q = clamp(p, 0.004, 0.996);
	float h = p.y < 1.0 ? textureLod(sheet, (q + tile) * 0.5, 2.0).r : 0.0;
	h = max(h, drip(p, 0.5 + 0.09 * sin(own * 3.1), run, 0.04));
	h = max(h, drip(p, 0.5 + 0.15 * cos(own * 1.7), run * 0.55, 0.028));
	return h * left;
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y * tall);
	float h = thick(p);
	COLOR = vec4(0.0);
	if (h > 0.02) {
		const float e = 0.011;
		vec2 slope = vec2(thick(p + vec2(e, 0.0)) - thick(p - vec2(e, 0.0)), thick(p + vec2(0.0, e)) - thick(p - vec2(0.0, e)));
		// Never smooth: it's full of skin and bubbles.
		vec2 grain = vec2(texture(noise, p * 1.7 + own).r, texture(noise, p * 1.7 + own + 0.37).r) - 0.5;
		slope += grain * 0.16 * h;
		float bubble = smoothstep(0.60, 0.74, texture(noise, p * 4.5 - own).r) * smoothstep(0.25, 0.5, h);
		float wide = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 bend = slope * vec2(1.0 / max(wide, 0.1), 1.0) * 0.30;
		vec3 through = textureLod(scr, SCREEN_UV - bend, 1.0 + 3.5 * h).rgb;
		// What light there is about here: slime takes it in and gives it out again.
		vec3 about = textureLod(scr, SCREEN_UV, 6.0).rgb;
		float bright = dot(about, vec3(0.3, 0.5, 0.2));
		// The deeper the light goes through it, the more of it but its own colour is lost.
		vec3 own_colour = stain / max(max(stain.r, stain.g), max(stain.b, 0.05));
		float deep = h * 2.1 * (1.0 - 0.45 * bubble);
		vec3 c = through * pow(max(own_colour, vec3(0.04)), vec3(deep)) * 1.12;
		c = mix(c, own_colour * (0.05 + 0.85 * bright), clamp(h * 0.42, 0.0, 0.4));
		vec3 n = normalize(vec3(-slope * 5.0, 1.0));
		// Light gathered along the lower lip, and the upper edge in its own shade.
		float lip = dot(n.xy, normalize(vec2(0.35, 0.94)));
		c *= 1.0 - 0.45 * clamp(-lip, 0.0, 1.0);
		c += own_colour * (0.10 + 0.9 * bright) * clamp(lip, 0.0, 1.0) * 0.55;
		// And wet: a sharp light on it, and a broad one.
		float s = max(dot(n, normalize(vec3(-0.42, -0.62, 0.66))), 0.0);
		c += vec3(0.95, 1.0, 0.92) * (pow(s, 90.0) * 0.85 + pow(s, 14.0) * 0.12 * (0.3 + bright));
		COLOR = vec4(c, smoothstep(0.03, 0.26, h));
	}
}
