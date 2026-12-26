shader_type spatial;
// The sea where something's coming up out of it (Churn): it heaves in domes, each of which
// swells, bursts white and spreads; the froth of them all runs together and is torn about;
// and between, there's a sick light down in the water. A sheet that rides the waves under it.
render_mode cull_disabled, depth_draw_never;

// How hard it's boiling (0 to 1), and how much of the froth it made still lies there.
uniform float on : hint_range(0.0, 1.0) = 0.0;
uniform float froth : hint_range(0.0, 1.0) = 0.0;
// Half its length and half its width, in metres.
uniform vec2 half_size = vec2(3.0, 1.4);
uniform float sea_y = -0.35;
uniform float odd = 0.0;
// How much of the fog's own light its froth catches.
uniform float in_fog = 0.0;
// Another sea than waves.gdshaderinc's (w 1): how high it stands at the middle of it, and how
// it slopes there, along x and z.
uniform vec4 lies = vec4(0.0);
uniform sampler2D foam_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 foam : source_color = vec3(0.56, 0.61, 0.61);
uniform vec3 deep : source_color = vec3(0.012, 0.035, 0.040);
uniform vec3 sick : source_color = vec3(0.10, 0.58, 0.36);

varying vec2 spot;
varying float risen;
varying vec3 upward;

#include "res://shaders/waves.gdshaderinc"
#include "res://shaders/shore.gdshaderinc"

// Water shouldered up from under, in cells `size` across, each going off again and again in
// its own time and never twice in the same spot. x, how high it stands; y, the white of it
// bursting; z, the ring that runs out from it.
vec3 heave(vec2 p, float size, float rate, float s) {
	vec2 g = p / size;
	vec2 c = floor(g);
	vec3 best = vec3(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cc = c + vec2(float(x), float(y));
			float h = sea_hash(cc + s);
			float t = TIME * rate * (0.75 + 0.5 * h) + h * 19.0;
			float n = floor(t);
			float a = fract(t);
			vec2 o = vec2(sea_hash(cc + vec2(n * 1.7, s)), sea_hash(cc.yx + vec2(n * 2.3 + s, 3.1)));
			float d = length(g - cc - o);
			float grow = smoothstep(0.0, 0.42, a);
			float r = mix(0.16, 0.60, grow);
			float up = max(0.0, 1.0 - d * d / (r * r));
			float dome = grow * (1.0 - smoothstep(0.42, 0.60, a)) * up * (1.5 - 0.5 * up);
			float gone = smoothstep(0.42, 0.50, a) * (1.0 - smoothstep(0.52, 0.94, a));
			float wide = 0.34 + 0.70 * max(a - 0.42, 0.0);
			float by = (d - wide) / 0.09;
			best = max(best, vec3(dome, gone * smoothstep(wide, wide * 0.25, d), gone * exp(-by * by)));
		}
	}
	return best;
}

// How far out from the middle of it a point is: 1 at its edge, or thereabouts, for that's all
// rags. (The ends of it run out in a metre or so, however long it is; its sides wander.)
float outward(vec2 p) {
	vec2 q = vec2(max(0.0, abs(p.x) - max(0.0, half_size.x - half_size.y)) / half_size.y, p.y / half_size.y);
	return length(q) + 0.62 * (sea_rags(p * 0.55 + vec2(TIME * 0.2, odd)) - 0.5) + 0.46 * (sea_rags(p * 1.5 - vec2(odd, TIME * 0.5)) - 0.5) + 0.22 * (sea_rags(p * 4.3 + vec2(TIME, odd)) - 0.5);
}

// How far inside it: 1 well in, 0 at the edge.
float inside(vec2 p) {
	return 1.0 - smoothstep(0.42, 1.0, outward(p));
}

float lift(vec2 p) {
	float big = heave(p + odd, 0.86, 1.15, 3.0).x;
	float small = heave(p + odd + 11.0, 0.42, 1.8, 9.0).x;
	return (0.17 * big + 0.07 * small + 0.07 * sea_noise(p * 3.1 + vec2(TIME * 2.3, -TIME * 1.9))) * inside(p) * on;
}

void vertex() {
	// (The sheet's half as wide again as it is, all round, or its straight sides cut the rags off.)
	spot = VERTEX.xz * 2.0 * (half_size + vec2(half_size.y * 0.5));
	vec4 w = MODEL_MATRIX * vec4(spot.x, 0.0, spot.y, 1.0);
	float y = lies.w > 0.5 ? lies.x + dot(lies.yz, w.xz - MODEL_MATRIX[3].xz) : sea_stands(w.xz);
	risen = lift(spot);
	float hx = lift(spot + vec2(0.12, 0.0));
	float hz = lift(spot + vec2(0.0, 0.12));
	vec3 n = normalize(vec3((risen - hx) / 0.12, 1.0, (risen - hz) / 0.12));
	upward = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	w.y = sea_y + y + 0.05 + risen;
	// (A hand's breadth nearer than it is, or the sea, whose own points are further apart than
	// these, comes through it in a wave.)
	w.xyz += normalize(CAMERA_POSITION_WORLD - w.xyz) * 0.22;
	VERTEX = (inverse(MODEL_MATRIX) * w).xyz;
}

void fragment() {
	float r = outward(spot);
	float in_ = 1.0 - smoothstep(0.42, 1.0, r);
	// The froth drifts off it a way, thinning as it goes.
	float off = 1.0 - smoothstep(0.55, 1.28, r);
	vec3 a = heave(spot + odd, 0.86, 1.15, 3.0);
	vec3 b = heave(spot + odd + 11.0, 0.42, 1.8, 9.0);
	vec3 c = heave(spot + odd + 23.0, 0.20, 2.7, 17.0);
	// The froth's torn about by what's coming up through it: bubbles, big ones and small.
	vec2 warp = vec2(sea_noise(spot * 1.6 + vec2(TIME * 1.3, odd)), sea_noise(spot * 1.6 + vec2(17.0, -TIME * 1.1))) - 0.5;
	vec3 f1 = texture(foam_tex, spot * 0.52 + warp * 0.10 + vec2(odd, TIME * 0.09)).rgb;
	vec3 f2 = texture(foam_tex, vec2(-spot.y, spot.x) * 1.30 - warp * 0.16 - vec2(TIME * 0.21, odd)).rgb;
	float thick = f1.r * 0.45 + f2.r * 0.55;
	float lace = max(f1.g, f2.g * 0.7);
	float burst = max(max(a.y, b.y * 0.7), c.y * 0.35);
	float ring = max(max(a.z, b.z * 0.65), c.z * 0.3);
	// It gathers in the hollows between the domes, and runs off the tops of them till they break.
	float glass = max(a.x, b.x * 0.75);
	float patchy = sea_noise(spot * 0.85 - vec2(TIME * 0.7, odd)) * 0.6 + sea_noise(spot * 2.3 + vec2(odd, TIME * 1.4)) * 0.4;
	// (Harder in some places than others.)
	float hard = 0.62 + 0.5 * sea_noise(spot * 0.38 + vec2(odd, TIME * 0.35));
	float cover = in_ * on * hard * (0.16 + 0.60 * patchy + burst * 0.85 + ring * 0.70 - glass * 0.62);
	float white = smoothstep(1.10 - cover, 1.48 - cover, thick * 0.85 + lace * 0.34) * smoothstep(0.0, 0.12, cover);
	// What it leaves lies in lace, and thins.
	float rest = max(in_, off * 0.8) * max(froth, on * 0.8);
	white = max(white, smoothstep(1.28 - rest * 0.72, 1.62 - rest * 0.72, lace + 0.18 * f1.b) * 0.8 * smoothstep(0.02, 0.25, rest));
	white = clamp(white, 0.0, 1.0);
	float dark = in_ * max(on, froth * 0.35);
	ALBEDO = mix(deep, foam * mix(0.18, 1.0, f2.r * f2.r) * mix(0.55, 1.0, f1.r), white);
	float under = in_ * on * (0.10 + 0.95 * max(a.x * a.x, b.x * b.x * 0.6)) * (1.0 - white);
	EMISSION = sick * under * 0.115 * (0.5 + 1.0 * patchy) + sick * foam * white * on * 0.035 + foam * vec3(0.66, 0.96, 0.90) * white * in_fog;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(upward, vec3(0.0, 1.0, 0.0), white * 0.6) + vec3((f1.r - 0.6) * 0.8 + (a.z - a.y) * 0.3, 0.0, (f2.r - 0.6) * 0.8 + (b.z - b.y) * 0.3) * white), 0.0)).xyz);
	ROUGHNESS = mix(0.10, 0.85, white);
	SPECULAR = mix(0.6, 0.2, white);
	ALPHA = clamp(max(white, 0.80 * smoothstep(0.03, 0.85, dark)), 0.0, 1.0);
}
