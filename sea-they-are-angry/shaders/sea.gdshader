shader_type spatial;
// The North Sea round the rock and in the harbour.
//
// Out from the land, five trains of real waves (waves.gdshaderinc), with the wind's own
// ripples over them (art/textures/sea_ripples.png). Coming in to a shore they turn to it,
// bunch up, stand and break: the crest goes over white, and the foam it leaves lies in
// lace on the water until the next. In a storm (the global "storm", 0 to 1) the swell
// heaves, whitecaps break out over all of it, and the surf runs wide.

// (Colours are linear: a shader's own defaults aren't converted.)
uniform vec3 deep_color : source_color = vec3(0.017, 0.043, 0.050);
uniform vec3 shallow_color : source_color = vec3(0.050, 0.092, 0.080);
// Light coming through the thin top of a wave.
uniform vec3 crest_color : source_color = vec3(0.075, 0.170, 0.145);
uniform vec3 foam_color : source_color = vec3(0.60, 0.64, 0.64);
uniform sampler2D ripple_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// How far off the shore is, in up to three places: pictures of it baked from the ground
// (Terrain.shore_picture), metres, negative ashore, and the rect each covers (x, z,
// width, depth).
uniform sampler2D shore_0 : filter_linear, repeat_disable;
uniform sampler2D shore_1 : filter_linear, repeat_disable;
uniform sampler2D shore_2 : filter_linear, repeat_disable;
uniform vec4 shore_rect_0 = vec4(9000.0, 9000.0, 1.0, 1.0);
uniform vec4 shore_rect_1 = vec4(9000.0, 9000.0, 1.0, 1.0);
uniform vec4 shore_rect_2 = vec4(9000.0, 9000.0, 1.0, 1.0);
// The rocks and stacks standing in it (SeaWaves.stand_rocks): metres off the nearest, and
// the rect the picture covers.
uniform sampler2D rocks : filter_linear, repeat_disable;
uniform vec4 rocks_rect = vec4(9000.0, 9000.0, 1.0, 1.0);
// Something alive standing in it (the kraken; SeaWaves.stand_beast): its middle (x, z), the
// cos and sin of the way it's turned, how far out its side is all round (from its back round
// by its left), each arm where it comes up through the water (x, z, how thick), and how much
// white water it's making (0: it isn't there).
uniform vec4 beast_at = vec4(0.0, 0.0, 1.0, 0.0);
uniform float beast_round[24];
uniform vec3 beast_arms[8];
uniform float beast_white = 0.0;
// The rowing boat (RowingBoat): its place (x, z), the cos and sin of its heading, and
// its half length and half beam. The sea isn't drawn inside its hull, so it stays dry.
uniform vec4 boat_at = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec2 boat_half = vec2(0.0, 0.0);
// West of this x the shore is a quay's wall: the water's deep right up to it, black-green
// and in the wall's shade.
uniform float walled_to = -9000.0;
// 1 for the sheet out to the horizon (Backdrop.far_sea): the same water, but not heaved
// about, having no points between its corners to heave.
instance uniform float level_sheet = 0.0;
// 0 by day, 1 at night: faint bioluminescent specks in the swell.
uniform float night_glow = 0.0;

#include "res://shaders/waves.gdshaderinc"

varying vec3 world_pos;
// Where this water was before the waves moved it.
varying vec2 still;
varying float lift;
// The slope of the little mirrors on it, for the sun and the moon to catch (view space).
varying vec3 mirrors;

float off_one(sampler2D map, vec4 r, vec2 p) {
	vec2 uv = (p - r.xy) / r.zw;
	vec2 outside = max(max(-uv, uv - vec2(1.0)), vec2(0.0)) * r.zw;
	return textureLod(map, clamp(uv, vec2(0.0), vec2(1.0)), 0.0).r + length(outside);
}

// How far out from the nearest shore: negative ashore.
float shore_dist(vec2 p) {
	return min(min(off_one(shore_0, shore_rect_0, p), off_one(shore_1, shore_rect_1, p)), off_one(shore_2, shore_rect_2, p));
}

// (How much of the sea gets in: waves.gdshaderinc's shelter_at.)
// The breaking wave at p, `sd` metres off: its height, before it falls over.
float surf_height(vec2 p, float sd, float ph) {
	float stand = smoothstep(8.5, 1.9, sd) * smoothstep(0.1, 1.5, sd);
	float c = 0.5 + 0.5 * sin(ph);
	// Long flat troughs between narrow crests.
	return pow(c, 3.2) * stand * surf_size(ph) * surf_run(p) * (0.17 + 0.52 * min(storm, 1.0)) * pow(shelter_at(p), 2.0);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	still = w.xz;
	if (level_sheet > 0.5) {
		lift = 0.0;
		world_pos = w;
	} else {
		float off = shore_dist(w.xz);
		float shelter = shelter_at(w.xz);
		vec2 slope;
		// The open swell dies in the shallows and the surf takes over from it.
		float open = smoothstep(-0.5, 6.0, off) * 0.88 + 0.12;
		vec3 m = sea_swell(w.xz, slope) * open * mix(1.0, shelter, 0.7);
		// (Not sideways by a shore: the water would pull away from it.)
		VERTEX.xz += m.xz * smoothstep(1.0, 5.0, off);
		float h = m.y;
		if (off < 9.0) {
			h += surf_height(w.xz, off, surf_phase(w.xz, off));
		}
		lift = h;
		VERTEX.y += h;
		// Well up on the rock it's drawn down out of sight: a flat ledge lies so near the sea's
		// level that the swell would show through it in scraps.
		VERTEX.y -= smoothstep(-0.35, -1.3, off) * 0.7;
		world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

void fragment() {
	if (boat_half.x > 0.0) {
		vec2 d = world_pos.xz - boat_at.xy;
		float lx = d.x * boat_at.z - d.y * boat_at.w;
		float lz = d.x * boat_at.w + d.y * boat_at.z;
		float u = lz / boat_half.x;
		// Inside its planking at the waterline (the hull's own shape, a little in).
		if (abs(u) < 0.9 && abs(lx) < boat_half.y * pow(max(0.0, 1.0 - pow(abs(u), 2.2)), 0.62) * 0.74) {
			discard;
		}
	}
	float sd = shore_dist(still);
	// It ends in a ragged edge where it meets the land: up the beach from there it's the
	// wash the ground itself draws (waves.gdshaderinc's sea_wash).
	if (sd < -0.35 - 0.3 * sea_noise(still * 1.7)) {
		discard;
	}
	float st = clamp(storm, 0.0, 1.2);
	float far = length(world_pos - CAMERA_POSITION_WORLD);
	float shelter = shelter_at(still);
	float calm = mix(1.0, shelter, 0.6);

	// ---- the surface ----
	vec2 slope;
	sea_swell(still, slope);
	float open = smoothstep(-0.5, 6.0, sd) * 0.88 + 0.12;
	slope *= open * calm;
	// Two sizes of the wind's ripples crossing, so neither is seen to repeat.
	vec2 wind = vec2(0.965, 0.262);
	vec4 r1 = texture(ripple_tex, still / 11.0 - wind * sea_t * 0.042);
	vec4 r2 = texture(ripple_tex, vec2(still.y, -still.x) / 4.3 - vec2(0.5, -0.8) * sea_t * 0.05);
	vec4 r3 = texture(ripple_tex, still / 37.0 - wind * sea_t * 0.021 + 0.37);
	// Cat's paws: the wind roughens the water in patches that run down it.
	float paw = 0.55 + 0.9 * sea_noise(still * 0.09 - wind * sea_t * 0.22);
	float walled = smoothstep(walled_to + 1.5, walled_to - 1.5, still.x);
	// (Inside a harbour's walls it slops about, short and quick.)
	float rough = (0.13 + 0.16 * st + 0.10 * walled) * paw * calm;
	slope += ((r1.rg * 2.0 - 1.0) + (r2.rg * 2.0 - 1.0).yx * vec2(-1.0, 1.0) * 0.55 + (r3.rg * 2.0 - 1.0) * 0.8) * rough * mix(1.0, 0.4, smoothstep(30.0, 120.0, far));

	// ---- the surf ----
	float ph = surf_phase(still, sd);
	// (The foam's front is torn, not a line ruled along the crest.)
	float torn = ph + (sea_noise(still * 1.3) - 0.5) * 0.9 + (sea_noise(still * 3.7) - 0.5) * 0.6 + (texture(foam_tex, still * 0.61).r - 0.5) * 0.7;
	float age = surf_age(torn);
	// (And comes in over a hand's breadth, not all at once.)
	float over = smoothstep(0.0, 0.03, age);
	float big = mix(surf_size(torn - 2.0 * SEA_PI), surf_size(torn), over) * surf_run(still);
	if (sd < 9.0 && sd > -1.0) {
		// The breaking wave's own slope.
		float h0 = surf_height(still, sd, ph);
		vec2 px = still + vec2(0.3, 0.0);
		vec2 pz = still + vec2(0.0, 0.3);
		float dx = shore_dist(px);
		float dz = shore_dist(pz);
		slope += (vec2(surf_height(px, dx, surf_phase(px, dx)), surf_height(pz, dz, surf_phase(pz, dz))) - h0) / 0.3;
	}
	// Where it breaks: further out the bigger it is.
	float near = smoothstep(2.4 + 2.6 * st + big, 0.7, sd) * smoothstep(-0.9 - st, -0.1, sd);
	// (Behind a harbour's arms nothing breaks: it only laps.)
	float lets_in = pow(shelter, 3.0);
	float amount = near * mix(0.45, 1.0, big) * lets_in;
	// The face of it, just before the crest.
	float face = smoothstep(0.86, 0.97, age) * smoothstep(8.0, 2.0, sd) * smoothstep(-0.3, 0.8, sd);
	// White as it goes over, then thinning until the next.
	float white = exp(-age * 5.5) * over;
	float left = mix(exp(-1.7), exp(-age * 1.7), over);

	// ---- foam ----
	vec2 fp = still * 0.42 + slope * 0.06 - wind * sea_t * 0.012;
	vec3 f1 = texture(foam_tex, fp).rgb;
	vec3 f2 = texture(foam_tex, vec2(-fp.y, fp.x) * 1.9 + 0.31).rgb;
	float lace = clamp(f1.g * 0.75 + f2.g * 0.45, 0.0, 1.0);
	float thick = f1.r * 0.6 + f2.r * 0.4;
	float cover = amount * white * 1.25;
	float foam = smoothstep(1.0 - cover, 1.35 - cover, thick * 0.8 + lace * 0.35) * smoothstep(0.0, 0.12, cover);
	float thin = amount * left;
	foam = max(foam, smoothstep(1.02 - thin * 0.95, 1.3 - thin * 0.95, lace + 0.18 * f1.b) * 0.8 * smoothstep(0.02, 0.25, thin));
	// A last white thread along the water's very edge.
	float edge = smoothstep(0.34, 0.05, abs(sd + 0.05 - 0.12 * sin(ph))) * (0.35 + 0.65 * f2.r) * mix(0.12, 1.0, lets_in);
	foam = max(foam, edge * 0.75);
	// Round a rock standing in it: a collar of white that climbs as the swell lifts and
	// drains back into lace as it drops.
	vec2 ruv = (world_pos.xz - rocks_rect.xy) / rocks_rect.zw;
	if (min(ruv.x, ruv.y) > 0.0 && max(ruv.x, ruv.y) < 1.0) {
		float o = texture(rocks, ruv).r + (sea_noise(still * 1.6) - 0.5) * 0.4;
		if (o < 4.0) {
			float up = smoothstep(-0.2, 0.32, lift);
			float c = smoothstep(0.75 + 0.8 * up + 1.3 * st, 0.0, o) * (0.55 + 0.45 * up);
			foam = max(foam, smoothstep(1.0 - c, 1.35 - c, thick * 0.75 + lace * 0.4) * smoothstep(0.0, 0.15, c));
			float drain = smoothstep(2.4 + 1.4 * st, 0.2, o) * (0.75 - 0.25 * up);
			foam = max(foam, smoothstep(1.02 - drain, 1.3 - drain, lace + 0.18 * f1.b) * 0.75 * smoothstep(0.02, 0.25, drain));
			foam = max(foam, smoothstep(0.26, 0.02, abs(o - 0.04)) * (0.4 + 0.6 * f2.r) * 0.8);
		}
	}
	float hollow = 0.0;
	// Round something alive in it: what it throws up, torn and always on the move, and the lace
	// dragged out over the water from it.
	if (beast_white > 0.001) {
		vec2 d = world_pos.xz - beast_at.xy;
		if (dot(d, d) < 900.0) {
			vec2 q = vec2(beast_at.z * d.x - beast_at.w * d.y, beast_at.w * d.x + beast_at.z * d.y);
			float turn = (atan(q.x, q.y) / (2.0 * SEA_PI) + 1.0) * 24.0;
			int i = int(turn);
			float o = length(d) - mix(beast_round[i % 24], beast_round[(i + 1) % 24], fract(turn));
			// (The arms make less of it.)
			for (int j = 0; j < 8; j++) {
				o = min(o, (length(world_pos.xz - beast_arms[j].xy) - beast_arms[j].z) * 1.8);
			}
			o += (sea_noise(still * 0.8 + vec2(sea_t * 0.5, 0.0)) - 0.5) * 1.6 + (sea_noise(still * 2.3 - vec2(0.0, sea_t * 0.9)) - 0.5) * 0.8;
			// It spreads outwards: the same foam twice over, each starting again while the other's
			// at its strongest.
			vec2 out_ = d / max(length(d), 0.1);
			float a = fract(sea_t * 0.4);
			float b = fract(sea_t * 0.4 + 0.5);
			vec3 g = mix(texture(foam_tex, still * 0.42 + 0.37 - out_ * b * 0.45).rgb, texture(foam_tex, still * 0.42 - out_ * a * 0.45).rgb, 1.0 - abs(1.0 - 2.0 * a));
			float g_lace = clamp(g.g * 0.8 + f2.g * 0.4, 0.0, 1.0);
			float c = smoothstep(0.5 + 2.6 * beast_white, -0.3, o) * (0.45 + 0.42 * beast_white);
			float g_thick = g.r * 0.6 + f2.r * 0.4;
			foam = max(foam, smoothstep(1.0 - c, 1.35 - c, g_thick * 0.75 + g_lace * 0.4) * smoothstep(0.0, 0.15, c));
			// (Heaped and hollowed, not a sheet of it.)
			hollow = smoothstep(0.1, 0.6, c) * (1.0 - smoothstep(0.25, 0.75, g_thick * 0.6 + g_lace * 0.5));
			float drain = smoothstep(1.5 + 6.0 * beast_white, 0.2, o) * 0.85 * smoothstep(0.0, 0.2, beast_white);
			foam = max(foam, smoothstep(1.02 - drain, 1.3 - drain, g_lace + 0.18 * g.b) * 0.75 * smoothstep(0.02, 0.25, drain));
		}
	}
	// Whitecaps: only on crests, only when it blows, and streaks of spume down the wind.
	float crest = smoothstep(0.16 + 0.28 * st, 0.30 + 0.60 * st, lift + (r1.b - 0.5) * 0.14);
	float cap = crest * smoothstep(0.12, 0.55, st) * smoothstep(3.0, 9.0, sd) * calm;
	foam = max(foam, smoothstep(1.0 - cap * 0.85, 1.35 - cap * 0.85, lace * 0.7 + r1.a * 0.5) * smoothstep(0.02, 0.3, cap));
	vec2 along = vec2(dot(still, wind), dot(still, vec2(-wind.y, wind.x)));
	float streak = texture(foam_tex, vec2(along.x * 0.035 - sea_t * 0.02, along.y * 0.32)).g;
	foam = max(foam, smoothstep(0.55, 1.0, streak) * smoothstep(0.35, 1.0, st) * 0.35 * smoothstep(1.0, 6.0, sd));
	foam = clamp(foam, 0.0, 1.0);

	// ---- colour ----
	float depth = smoothstep(0.0, 11.0, sd + (r3.b - 0.5) * 3.0);
	depth = max(depth, walled);
	vec3 col = mix(shallow_color, deep_color, depth) * (1.0 - st * 0.3);
	// (Harbour water: no sky's blue in it, and darker under the wall.)
	col *= mix(vec3(1.0), vec3(0.80, 0.84, 0.72) * mix(0.35, 1.0, smoothstep(0.0, 2.4, sd)), walled);
	// Thin at the top, the light comes through it green.
	face *= clamp(big * shelter * (0.45 + st), 0.0, 1.0);
	float through = clamp(lift * (2.6 - 1.7 * min(st, 1.0)), 0.0, 1.0) * 0.45 + face * 0.55;
	col = mix(col, crest_color * (1.0 - st * 0.35), clamp(through, 0.0, 0.8));
	// The shadow under a wave that's standing up.
	col *= 1.0 - 0.4 * clamp(big * shelter * (0.3 + st), 0.0, 1.0) * smoothstep(0.62, 0.84, age) * smoothstep(0.94, 0.84, age) * smoothstep(6.0, 1.5, sd) * smoothstep(-0.2, 0.8, sd);
	vec3 white_c = foam_color * mix(0.8, 1.0, thick) * (1.0 - 0.62 * hollow);
	ALBEDO = mix(col, white_c, foam);

	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), foam * 0.5) + vec3((f1.r - 0.5) * 0.5, 0.0, (f2.r - 0.5) * 0.5) * foam);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// The same ripples again, as big as can just be made out from here (they double in size as
	// they go off, and quicken as they shrink): those are what glint.
	float seen = log2(max(max(length(dFdx(still)), length(dFdy(still))) * 30.0, 1.0));
	float near_size = exp2(floor(seen));
	vec2 g0 = texture(ripple_tex, still / (2.7 * near_size) - wind * sea_t * 0.085 / sqrt(near_size)).rg;
	vec2 g1 = texture(ripple_tex, still / (5.4 * near_size) - wind * sea_t * 0.060 / sqrt(near_size)).rg;
	vec2 gs = slope + (mix(g0, g1, fract(seen)) * 2.0 - 1.0) * (0.55 + 0.35 * st) * mix(0.45, 1.0, calm);
	mirrors = (VIEW_MATRIX * vec4(normalize(vec3(-gs.x, 1.0, -gs.y)), 0.0)).xyz;
	// Far off, the ripples too small to see still scatter the light.
	ROUGHNESS = mix(0.07 + 0.10 * paw * calm + 0.16 * smoothstep(15.0, 90.0, far), 0.9, foam);
	SPECULAR = mix(mix(0.5, 0.95, walled), 0.2, foam);
	METALLIC = 0.0;
	// Sparse, small, slowly pulsing specks; brightest in the wake of the swell.
	float specks = smoothstep(0.955, 0.99, sea_noise(still * 9.0 + vec2(sea_t * 0.12, -sea_t * 0.09)));
	specks *= smoothstep(0.3, 0.9, sea_noise(still * 0.35 + vec2(sea_t * 0.05, 0.0)));
	specks *= 0.5 + 0.5 * sin(sea_t * 1.3 + still.x * 0.9 + still.y * 0.7);
	// Where a wave goes over at night, the same light in the break of it.
	float stirred = amount * white * thick * 0.35;
	EMISSION = vec3(0.15, 0.8, 0.7) * (specks * 0.9 + stirred * 0.5) * night_glow;
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI;
	// The usual shine, with this difference: a lamp always lies broken in the water, from
	// overhead too (where the game turns the lamps' shine down, for the wet street's sake).
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	float a = ROUGHNESS * ROUGHNESS;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float ggx = a * a / (PI * d * d);
	float vis = 0.5 / max(mix(2.0 * nl * max(dot(NORMAL, VIEW), 0.0), nl + max(dot(NORMAL, VIEW), 0.0), a), 0.001);
	// (Clamped both ways: looking right along the light, one less this can round to a hair
	// under nothing, and a power of that isn't a number: a white ball on the water.)
	float f = 0.04 + 0.96 * pow(clamp(1.0 - dot(LIGHT, h), 0.0, 1.0), 5.0);
	float dull = 1.0 - 0.9 * step(0.6, ROUGHNESS);
	float shine = min(ggx * vis * f * nl, 14.0);
	if (LIGHT_IS_DIRECTIONAL) {
		// The sun, or the moon: not a sheet of light but a path of it, all broken up, where
		// each little mirror that happens to face it flashes and is gone.
		float glint = smoothstep(0.30, 0.85, pow(max(dot(normalize(mirrors), h), 0.0), 520.0)) * smoothstep(0.02, 0.10, dot(NORMAL, LIGHT) + 0.06);
		SPECULAR_LIGHT += (shine * 0.16 + glint * 5.0 * (0.25 + 0.75 * f)) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * dull;
	} else {
		SPECULAR_LIGHT += shine * ATTENUATION * LIGHT_COLOR * max(SPECULAR_AMOUNT, 1.0) * dull;
	}
}
