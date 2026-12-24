// The wind, in one place: everything rooted or hung (grass.gdshader, foliage.gdshader)
// reads it, so a gust is seen to cross the ground, laying the grass over, shaking the
// plants and lifting the washing as it goes.
//
// wind_t is the wind's clock (SeaWaves.tick): it runs on faster in a storm.

global uniform float storm;
global uniform float wind_t;

const vec2 WIND_ALONG = vec2(0.965, 0.262);

float wind_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float wind_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wind_hash(i), wind_hash(i + vec2(1.0, 0.0)), f.x), mix(wind_hash(i + vec2(0.0, 1.0)), wind_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How hard a gust has hold of the ground at p, 0 to 1: fronts wider than they're deep,
// coming down the wind at a walk in a breeze and a run in a gale.
float wind_gust(vec2 p) {
	vec2 q = vec2(dot(p, WIND_ALONG), dot(p, vec2(-WIND_ALONG.y, WIND_ALONG.x)));
	float a = wind_noise(vec2(q.x * 0.15 - wind_t * 0.62, q.y * 0.055));
	float b = wind_noise(vec2(q.x * 0.36 - wind_t * 1.2, q.y * 0.16 + 9.0));
	return smoothstep(0.38, 0.86, a * 0.72 + b * 0.28);
}

// How far a thing a metre tall is pushed over at p (metres along x and z).
vec2 wind_push(vec2 p, float gust) {
	float st = clamp(storm, 0.0, 1.2);
	float lean = 0.05 + 0.20 * gust + st * (0.26 + 0.55 * gust);
	// It springs back and shakes, harder the harder it's held.
	float shake = sin(wind_t * 3.1 + p.x * 1.3 + p.y * 0.9) * 0.6 + sin(wind_t * 5.3 - p.x * 2.1 + p.y * 1.7) * 0.4;
	float across = sin(wind_t * 2.3 + p.x * 0.7 - p.y * 1.9);
	float give = 0.045 + 0.09 * gust + st * 0.10;
	return WIND_ALONG * (lean + shake * give) + vec2(-WIND_ALONG.y, WIND_ALONG.x) * across * give * 0.7;
}
