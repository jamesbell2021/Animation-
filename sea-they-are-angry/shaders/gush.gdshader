shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// A gout of slime in the air (HordeGore): one ragged sheet of it, thrown the way the blow
// went, from a picture of four (art/source/textures/build_gush.py). It's stretched as it
// goes, opens into holes, hangs in strings, and is gobbets by the time it comes down.

uniform sampler2D gouts : filter_linear_mipmap, repeat_disable;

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
	// Flat to the eye, its foot where it is and the rest of it on the way it's going. (Come
	// straight at the eye it's a splat, not a line.)
	vec3 up = cross(to, across);
	vec3 p = at + (across * VERTEX.x + up * (VERTEX.y + 0.36) * mix(0.62, 1.0, turned)) * size;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	side = (VIEW_MATRIX * vec4(across, 0.0)).xyz;
	high = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float odd = fract(sin(float(INSTANCE_ID) * 12.9898 + dot(at.xz, vec2(3.1, 7.7))) * 43758.5453);
	float k = floor(odd * 3.999);
	cell = vec2(mod(k, 2.0), floor(k * 0.5));
	flip = step(0.5, fract(odd * 17.0));
	age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	// (Not across the eye's own nose.)
	near = smoothstep(0.6, 2.0, off);
}

void fragment() {
	vec4 s = texture(gouts, (cell + clamp(vec2(mix(UV.x, 1.0 - UV.x, flip), UV.y), 0.004, 0.996)) * 0.5);
	float cut = mix(0.04, 0.80, pow(age, 0.8));
	float a = smoothstep(cut, cut + 0.10, s.a);
	if (a < 0.02) {
		discard;
	}
	vec2 n = s.rg * 2.0 - 1.0;
	n.x = mix(n.x, -n.x, flip);
	NORMAL = normalize(side * n.x + high * n.y + vec3(0.0, 0.0, sqrt(max(0.05, 1.0 - dot(n, n)))));
	// Light through the thin of it, and murk where it's thick.
	vec3 c = mix(COLOR.rgb, vec3(1.0, 0.98, 0.70) * dot(COLOR.rgb, vec3(0.3, 0.6, 0.1)), 0.38);
	ALBEDO = c * mix(1.0, 0.44, s.b);
	ROUGHNESS = 0.10;
	SPECULAR = 0.65;
	ALPHA = a * mix(0.62, 0.98, smoothstep(0.1, 0.5, s.b)) * min(COLOR.a * 1.4, 1.0) * near;
}
