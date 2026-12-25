shader_type spatial;
render_mode cull_back;
// Bottle glass the sea has rolled until it's frosted: it holds the light inside it rather
// than letting it through, pale at the edges where it's worn, with a glint that goes over
// it now and then so that it can be found in the dark.

uniform vec3 color : source_color = vec3(0.35, 0.95, 0.85);
uniform float glow = 0.62;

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
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float cloud = vnoise(at * 38.0) * 0.6 + vnoise(at * 95.0) * 0.4;
	float worn = pow(1.0 - facing, 1.6);
	ALBEDO = mix(color * 0.42, vec3(0.80, 0.93, 0.90), 0.10 + 0.40 * worn + 0.2 * (cloud - 0.5));
	ROUGHNESS = 0.42 + 0.3 * cloud;
	SPECULAR = 0.5;
	// Lit from within: most where it's thickest, along its middle.
	float beat = 0.82 + 0.18 * sin(TIME * 2.1 + turn);
	EMISSION = color * glow * beat * (0.30 + 0.85 * pow(facing, 1.5)) * (0.75 + 0.5 * cloud);
	float sweep = pow(max(0.0, sin(TIME * 1.4 + turn + at.y * 26.0 + at.z * 18.0)), 60.0);
	EMISSION += mix(color, vec3(1.0), 0.5) * sweep * 1.1 * facing;
}
