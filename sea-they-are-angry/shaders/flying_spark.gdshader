shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Sparks, embers and burning scraps (FX, HordeFx, HordeGore): a card turned to the eye
// along the way each flies, a thin hot line in a little glow, white where it's hottest and
// going to a dull red as it cools and slows.

// Half its width close to (m), its length, and how much wider it is for each metre off.
uniform float thick = 0.004;
uniform float longer = 0.14;
uniform float far_off = 0.0006;
instance uniform float heat = 3.0;

varying float cool;
varying flat float odd;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float off = max(length(to), 0.01);
	to /= off;
	float size = max(length(MODEL_MATRIX[1].xyz), 0.0001);
	vec3 along = MODEL_MATRIX[1].xyz / size;
	vec3 across = cross(along, to);
	float turned = length(across);
	across = turned > 0.02 ? across / turned : normalize(cross(vec3(0.31, 0.9, 0.31), to));
	cool = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float wide = max(thick, off * far_off);
	float tall = max(longer * mix(1.0, 0.35, cool), 2.4 * wide);
	vec3 up = cross(to, across) * 2.0 * wide + along * tall;
	// (Four times as wide as the line in it: the rest is its glow.)
	vec3 p = at + (across * VERTEX.x * 8.0 * wide + up * VERTEX.y) * size;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	odd = fract(float(INSTANCE_ID) * 0.61803);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0) * 4.0;
	float s = clamp(UV.y, 0.0, 1.0);
	// Bright at the head, and drawn out to nothing behind.
	float ends = smoothstep(0.0, 0.08, s) * pow(1.0 - s, 1.7) * 1.7;
	x /= mix(1.0, 0.22, smoothstep(0.05, 0.9, s));
	float line = exp(-x * x * 1.6);
	float glow = exp(-x * x * 0.35) * 0.16;
	float flick = 0.75 + 0.25 * sin(TIME * (31.0 + 23.0 * odd) + odd * 40.0);
	vec3 c = mix(COLOR.rgb, COLOR.rgb * vec3(1.0, 0.38, 0.14), cool);
	c = mix(c, vec3(1.0, 0.93, 0.78), line * (1.0 - cool) * 0.7);
	ALBEDO = c * heat * COLOR.a * (line + glow) * ends * flick * (1.0 - smoothstep(0.94, 1.0, abs(UV.x * 2.0 - 1.0)));
}
