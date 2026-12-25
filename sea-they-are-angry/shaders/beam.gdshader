shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// A lamp's beam in damp air, as the light it is: how much of the cone each line of sight
// goes through, up to whatever's solid. So it has no walls and no rim from any side: a
// soft shaft from outside it, and from in it, looking up it, the lamp itself, dazzling.
// Its mesh (Look.beam) is a closed cylinder a metre long, drawn out here to `shape`: its
// radius at the lamp (+Y), its radius at the far end, and its length.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shape = vec3(0.2, 3.0, 10.0);
uniform vec3 beam_color : source_color = vec3(1.0, 0.78, 0.45);
uniform float intensity = 0.35;
// In a storm, the rain shows where it falls through the beam.
global uniform float storm;

const int STEPS = 7;

varying vec3 there;
varying vec3 wp;
varying flat vec3 eye;
varying flat float from_above;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float drift(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	// (A little proud of the round, so its flats don't cut into it.)
	VERTEX.xz *= 1.02 * mix(shape.y, shape.x, VERTEX.y + 0.5);
	VERTEX.y *= shape.z;
	there = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	from_above = smoothstep(0.50, 0.68, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	// Out at the far side of it (the only side drawn), and in at the near.
	vec3 look = wp - CAMERA_POSITION_WORLD;
	float to = length(look);
	look /= to;
	vec3 way = (there - eye) / to;
	float lean = (shape.x - shape.y) / shape.z;
	float round_eye = 0.5 * (shape.x + shape.y) + lean * eye.y;
	float a = dot(way.xz, way.xz) - lean * lean * way.y * way.y;
	float b = 2.0 * (dot(eye.xz, way.xz) - lean * way.y * round_eye);
	float c = dot(eye.xz, eye.xz) - round_eye * round_eye;
	a = abs(a) < 1.0e-6 ? 1.0e-6 : a;
	float d = b * b - 4.0 * a * c;
	if (d <= 0.0) {
		discard;
	}
	float q = -0.5 * (b + (b < 0.0 ? -1.0 : 1.0) * sqrt(d));
	float r0 = q / a;
	float r1 = abs(q) < 1.0e-9 ? r0 : c / q;
	float first = min(r0, r1);
	float last = max(r0, r1);
	// (Nearly along it, a line meets the cone once, and is in it from there or up to there.)
	float from = a > 0.0 ? first : (to > last - 0.05 ? last : -1.0e6);
	if (abs(way.y) > 1.0e-6) {
		from = max(from, ((way.y > 0.0 ? -0.5 : 0.5) * shape.z - eye.y) / way.y);
	}
	from = max(from, 0.0);
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float solid = abs(v.w) < 1.0e-7 ? 1.0e6 : length(v.xyz / v.w);
	to = min(to, solid);
	float len = to - from;
	if (len <= 0.0) {
		discard;
	}
	// The light along it: as strong through the middle however wide it's spread, so
	// thickest near the lamp. Steps go by how wide it is, closer together where it's narrow.
	float ra = max(0.02, 0.5 * (shape.x + shape.y) + lean * (eye.y + way.y * from));
	float rb = max(0.02, 0.5 * (shape.x + shape.y) + lean * (eye.y + way.y * to));
	float k = rb / ra;
	bool even = abs(k - 1.0) < 0.02;
	float weigh = even ? 1.0 / ra : log(k) / (rb - ra);
	float sum = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float u = (float(i) + 0.5) / float(STEPS);
		float r = even ? mix(ra, rb, u) : ra * pow(k, u);
		float t = from + len * (even ? u : (r - ra) / (rb - ra));
		vec3 p = eye + way * t;
		float y = 0.5 - p.y / shape.z;
		float along = 1.0 - smoothstep(0.0, 2.0, y);
		float core = max(0.0, 1.0 - dot(p.xz, p.xz) / (r * r));
		// Mist going through it.
		vec3 at = CAMERA_POSITION_WORLD + look * t;
		float mist = 0.62 + 0.76 * drift(at * 0.45 + vec3(TIME * 0.22, -TIME * 0.06, TIME * 0.11));
		// (From overhead what's near the lens is left out: a beam going by under it would be
		// a veil over the whole picture.)
		float clear = mix(1.0, smoothstep(9.0, 24.0, t), from_above);
		sum += along * along * core * mist * clear * (1.0 - smoothstep(0.80, 1.0, y));
	}
	sum *= 1.7 * len * weigh / float(STEPS);
	// Rain coming down through it, lit: shells of thin streaks round the eye, each as
	// bright as the light is where it falls.
	float rain = 0.0;
	if (storm > 0.0) {
		float flat_way = max(length(look.xz), 0.08);
		float around = atan(look.x, look.z);
		for (int i = 0; i < 5; i++) {
			float off = 2.6 * pow(1.62, float(i));
			float t = off / flat_way;
			if (t < from || t > to) {
				continue;
			}
			vec3 p = eye + way * t;
			float y = 0.5 - p.y / shape.z;
			float r = max(mix(shape.x, shape.y, y), 0.02);
			float lit = max(0.0, 1.0 - dot(p.xz, p.xz) / (r * r)) * (1.0 - smoothstep(0.80, 1.0, y));
			float across = around * off / 0.05 + float(i) * 3.7;
			float h = hash(vec2(floor(across), float(i)));
			float fall = (CAMERA_POSITION_WORLD.y + look.y * t + TIME * (17.0 + 6.0 * h)) / 2.4 + h * 19.0;
			float side = fract(across) - 0.5;
			float s = fract(fall);
			rain += step(0.72, hash(vec2(floor(across), floor(fall)))) * exp(-side * side * 46.0) * smoothstep(0.0, 0.04, s) * (1.0 - smoothstep(0.04, 0.34, s)) * lit * (1.0 - 0.13 * float(i));
		}
		rain *= storm * 3.2;
	}
	ALBEDO = beam_color * intensity * (min(sum, 9.0) + rain);
	ALPHA = 1.0;
}
