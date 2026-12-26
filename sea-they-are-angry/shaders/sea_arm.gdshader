shader_type spatial;
// The great arm that rises in the Mary Ann's way (sea_arm.gd). Its mesh is a straight arm
// modelled once: x and z across it in its own radii (z to the side it curls toward), y
// from 0 at the root to 1 at the tip, UV2.x a step along it in radii. This bends it down
// a curve through four points. Wet, mottled skin; a pale belly; suckers that glow.

uniform vec3 p0;
uniform vec3 p1;
uniform vec3 p2;
uniform vec3 p3;
// Level, the way it means to come down.
uniform vec3 toward = vec3(0.0, 0.0, 1.0);
uniform float thick = 0.95;
uniform float tip = 0.12;
uniform float sway = 0.0;
uniform float glow = 1.0;
uniform vec3 glow_color : source_color = vec3(0.35, 1.0, 0.9);
// How high the water stands at its foot, under the middle of it and under its end (world
// y): it breaks white round it where it comes up through it, and what the arm has brought
// up with it runs back down.
uniform vec3 water = vec3(-0.35);
uniform float froth = 1.0;

varying vec3 skin_at;
varying float cup;
varying float above;
// 1 where it stands up out of the water, 0 where it lies along it.
varying float steep;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), u.x), u.y);
	float b = mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), u.x), u.y);
	return mix(a, b, u.z);
}

void vertex() {
	float t = clamp(VERTEX.y, 0.0, 1.0);
	float u = 1.0 - t;
	vec3 at = p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + p3 * t * t * t;
	vec3 along = (p1 - p0) * u * u + (p2 - p1) * 2.0 * u * t + (p3 - p2) * t * t;
	along = length(along) > 0.001 ? normalize(along) : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
	side = normalize(side - along * dot(side, along));
	vec3 belly = cross(side, along);
	float r = mix(thick, tip, pow(t, 0.8)) * (1.0 + 0.05 * sin(t * 18.0 - sway * 3.0));
	// Drawn in to a point at the end.
	float end = clamp((t - 0.86) / 0.14, 0.0, 1.0);
	r *= sqrt(max(1.0 - end * end, 0.0));
	// Folds of skin across its back, close together where it bends.
	float fold = sin(t * 150.0 + VERTEX.x * 1.5) * 0.5 + 0.5;
	r *= 1.0 - 0.035 * fold * (1.0 - UV2.y) * step(abs(UV2.x), 0.0001);
	// Never quite still: it writhes across itself, and its tip curls back.
	at += side * sin(t * 7.0 - sway * 2.1) * 0.35 * t * t;
	float curl = smoothstep(0.78, 1.0, t);
	at += (-belly * 0.9 - along * 0.5) * curl * curl;
	vec3 across = (side * VERTEX.x + belly * VERTEX.z) * r;
	VERTEX = at + across + along * UV2.x * r;
	above = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - (t < 0.5 ? mix(water.x, water.y, t * 2.0) : mix(water.y, water.z, t * 2.0 - 1.0));
	steep = smoothstep(0.30, 0.80, abs(along.y));
	// The froth stands off its skin.
	VERTEX += across * froth * 0.24 * steep * exp(-max(above, 0.0) * 4.5) * step(-1.5, above);
	NORMAL = normalize(side * NORMAL.x + belly * NORMAL.z + along * NORMAL.y);
	skin_at = vec3(UV.x, t * 11.0, UV.y);
	cup = UV2.y;
}

void fragment() {
	float big = noise(skin_at * vec3(1.3, 0.9, 1.3)) * 0.7 + noise(skin_at * vec3(3.1, 2.4, 3.1) + 3.0) * 0.3;
	float fine = noise(skin_at * vec3(3.5, 4.5, 3.5));
	float wart = smoothstep(0.66, 0.9, noise(skin_at * vec3(5.0, 6.0, 5.0) + 5.0));
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	// Blotches of rust and violet over the slate, darkest down its spine, fading out on the
	// belly; pale rings round some of them.
	float dark = 1.0 - smoothstep(0.03, 0.3, base.r);
	float spine = smoothstep(0.2, 1.0, -skin_at.z);
	vec3 col = base * mix(1.0, 2.1, dark) * (0.75 + 0.45 * fine) * (1.0 - 0.55 * spine * dark);
	float blotch = smoothstep(0.46, 0.56, big);
	col = mix(col, vec3(0.12, 0.035, 0.045), blotch * 0.85 * dark);
	col = mix(col, vec3(0.2, 0.19, 0.16), smoothstep(0.42, 0.46, big) * (1.0 - blotch) * 0.5 * dark);
	col = mix(col, vec3(0.1, 0.11, 0.1), wart * 0.4 * dark);
	// In the folds either side of the belly, no light gets.
	col *= 1.0 - 0.55 * smoothstep(0.2, 0.0, abs(skin_at.z - 0.5)) * (1.0 - cup) * step(length(skin_at.xz), 1.001);
	// White where it breaks the water, with a torn top edge that climbs and falls back,
	// and runs of it coming down from higher up.
	vec3 round_ = vec3(skin_at.x, skin_at.z, 0.0);
	float lap = noise(round_ * 2.4 + vec3(3.0, 1.0, sway * 1.5));
	float torn = noise(round_ * 8.0 + vec3(0.0, above * 5.0 + sway * 1.2, sway * 2.6));
	// (Lying along the water it's awash at the edge, and no more: it's not a white arm.)
	float reach = (0.04 + 0.62 * lap * lap + 0.34 * torn) * mix(0.16, 1.0, steep);
	float bubbles = noise(vec3(round_.xy * 15.0, above * 9.0 + sway * 3.4));
	float white = froth * smoothstep(-0.12, 0.16, reach - above + (bubbles - 0.5) * mix(0.30, 0.16, steep));
	white *= mix(smoothstep(-0.34, -0.10, above) * 0.75, 1.0, steep);
	float run = noise(round_ * 11.0 + vec3(0.0, 0.0, above * 0.8 + sway * 2.4));
	run = froth * smoothstep(0.64, 0.86, run) * exp(-max(above - reach, 0.0) * 0.85) * mix(0.18, 0.5, steep);
	white = max(white, run) * (1.0 - cup);
	col = mix(col, vec3(0.66, 0.71, 0.70) * (0.62 + 0.42 * bubbles), white);
	ALBEDO = col;
	// Bumped by its own skin.
	float bump = (fine * 0.35 + wart * 0.35) * (1.0 - cup) * 0.035;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 rx = cross(dy, NORMAL);
	vec3 ry = cross(NORMAL, dx);
	float det = dot(dx, rx);
	vec3 slope = sign(det) * (dFdx(bump) * rx + dFdy(bump) * ry);
	NORMAL = normalize(abs(det) * NORMAL - slope);
	// (A heap of froth takes the light from above, as the foam about it does.)
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, min(white * 1.1, 0.8)));
	ROUGHNESS = mix(mix(0.14, 0.34, fine), 0.9, white);
	SPECULAR = 0.6;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// The light's down in the cups, no two the same, and it runs along the arm in waves.
	float each = hash(vec3(floor(skin_at.y * 1.7), step(0.0, skin_at.x), 3.0));
	float wave = pow(0.5 + 0.5 * sin(skin_at.y * 1.15 - sway * 4.2), 2.0);
	EMISSION = glow_color * glow * cup * cup * cup * (0.18 + 1.35 * wave) * (0.55 + 0.6 * each) + vec3(0.1, 0.2, 0.22) * rim * 0.35;
}
