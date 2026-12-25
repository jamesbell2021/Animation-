shader_type spatial;
render_mode cull_back;
// What the sea's creatures carry their light in: a wet skin over something that glows and
// moves, veined, brightest where you look straight into it. It beats, slowly.

uniform vec3 color : source_color = vec3(0.30, 0.95, 0.90);
uniform vec3 skin : source_color = vec3(0.05, 0.17, 0.19);
uniform float glow = 1.05;
// How much of it is skin (a gland), or just what's in it (a jar of the stuff).
uniform float skinned = 1.0;

varying vec3 at;
varying float turn;

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
	turn = fract(NODE_POSITION_WORLD.x * 0.37 + NODE_POSITION_WORLD.z * 0.61) * 6.2832;
	// It breathes.
	VERTEX += NORMAL * 0.0035 * skinned * sin(TIME * 1.7 + turn + at.y * 14.0);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 p = at * 30.0;
	float drift = vnoise(p * 0.8 + vec3(0.0, -TIME * 0.35, TIME * 0.12));
	// Fine threads all through the skin, and patches where it's too thick to see into.
	float vein = 1.0 - smoothstep(0.02, 0.11, abs(vnoise(p * 1.15 + 3.1) - 0.5) + 0.3 * abs(vnoise(p * 2.7) - 0.5));
	vein *= skinned;
	float thin = mix(1.0, 0.12 + 0.88 * smoothstep(0.30, 0.66, vnoise(at * 21.0 + 7.0)), skinned);
	float beat = 0.72 + 0.28 * sin(TIME * 1.7 + turn + at.y * 9.0);
	// Brightest straight in, where there's most of it to look through.
	float deep = pow(facing, 1.0 + 2.2 * skinned);
	ALBEDO = mix(color * 0.25, skin, skinned);
	ROUGHNESS = 0.10 + 0.1 * drift;
	SPECULAR = 0.65;
	EMISSION = color * glow * beat * deep * thin * (0.30 + 0.9 * drift);
	EMISSION += color * vein * beat * (0.10 + 0.25 * facing);
	// The light in the skin's own edge.
	EMISSION += color * 0.16 * pow(1.0 - facing, 3.0) * skinned;
}
