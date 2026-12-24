shader_type canvas_item;
// The console's video output: 15-bit colour with an ordered dither, blown up with hard pixels,
// and, if the player likes, the dark gaps between the lines of an old television.
uniform sampler2D view : filter_nearest, repeat_disable;
uniform vec2 res = vec2(480.0, 270.0);
uniform float dither = 1.0;
uniform float scanlines = 0.0;

const mat4 BAYER = mat4(
	vec4(-4.0, 0.0, -3.0, 1.0),
	vec4(2.0, -2.0, 3.0, -1.0),
	vec4(-3.0, 1.0, -4.0, 0.0),
	vec4(3.0, -1.0, 2.0, -2.0));

void fragment() {
	vec2 px = floor(UV * res);
	vec3 c = texture(view, (px + 0.5) / res).rgb;
	ivec2 b = ivec2(px) % 4;
	c = floor(clamp(c * 255.0 + BAYER[b.y][b.x] * dither, 0.0, 255.0) / 8.0) / 31.0;
	float line = fract(UV.y * res.y);
	c *= 1.0 - scanlines * 0.35 * smoothstep(0.55, 1.0, abs(line - 0.5) * 2.0);
	COLOR = vec4(c, 1.0);
}
