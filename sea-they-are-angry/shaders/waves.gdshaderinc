// The sea's movement, in one place: the water (sea.gdshader), what swims in it
// (swimmer, jelly) and the shore it washes up (terrain, wet_stone) all read it, so the
// wave that lifts a fish is the wave that breaks and runs up the shingle. Weather.gd has
// the same swells for boats (Weather.sea_height): change one, change both.
//
// sea_t is the sea's own clock, in seconds (Weather runs it on faster in a storm; TIME
// multiplied by the storm would race whenever the storm changed).

global uniform float storm;
global uniform float sea_t;
// How much of the sea gets in here (1 the open rock, less behind a harbour's arms), and
// how far down z it starts to be open sea again, and is.
global uniform vec3 sea_shelter;

const float SEA_PI = 3.14159265;

float sea_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float sea_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sea_hash(i), sea_hash(i + vec2(1.0, 0.0)), f.x), mix(sea_hash(i + vec2(0.0, 1.0)), sea_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// The same, for a ragged edge: twice over, each turned its own way, so that the squares it's
// laid out on don't show as straight sides to things.
float sea_rags(vec2 p) {
	vec2 a = vec2(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y);
	vec2 b = vec2(0.34 * p.x + 0.94 * p.y, 0.34 * p.y - 0.94 * p.x) * 1.37 + 11.3;
	return clamp((sea_noise(a) + sea_noise(b) - 1.0) * 0.7 + 0.5, 0.0, 1.0);
}

float shelter_at(vec2 p) {
	return mix(sea_shelter.x, 1.0, smoothstep(sea_shelter.y, sea_shelter.z, p.y));
}

// One train of waves: along `dir`, `len` metres from crest to crest, `amp` high. Real
// deep-water waves: long ones run faster than short ones, and their crests are sharper
// than their troughs (`steep`), because the water itself goes round in circles.
// Adds to the displacement and the slope.
void sea_train(vec2 p, vec2 dir, float len, float amp, float steep, float at, inout vec3 move, inout vec2 slope) {
	float k = 2.0 * SEA_PI / len;
	float ph = k * dot(dir, p) - sqrt(9.8 * k) * sea_t + at;
	float s = sin(ph);
	float c = cos(ph);
	move += vec3(dir.x * c * amp * steep, s * amp, dir.y * c * amp * steep);
	slope += dir * (k * amp * c);
}

// The open sea at p: how the water there is moved, and its slope. Waves come in groups:
// a few big ones, then a lull.
vec3 sea_swell(vec2 p, out vec2 slope) {
	vec3 m = vec3(0.0);
	slope = vec2(0.0);
	float st = clamp(storm, 0.0, 1.2);
	float group = 0.62 + 0.76 * sea_noise(p * 0.028 - vec2(0.96, 0.26) * sea_t * 0.045);
	float q = mix(2.0, 1.25, min(st, 1.0));
	sea_train(p, vec2(0.990, 0.141), 27.0, 0.022 + 0.42 * st, q * 0.9, 0.0, m, slope);
	sea_train(p, vec2(0.899, 0.438), 14.0, 0.052 + 0.20 * st, q, 1.3, m, slope);
	sea_train(p, vec2(0.990, -0.136), 8.6, 0.036 + 0.11 * st, q, 4.1, m, slope);
	sea_train(p, vec2(0.597, 0.802), 5.1, 0.022 + 0.055 * st, q, 2.2, m, slope);
	sea_train(p, vec2(0.846, -0.533), 3.3, 0.013 + 0.026 * st, q, 5.6, m, slope);
	slope *= group;
	return m * group;
}

// ---- the surf ----
// Waves turn to face a shore as they come in, slow down, bunch up, stand and break. Its
// phase at `sd` metres off the shore: a crest is wherever sin() of it is 1, and each
// comes in as time goes on.
const float SURF_PERIOD = 5.6;

float surf_offset(vec2 p) {
	return sea_noise(p * 0.11) * 5.0 + sea_noise(p * 0.031 + 7.0) * 9.0 + sea_noise(p * 0.42 + 3.0) * 1.3;
}

float surf_phase(vec2 p, float sd) {
	return sea_t * 2.0 * SEA_PI / SURF_PERIOD + 3.3 * sqrt(max(sd, 0.0) + 0.5) + surf_offset(p);
}

// How long since the last crest went by, 0 to 1.
float surf_age(float phase) {
	return fract((phase - 0.5 * SEA_PI) / (2.0 * SEA_PI));
}

// How big the wave numbered by this phase is (0.45 to 1.2): no two the same.
float surf_size(float phase) {
	float n = floor((phase - 0.5 * SEA_PI) / (2.0 * SEA_PI));
	return 0.45 + 0.75 * sea_hash(vec2(n * 0.37, n * 0.11 + 3.1));
}

// A wave is never the same all along the shore: here it stands up, there it only slops.
float surf_run(vec2 p) {
	return 0.45 + 0.8 * sea_noise(p * 0.17 + vec2(sea_t * 0.03, 3.0));
}

// What the wash does to the ground at w (`level`: the sea's): x, how wet it is left; y, how
// white with foam it is now; z, how much water is running over it.
vec3 sea_wash(vec3 w, float level, sampler2D foam_map) {
	float up = w.y - level;
	if (up > 1.3 || up < -0.6) {
		return vec3(up < 0.0 ? 1.0 : 0.0, 0.0, up < 0.0 ? 1.0 : 0.0);
	}
	float ph = surf_phase(w.xz, 0.0);
	float age = surf_age(ph);
	float reach = (0.15 + 0.46 * clamp(storm, 0.0, 1.2)) * shelter_at(w.xz);
	// Up in a rush, down in its own time.
	float run = age < 0.24 ? sin(age / 0.24 * 0.5 * SEA_PI) : pow(max(cos((age - 0.24) / 0.76 * 0.5 * SEA_PI), 0.0), 1.4);
	float ragged = (sea_rags(w.xz * 1.8) - 0.5) * 0.08 + (sea_rags(w.xz * 5.2) - 0.5) * 0.035;
	float each = surf_size(ph) * surf_run(w.xz);
	float h = reach * each * run + ragged - 0.02;
	float soaked = 1.0 - smoothstep(reach * 0.8, reach * 1.25, up + ragged);
	float over = smoothstep(h + 0.015, h - 0.02, up);
	vec3 f1 = textureLod(foam_map, w.xz * 0.55, 0.0).rgb;
	vec3 f2 = textureLod(foam_map, vec2(-w.z, w.x) * 1.3, 0.0).rgb;
	float lace = max(f1.g, f2.g * 0.8);
	// White along its front, lace behind, and a line of bubbles left where it turned.
	float front = smoothstep(h - 0.075, h - 0.015, up) * over;
	float thin = exp(-age * 2.0);
	float white = front * (0.45 + 0.55 * f2.r) * mix(0.55, 1.0, thin);
	white = max(white, over * smoothstep(0.95 - thin * 0.75, 1.25 - thin * 0.75, lace + 0.15 * f1.b) * 0.8);
	float peak = reach * each + ragged - 0.02;
	float mark = smoothstep(0.03, 0.0, abs(up - peak)) * step(0.24, age) * (1.0 - age) * smoothstep(0.35, 0.8, f2.g + f2.r * 0.4);
	return vec3(max(soaked, over), clamp(max(white, mark * 0.7), 0.0, 1.0), over);
}
