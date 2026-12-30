shader_type spatial;
// The open sea of the Escape (scenes/escape/): the Mary Ann stays at the origin and the
// world goes past her, so the sea's pattern is shifted by `scroll` (how far she has come,
// and how far across) while the mesh stays put. A swell with real height, its crests
// sharpened and breaking; the wave her bow throws off, running out in a V; the churned
// water along her sides and astern; and the sea breaking on the rocks in her way.

uniform vec3 deep_color : source_color = vec3(0.012, 0.036, 0.05);
uniform vec3 shallow_color : source_color = vec3(0.03, 0.12, 0.125);
uniform vec3 foam_color : source_color = vec3(0.66, 0.71, 0.70);
uniform vec2 scroll = vec2(0.0);
// Her waterline, in the mesh's own space (she lies along X): half length, half beam.
uniform vec2 boat_half = vec2(6.9, 2.0);
uniform float boat_x = 0.25;
// How high the swell runs (m, about, from its middle to a crest).
uniform float swell = 0.4;
uniform float speed = 4.5;
uniform float night_glow = 1.0;
// The swell's own clock (s): escape.gd keeps it, so that what floats rides the waves drawn.
uniform float clock = 0.0;
// What the sea breaks on: where it is now (world x, z), how wide, how hard (0 for none).
uniform vec4 reefs[10];
// Where a great arm means to come down (world x, z): the water over it lies strangely
// flat, so that the ring it shows there can be read (z how wide, w how much).
uniform vec4 slicks[2];
// Something adrift (sea_finds.gd): where it is (world x, z), how far round it the sea's own
// light is stirred, and how much. It's in the water here, not on a card laid over it: a
// card was cut off in a line wherever a wave came up through it.
uniform vec4 fires[2];
// The foam's own picture, the same as the harbour's (art/textures/sea_foam.png).
uniform sampler2D foam_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float storm;

varying vec3 world_pos;
varying vec2 sea_pos;
varying float lift;
varying float crest;
// How far a place is down the front of the big swell (its slope, the way it's going).
varying float front;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float sq(float v) {
	return v * v;
}

// One train of waves: broad troughs, narrow crests. -1 to 1.
float train(vec2 w, vec2 dir, float k, float rate, float phase) {
	float v = max(0.0, 0.5 + 0.5 * sin(dot(w, dir) * k - clock * rate + phase));
	return pow(v, 1.7) * 2.0 - 0.85;
}

float waves(vec2 w) {
	float sp = 1.0 + storm * 0.4;
	// Their fronts wander, so that no crest runs straight across the sea.
	w += vec2(sin(w.y * 0.13 + 1.7), sin(w.x * 0.11)) * 1.6;
	float h = train(w, vec2(-0.86, 0.51), 0.31, 1.25 * sp, 0.0);
	h += train(w, vec2(-0.97, -0.24), 0.55, 1.7 * sp, 2.1) * 0.42;
	h += train(w, vec2(0.28, 0.96), 0.83, 2.1 * sp, 4.0) * 0.2;
	h += sin(dot(w, vec2(1.32, -1.05)) + clock * 2.9 * sp) * 0.09;
	return h;
}

// Half her breadth at the waterline here (0 beyond her ends).
float hull_half(float x) {
	float u = x / boat_half.x;
	float fw = clamp((u - 0.36) / 0.6, 0.0, 1.0);
	float aw = clamp((-0.72 - u) / 0.27, 0.0, 1.0);
	return boat_half.y * 0.95 * (1.0 - fw * fw * fw) * mix(1.0, 0.6, fw) * sqrt(max(0.0, 1.0 - aw * aw)) * step(abs(u), 1.0);
}

// What her going through it does to the water: x the height, y how much it's broken.
vec2 passing(vec2 q) {
	float way = clamp(speed / 4.5, 0.0, 1.3);
	float u = q.x / boat_half.x;
	float side = abs(q.y) - hull_half(q.x);
	// Piled up either side of her stem and falling away along her shoulders.
	float bow = smoothstep(0.1, 0.82, u) * (1.0 - smoothstep(0.98, 1.1, u));
	float pile = bow * exp(-sq((side - 0.22) / 0.42));
	// The wave it throws off, running out in a V from the bow.
	float back = boat_half.x * 0.94 - q.x;
	float at = 0.35 + back * 0.33;
	float wide = 0.3 + back * 0.045;
	float vee = exp(-sq((abs(q.y) - at) / wide)) * smoothstep(0.0, 1.5, back) * exp(-back * 0.055);
	float trough = exp(-sq((abs(q.y) - at + wide * 2.0) / (wide * 1.4))) * smoothstep(1.0, 4.0, back) * exp(-back * 0.06);
	return vec2(pile * 0.5 + vee * 0.34 - trough * 0.16, pile + vee * 0.85) * way;
}

float height(vec2 w) {
	vec2 q = vec2(w.x - boat_x, w.y);
	// Easier close to her, so the hull doesn't plough through a wave's crest.
	float near = smoothstep(0.0, 6.0, length(max(abs(q) - boat_half, vec2(0.0))));
	for (int i = 0; i < 2; i++) {
		near *= 1.0 - slicks[i].w * (1.0 - smoothstep(slicks[i].z, slicks[i].z * 2.6, length(w - slicks[i].xy)));
	}
	float h = waves(w + scroll) * swell * (0.3 * max(near, 0.35) + 0.7 * near) + passing(q).x;
	for (int i = 0; i < 10; i++) {
		if (reefs[i].w > 0.0) {
			// Heaping up on the rock, and drawing off it again.
			vec2 d = w - reefs[i].xy;
			float a = length(d) / (reefs[i].z * 1.5);
			h += exp(-a * a) * (0.16 + 0.16 * sin(TIME * 1.6 + float(i) * 2.3)) * reefs[i].w;
		}
	}
	return h;
}

void vertex() {
	vec2 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float h = height(w);
	float e = 0.45;
	float hx = height(w + vec2(e, 0.0));
	float hz = height(w + vec2(0.0, e));
	VERTEX.y += h;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
	front = dot(vec2(h - hx, h - hz) / e, vec2(-0.86, 0.51));
	TANGENT = normalize(vec3(e, hx - h, 0.0));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	lift = h;
	crest = waves(w + scroll);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sea_pos = w + scroll;
}

// The sea's own light round something adrift (`q`: from it, 1 at the edge): a pale green ring
// of it breathing outward, and sparks.
vec3 stirred(vec2 q) {
	float r = length(q);
	if (r > 1.0) {
		return vec3(0.0);
	}
	float swirl = noise(q * 4.0 + vec2(TIME * 0.35, -TIME * 0.25)) * 0.6 + noise(q * 9.0 - vec2(TIME * 0.5, TIME * 0.2)) * 0.4;
	float body = exp(-r * r * 5.0) * 0.55;
	float wave = fract(TIME * 0.32);
	float ring = exp(-sq((r - 0.18 - wave * 0.62) / 0.07)) * (1.0 - wave);
	float sparks = smoothstep(0.90, 0.99, noise(q * 26.0 + vec2(TIME * 0.6, -TIME * 0.4))) * exp(-r * r * 3.0) * 2.2;
	return vec3(0.022, 0.692, 0.448) * (body * (0.35 + 0.9 * swirl) + ring * 0.38 * (0.4 + 0.8 * swirl) + sparks) * (1.0 - smoothstep(0.7, 1.0, r));
}

// How white the water is where so much of it (0 to 1) is broken: heaped where it's thick, and
// never a sheet, the dark water shows through all of it; a net of it where it's thinning.
float broken(float much, float heaps, float lace) {
	float body = smoothstep(1.0 - much * 0.64, 1.35 - much * 0.64, heaps);
	float left = smoothstep(1.04 - much * 0.85, 1.50 - much * 0.85, lace) * 0.5;
	return max(body, left) * smoothstep(0.0, 0.2, much);
}

void fragment() {
	vec2 q = vec2(world_pos.x - boat_x, world_pos.z);
	float hh = hull_half(q.x);
	// Not inside her planking.
	if (abs(q.y) < hh * 0.9) {
		discard;
	}
	vec2 p = sea_pos;
	// Two sizes of it, pulled about a little, so that no one mesh of it shows.
	vec2 bent = vec2(noise(p * 0.7), noise(p * 0.7 + 7.0)) * 0.35;
	vec3 f1 = texture(foam_tex, (p + bent) * 0.27 + vec2(TIME * 0.006, 0.0)).rgb;
	vec3 f2 = texture(foam_tex, vec2(-p.y, p.x) * 0.61 + bent * 0.4 + 0.31).rgb;
	float thick = f1.r * 0.55 + f2.r * 0.45;
	float web = clamp(f1.g * 0.62 + f2.g * 0.52, 0.0, 1.0);
	// It lies in clots, a pace or two across.
	float clots = (noise(p * 0.9 + vec2(TIME * 0.05, 0.0)) - 0.5) * 0.36 + (f1.b - 0.5) * 0.22;
	float heaps = thick * 0.72 + web * 0.42 + clots;
	float patchy = noise(p * 0.23 + vec2(TIME * 0.05, 3.0));
	// Crests: breaking where the swell stands highest, the foam left lying down their backs.
	float cap = smoothstep(0.62 - storm * 0.25, 1.35, crest) * smoothstep(0.3, 0.72, patchy + storm * 0.2);
	float lace = smoothstep(-0.2, 0.9, crest) * smoothstep(0.52, 0.85, patchy) * (0.22 + storm * 0.3);
	for (int i = 0; i < 2; i++) {
		float flat_here = slicks[i].w * (1.0 - smoothstep(slicks[i].z * 0.9, slicks[i].z * 1.8, length(world_pos.xz - slicks[i].xy)));
		cap *= 1.0 - flat_here;
		lace *= 1.0 - flat_here;
	}
	// Hers: the bow wave, the churn along her sides, the wake.
	vec2 pass = passing(q);
	float way = clamp(speed / 4.5, 0.0, 1.0);
	float side = abs(q.y) - hh;
	float along = clamp((boat_half.x - q.x) / (boat_half.x * 2.0), 0.0, 1.0);
	float churn = (1.0 - smoothstep(0.0, 0.35 + along * 0.75, side)) * step(abs(q.x), boat_half.x) * (0.45 + 0.35 * along);
	float behind = -(q.x + boat_half.x * 0.82);
	float width = 1.35 + max(behind, 0.0) * 0.1;
	float trail = (1.0 - smoothstep(width * 0.55, width * 1.25, abs(q.y))) * smoothstep(-0.4, 0.8, behind) * exp(-max(behind, 0.0) * 0.075);
	float mine = min(max(max(pass.y * 1.05, churn * way * 1.25), trail * way * 1.2), 1.15);
	// The rocks: a white collar that surges and drains, and scraps of it spread about.
	float surf = 0.0;
	for (int i = 0; i < 10; i++) {
		if (reefs[i].w > 0.0) {
			vec2 d = world_pos.xz - reefs[i].xy;
			float a = length(d) / reefs[i].z + (noise(p * 1.1 + float(i)) - 0.5) * 0.9;
			float surge = 0.22 * sin(TIME * 1.6 + float(i) * 2.3);
			surf = max(surf, ((1.0 - smoothstep(0.95 + surge, 1.75 + surge, a)) + (1.0 - smoothstep(1.2, 3.2, a)) * 0.42) * reefs[i].w);
		}
	}
	// (A crest spills down the front of it, white; down its back lies what it has left.)
	float ahead = smoothstep(-0.05, 0.12, front + (thick - 0.8) * 0.3);
	float foam = max(max(broken(cap * mix(0.6, 1.0, ahead), heaps, web), lace * web * 0.55), max(broken(mine, heaps, web), broken(min(surf, 1.0), heaps, web)));
	// Under thick foam the water's pale with air for a while after.
	float milky = clamp(trail * way * 0.85 + pass.y * 0.35 + surf * 0.5 + cap * 0.25, 0.0, 1.0);
	// Green light through the thin of a crest; black in the troughs.
	float thin = smoothstep(-0.1, 0.9, lift / max(swell, 0.05));
	vec3 col = mix(deep_color, shallow_color, thin * 0.7) * (1.0 - storm * 0.25);
	col = mix(col, shallow_color * 2.1, milky * 0.6);
	// Bright where it's heaped, and grey-blue in the hollows of it.
	vec3 white_c = foam_color * mix(vec3(0.42) * vec3(0.84, 0.98, 1.08), vec3(1.0), smoothstep(0.55, 1.0, thick + clots * 0.9));
	col = mix(col, white_c, foam);
	// Small moving ripples: a normal map built from two scrolling noise fields.
	vec2 rp = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 1.3;
	float e = 0.08;
	vec2 m0 = vec2(TIME * 0.35, TIME * 0.2);
	vec2 m1 = vec2(TIME * 0.5, -TIME * 0.3);
	float n0 = noise(rp + m0) + noise(rp * 2.3 - m1) * 0.5;
	float nx = noise(rp + vec2(e, 0.0) + m0) + noise((rp + vec2(e, 0.0)) * 2.3 - m1) * 0.5;
	float nz = noise(rp + vec2(0.0, e) + m0) + noise((rp + vec2(0.0, e)) * 2.3 - m1) * 0.5;
	NORMAL_MAP = normalize(vec3(mix(vec2((n0 - nx) * 2.2, (n0 - nz) * 2.2), vec2(f1.r - 0.8, f2.r - 0.8) * 1.6, foam * 0.8), 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = col + fres * 0.03;
	ROUGHNESS = mix(0.2, 0.92, foam);
	// The sea's own faint glow at night: sparse, slowly pulsing specks, and a little
	// wherever the water's churned.
	float specks = smoothstep(0.955, 0.99, noise(p * 9.0 + vec2(TIME * 0.12, -TIME * 0.09)));
	specks *= smoothstep(0.3, 0.9, noise(p * 0.35 + vec2(TIME * 0.05, 0.0)));
	specks *= 0.5 + 0.5 * sin(TIME * 1.3 + p.x * 0.9 + p.y * 0.7);
	EMISSION = vec3(0.15, 0.8, 0.7) * (specks * 0.7 + foam * (mine + surf * 0.8) * 0.045) * night_glow;
	for (int i = 0; i < 2; i++) {
		if (fires[i].w > 0.0) {
			EMISSION += stirred((world_pos.xz - fires[i].xy) / fires[i].z) * fires[i].w;
		}
	}
	SPECULAR = 0.45;
	METALLIC = 0.0;
}

// The harbour's sea is lit the same way (sea.gdshader): a shadow hardly lies on water, only
// on the foam, and a lamp lies broken in it.
void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	float falls = LIGHT_IS_DIRECTIONAL ? mix(mix(0.62, 1.0, ATTENUATION), ATTENUATION, smoothstep(0.3, 0.8, ROUGHNESS)) : ATTENUATION;
	DIFFUSE_LIGHT += nl * falls * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float ggx = a * a / (PI * d * d);
	float vis = 0.5 / max(mix(2.0 * nl * max(dot(NORMAL, VIEW), 0.0), nl + max(dot(NORMAL, VIEW), 0.0), a), 0.001);
	float f = 0.04 + 0.96 * pow(clamp(1.0 - dot(LIGHT, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += min(ggx * vis * f * nl, 14.0) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * (1.0 - 0.9 * step(0.6, ROUGHNESS));
}
