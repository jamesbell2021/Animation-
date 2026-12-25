shader_type spatial;
render_mode cull_back;
// Torn scraps of whatever it was, in the air and lying about (HordeGore): mottled, wet in
// places, with pale sinew and dark clots in it, no two alike. As big from overhead as they
// need to be to be seen from there; from the ground, the size of what they are.

uniform float near_size = 0.42;

varying vec3 here;
varying float odd;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float lumps(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	odd = fract(float(INSTANCE_ID) * 0.61803);
	here = VERTEX * 100.0 + odd * 61.0;
	// Each torn its own way.
	vec3 n = normalize(VERTEX + vec3(0.0001));
	float tear = lumps(n * 2.1 + odd * 43.0) - 0.5;
	VERTEX *= 1.0 + 1.1 * tear;
	VERTEX *= mix(near_size, 1.0, smoothstep(5.0, 16.0, length(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz)));
}

void fragment() {
	float broad = lumps(here * 0.17);
	float fine = lumps(here * 0.46 + 7.0);
	vec3 c = COLOR.rgb * mix(0.5, 1.3, broad);
	c = mix(c, vec3(0.30, 0.25, 0.17) * (0.5 + fine), smoothstep(0.60, 0.78, broad * 0.6 + fine * 0.45) * 0.55);
	c = mix(c, vec3(0.045, 0.012, 0.010), smoothstep(0.34, 0.16, fine) * 0.75);
	ALBEDO = c;
	ROUGHNESS = mix(0.16, 0.6, broad);
	SPECULAR = 0.42;
	// Its lumps, from how they rise across the screen.
	float h = (broad * 0.7 + fine * 0.3) * 0.016;
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	vec3 n = abs(det) * NORMAL - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	// (One gone to a speck has no slope: divided by, it's a point of light that never ends.)
	float l = length(n);
	NORMAL = l > 1.0e-9 ? n / l : NORMAL;
}
