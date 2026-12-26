shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// A gob of slime in the air (HordeGore, FX.gush), going the way the blow went, from a
// picture of four (art/source/textures/build_gush.py). What's in the picture is how much of
// it there is everywhere: that's cut off higher and higher as it goes, so it's a torn sheet
// that opens in holes, hangs together by strings, and is gobbets by the time it comes down.
// Wherever it's cut its edge is rounded, as a drop's is.

uniform sampler2D gouts : filter_linear_mipmap, repeat_disable;

// (SLOPE in build_gush.py.)
const float SLOPE = 5.0;

varying flat vec2 cell;
varying flat float flip;
varying float age;
varying vec3 side;
varying vec3 high;
varying float near;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float off = max(length(to), 0.01);
	to /= off;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 along = MODEL_MATRIX[1].xyz / max(size, 0.0001);
	vec3 across = cross(along, to);
	float turned = length(across);
	across = turned > 0.03 ? across / turned : normalize(cross(vec3(0.31, 0.9, 0.31), to));
	// Flat to the eye and along the way it's going, drawn out as it goes. (Come straight at
	// the eye it's as long as it's wide.)
	vec3 up = cross(to, across);
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float long = mix(0.72, mix(1.0, 1.35, age), turned);
	vec3 p = at + (across * VERTEX.x * mix(0.94, 0.80, age * turned) + up * VERTEX.y * long) * size;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	side = (VIEW_MATRIX * vec4(across, 0.0)).xyz;
	high = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// (anim_offset, thrown for each as it's let go: which of the four it is, and which way over.)
	float odd = fract(INSTANCE_CUSTOM.z + float(INSTANCE_ID) * 0.61803);
	float k = floor(odd * 3.999);
	cell = vec2(mod(k, 2.0), floor(k * 0.5));
	flip = step(0.5, fract(odd * 17.0));
	// (Not across the eye's own nose.)
	near = smoothstep(0.6, 2.0, off);
}

void fragment() {
	vec4 s = texture(gouts, (cell + clamp(vec2(mix(UV.x, 1.0 - UV.x, flip), UV.y), 0.004, 0.996)) * 0.5);
	float left = s.a - mix(0.15, 0.80, pow(age, 0.8));
	if (left < 0.002) {
		discard;
	}
	// How far it stands up here, and which way that slopes.
	float stands = sqrt(left);
	vec2 n = (s.rg * 2.0 - 1.0) * SLOPE * 0.11 / max(stands, 0.06);
	n.x = mix(n.x, -n.x, flip);
	NORMAL = normalize(side * n.x + high * n.y + vec3(0.0, 0.0, 1.0));
	float thick = smoothstep(0.0, 0.45, left);
	// Light comes through the thin of it; where it's thick it's murk, with clots in it.
	vec3 c = mix(COLOR.rgb, vec3(1.12, 0.98, 0.55) * dot(COLOR.rgb, vec3(0.3, 0.6, 0.1)), 0.52);
	ALBEDO = c * mix(0.66, 0.27, thick) * (0.60 + 0.8 * s.b);
	BACKLIGHT = c * mix(0.46, 0.12, thick);
	ROUGHNESS = 0.11;
	SPECULAR = 0.62;
	ALPHA = smoothstep(0.0, 0.035, left) * mix(0.58, 0.97, smoothstep(0.02, 0.28, left)) * min(COLOR.a * 1.4, 1.0) * near;
}
