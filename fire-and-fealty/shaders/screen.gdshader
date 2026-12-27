shader_type canvas_item;
// Puts the 3D picture on the screen, blown up if it was drawn smaller: blended, or in hard squares if they were asked for. If the player likes, it goes
// through the console's video output on the way: 15-bit colour with an ordered dither, and the dark gaps between the
// lines of an old television. The dither stays put while the picture slides under it, so it twinkles in a turn.
uniform sampler2D view : filter_nearest, repeat_disable;
uniform sampler2D view_smooth : filter_linear, repeat_disable;   // the same picture again
uniform vec2 res = vec2(640.0, 360.0);  // how many of the view's pixels the window shows: not always a whole number
uniform bool finer = false;             // drawn twice the size of the window, so each of its pixels is four averaged
uniform bool soft = false;              // drawn smaller than the window, and to be blended up to its size
uniform float dither = 0.0;
uniform float scanlines = 0.0;
uniform float tv_lines = 240.0;         // how many of those lines, which needn't be how many the picture has

const mat4 BAYER = mat4(
	vec4(-4.0, 0.0, -3.0, 1.0),
	vec4(2.0, -2.0, 3.0, -1.0),
	vec4(-3.0, 1.0, -4.0, 0.0),
	vec4(3.0, -1.0, 2.0, -2.0));

// Catmull-Rom: the four nearest pixels each way, weighted so that edges stay crisp where plain blending would smear
// them. The middle two are read together, between the pixels, so it takes five readings and not sixteen.
vec3 enlarged(vec2 at, vec2 size) {
	vec2 mid = floor(at - 0.5) + 0.5;
	vec2 f = at - mid;
	vec2 before = f * (-0.5 + f * (1.0 - 0.5 * f));
	vec2 here = 1.0 + f * f * (-2.5 + 1.5 * f);
	vec2 next = f * (0.5 + f * (2.0 - 1.5 * f));
	vec2 after = f * f * (-0.5 + 0.5 * f);
	vec2 inner = here + next;
	vec2 a = (mid - 1.0) / size, b = (mid + next / inner) / size, d = (mid + 2.0) / size;
	vec4 sum = vec4(texture(view_smooth, b).rgb, 1.0) * inner.x * inner.y;
	sum += vec4(texture(view_smooth, vec2(a.x, b.y)).rgb, 1.0) * before.x * inner.y;
	sum += vec4(texture(view_smooth, vec2(d.x, b.y)).rgb, 1.0) * after.x * inner.y;
	sum += vec4(texture(view_smooth, vec2(b.x, a.y)).rgb, 1.0) * inner.x * before.y;
	sum += vec4(texture(view_smooth, vec2(b.x, d.y)).rgb, 1.0) * inner.x * after.y;
	return clamp(sum.rgb / sum.a, 0.0, 1.0);
}

void fragment() {
	vec2 px = floor(UV * res);
	vec2 size = vec2(textureSize(view, 0));
	// The middle of a window pixel is the corner where its four meet, so one blended reading there is their average.
	vec3 c = finer ? texture(view_smooth, UV * res / size).rgb : (soft ? enlarged(UV * res, size) : texelFetch(view, ivec2(px), 0).rgb);
	ivec2 b = ivec2(px) % 4;
	if (dither > 0.0) {
		c = floor(clamp(c * 255.0 + BAYER[b.y][b.x] * dither, 0.0, 255.0) / 8.0) / 31.0;
	}
	float line = fract(UV.y * tv_lines);
	c *= 1.0 - scanlines * 0.35 * smoothstep(0.55, 1.0, abs(line - 0.5) * 2.0);
	COLOR = vec4(c, 1.0);
}
