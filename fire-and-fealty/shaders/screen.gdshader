shader_type canvas_item;
// Puts the 3D picture on the screen, blown up with hard pixels if it was drawn smaller. If the player likes, it goes
// through the console's video output on the way: 15-bit colour with an ordered dither, and the dark gaps between the
// lines of an old television. The dither stays put while the picture slides under it, so it twinkles in a turn.
uniform sampler2D view : filter_nearest, repeat_disable;
uniform sampler2D view_smooth : filter_linear, repeat_disable;   // the same picture again
uniform vec2 res = vec2(640.0, 360.0);  // how many of the view's pixels the window shows: not always a whole number
uniform bool finer = false;             // drawn twice the size of the window, so each of its pixels is four averaged
uniform float dither = 0.0;
uniform float scanlines = 0.0;
uniform float tv_lines = 240.0;         // how many of those lines, which needn't be how many the picture has

const mat4 BAYER = mat4(
	vec4(-4.0, 0.0, -3.0, 1.0),
	vec4(2.0, -2.0, 3.0, -1.0),
	vec4(-3.0, 1.0, -4.0, 0.0),
	vec4(3.0, -1.0, 2.0, -2.0));

void fragment() {
	vec2 px = floor(UV * res);
	// The middle of a window pixel is the corner where its four meet, so one blended reading there is their average.
	vec3 c = finer ? texture(view_smooth, UV * res / vec2(textureSize(view, 0))).rgb : texelFetch(view, ivec2(px), 0).rgb;
	ivec2 b = ivec2(px) % 4;
	if (dither > 0.0) {
		c = floor(clamp(c * 255.0 + BAYER[b.y][b.x] * dither, 0.0, 255.0) / 8.0) / 31.0;
	}
	float line = fract(UV.y * tv_lines);
	c *= 1.0 - scanlines * 0.35 * smoothstep(0.55, 1.0, abs(line - 0.5) * 2.0);
	COLOR = vec4(c, 1.0);
}
