shader_type canvas_item;
// One splat of slime on the glass (HordeGore.lens, HordeHud._show_lens): thin, wet and half
// clear. The street behind is bent and stained by it, its edge is dark, and the light
// catches the ridges. A drip or two creep down from it.

uniform sampler2D scr : hint_screen_texture, filter_linear;
// Four splats in a sheet (tools/make_lens_splats.py): how thick it lies.
uniform sampler2D sheet : filter_linear, repeat_disable;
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
	float h = p.y < 1.0 ? texture(sheet, (q + tile) * 0.5).r : 0.0;
	h = max(h, drip(p, 0.5 + 0.09 * sin(own * 3.1), run, 0.03));
	h = max(h, drip(p, 0.5 + 0.15 * cos(own * 1.7), run * 0.55, 0.02));
	return h * left;
}

void fragment() {
	vec2 p = vec2(UV.x, UV.y * tall);
	float h = thick(p);
	COLOR = vec4(0.0);
	if (h > 0.05) {
		const float e = 0.006;
		vec2 slope = vec2(thick(p + vec2(e, 0.0)) - thick(p - vec2(e, 0.0)), thick(p + vec2(0.0, e)) - thick(p - vec2(0.0, e)));
		float body = smoothstep(0.08, 0.2, h);
		vec3 through = texture(scr, SCREEN_UV - slope * 0.05).rgb;
		vec3 c = mix(through * (stain * 1.3 + 0.1), stain * 0.32, clamp(h * 0.85, 0.0, 0.62));
		c *= mix(0.55, 1.0, smoothstep(0.1, 0.42, h));
		vec3 n = normalize(vec3(-slope * 3.2, 1.0));
		float shine = pow(max(dot(n, normalize(vec3(-0.45, -0.7, 0.62))), 0.0), 26.0);
		c += vec3(0.75, 0.85, 0.8) * shine * 0.55;
		COLOR = vec4(c, body * 0.92);
	}
}
