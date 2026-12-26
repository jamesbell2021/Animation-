shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// One of the kraken's arms (KrakenBody). The mesh is modelled straight, lying along -Z
// with its back up (art/source/characters/build_kraken.py); here it is swept along a
// curve of points the game works out, each with the way the arm's back faces there. So
// it bends as smoothly as the curve does: no joints, no seams.

const int POINTS = 33;
uniform vec3 spine[33];
uniform vec3 back[33];
/// The arm's length as modelled.
uniform float natural = 20.0;
/// Which stretch of the arm is there: a stump ends at `ends`, the piece cut off it
/// starts at `begins`.
uniform float begins = 0.0;
uniform float ends = 1.0;
uniform float girth = 1.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pale : source_color = vec3(1.0);
uniform vec3 flesh : source_color = vec3(0.62, 0.66, 0.60);
/// Water streaming off it, 0 to 1.
uniform float wet = 0.0;
uniform float clock = 0.0;
/// Where along it it's torn open and can be cut (KrakenBody.set_wound), 0 to 1, how far
/// open, and the light in it.
uniform float wound = 0.8;
uniform float raw = 0.0;
uniform vec3 raw_color : source_color = vec3(0.45, 1.0, 0.5);
/// Where it comes up through the sea (x and z), how high the sea stands there (y) and how
/// thick it is there (w): it breaks white round it.
uniform vec4 water = vec4(0.0, -100.0, 0.0, 1.0);

// Metres along it from the wound, and how far round it across its back and up.
varying vec3 skin;
varying float cut_face;
varying vec3 at;

vec3 place(float f) {
	int i = clamp(int(f), 0, POINTS - 2);
	float u = f - float(i);
	vec3 a = spine[max(i - 1, 0)], b = spine[i], c = spine[i + 1], d = spine[min(i + 2, POINTS - 1)];
	return 0.5 * ((2.0 * b) + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u);
}

void vertex() {
	float s = clamp(-VERTEX.z / natural, 0.0, 1.0);
	// Past the cut the skin closes over the end of it.
	float past = max(s - ends, begins - s);
	cut_face = smoothstep(0.0, 0.02, past);
	float close = 1.0 - smoothstep(0.0, 0.045, past);
	s = clamp(s, begins, ends);
	float f = (s - begins) / (ends - begins) * float(POINTS - 1);
	vec3 c = place(f);
	vec3 along = normalize(place(min(f + 0.35, float(POINTS - 1))) - place(max(f - 0.35, 0.0)));
	int i = clamp(int(f), 0, POINTS - 2);
	vec3 up = mix(back[i], back[i + 1], f - float(i));
	vec3 side = normalize(cross(along, up));
	up = cross(side, along);
	// Slow waves of muscle travel down it.
	float swell = girth * (1.0 + 0.045 * sin(s * 21.0 - clock * 1.7)) * close;
	// It comes to a rounded point.
	swell *= 1.0 - 0.8 * pow(smoothstep(0.93, 1.0, s), 2.0);
	vec3 o = (side * VERTEX.x + up * VERTEX.y) * swell;
	skin = vec3((s - wound) * natural, VERTEX.xy * swell);
	// On the inside of a tight bend the flesh is squeezed, never folded through itself.
	int j = clamp(int(f + 0.5), 1, POINTS - 2);
	vec3 p0 = spine[j - 1], p1 = spine[j], p2 = spine[j + 1];
	float h = max(0.5 * (length(p2 - p1) + length(p1 - p0)), 0.01);
	vec3 bend = (p0 + p2 - 2.0 * p1) / (h * h);
	float tight = dot(o, bend);
	if (tight > 0.6) {
		float held = 0.6 + 0.3 * (1.0 - exp(-(tight - 0.6) / 0.3));
		o -= bend * ((tight - held) / dot(bend, bend));
	}
	VERTEX = c + o;
	vec3 n = NORMAL;
	NORMAL = normalize(side * n.x + up * n.y - along * n.z);
	TANGENT = along;
	BINORMAL = normalize(side * n.y - up * n.x + along * 0.0001);
	at = VERTEX;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

#include "res://shaders/froth.gdshaderinc"

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec3 n = texture(normal_tex, UV).xyz * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z);
	vec3 up = normalize((vec4(NORMAL, 0.0) * VIEW_MATRIX).xyz);
	float run = grain(vec2((at.x + at.z) * 8.0, at.y * 0.5 + clock * 3.2));
	run = smoothstep(0.6, 0.9, run) * wet * smoothstep(0.85, 0.4, abs(up.y)) * smoothstep(0.5, 1.6, at.y + 0.35);
	vec3 col = mix(t.rgb * pale, flesh, cut_face * 0.85);
	ALBEDO = mix(col, vec3(0.55, 0.64, 0.68), run * 0.16);
	ROUGHNESS = mix(t.a, 0.14, max(run, wet * 0.25));
	if (raw > 0.0) {
		// The gash along its back: dark torn lips standing up, and the flesh in it lit from
		// inside, ridged and wet, beating like a heart. Light bleeds out through the skin.
		float thick = max(length(skin.yz), 0.08);
		vec2 off = vec2(skin.x / clamp(thick * 2.1, 0.4, 1.1), skin.y / (thick * 0.72));
		float torn = length(off) + (skin.z < 0.0 ? 2.0 : 0.0) + (grain(skin.xy * 6.0) - 0.5) * 0.7 + (grain(skin.xy * 21.0) - 0.5) * 0.22;
		float open = 1.0 - smoothstep(0.80, 0.92, torn);
		float lip = (torn - 1.04) / 0.2;
		float lips = exp(-lip * lip);
		float high = (0.05 * lips - 0.05 * open) * raw;
		vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 bent = abs(det) * NORMAL - sign(det) * (dFdx(high) * r1 + dFdy(high) * r2);
		NORMAL = length(bent) > 1.0e-12 ? normalize(bent) : NORMAL;
		float beat = 0.7 + 0.3 * pow(0.5 + 0.5 * sin(clock * 6.5), 3.0);
		float ridge = grain(vec2(skin.y * 30.0 + grain(skin.xy * 7.0) * 3.0, skin.x * 6.0));
		float deep = 1.0 - smoothstep(0.0, 0.9, torn);
		ALBEDO = mix(ALBEDO, vec3(0.13, 0.02, 0.03), clamp(lips, 0.0, 1.0) * 0.9 * raw);
		ALBEDO = mix(ALBEDO, vec3(0.30, 0.16, 0.14), open * raw);
		ROUGHNESS = mix(ROUGHNESS, 0.12, max(open, lips * 0.7) * raw);
		EMISSION = raw * beat * (raw_color * open * (0.03 + 0.34 * ridge * ridge * ridge) + mix(raw_color, vec3(1.0), 0.3) * pow(deep, 3.0) * 0.30 + raw_color * 0.035 * (1.0 - smoothstep(0.9, 2.6, torn)));
	}
	SPECULAR = 0.45;
	RIM = 0.35;
	RIM_TINT = 0.5;
	// (As on its head: something to see it by from overhead, where it's black on the water.)
	float above = smoothstep(0.45, 0.75, INV_VIEW_MATRIX[2].y);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO *= 1.0 + 1.2 * above;
	EMISSION += vec3(0.040, 0.062, 0.084) * above * (0.10 + edge * edge);
	// (Only there. One lying along the water, lower than the wave it had come up through, was a
	// white tube from end to end.)
	float up_by = at.y - water.y;
	float white = froth(up_by, at.xz, clock, 0.4) * step(-50.0, water.y) * smoothstep(-1.0, -0.4, up_by);
	white *= smoothstep(water.w + 1.7, water.w + 0.4, distance(at.xz, water.xz));
	ALBEDO = mix(ALBEDO, FROTH, white);
	ROUGHNESS = mix(ROUGHNESS, 0.9, white);
	EMISSION *= 1.0 - white;
}
