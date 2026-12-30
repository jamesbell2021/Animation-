shader_type spatial;
// The island's ground: four tiling layers (grass, dirt, shingle, rock), each real ground
// (art/textures/scans: its colour, its relief, and how open to the sky, how rough and how
// high it is), blended by weights painted per vertex (Terrain.build_mesh); where two meet,
// whatever stands higher comes through. The colour comes from the painted vertex colours,
// the detail from the pictures (each divided by its mean colour, so the palette stays as
// painted). Grass, dirt and shingle are laid on from above; rock from all three sides, so
// the cliffs aren't smeared. A layer that isn't there costs nothing.
// UV.x = rock, UV.y = shingle, UV2.x = dirt, UV2.y = wet (near the sea).

render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_orh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_orh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_orh : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Each one's average colour (art/textures/scans/scans.json).
uniform vec3 grass_mean = vec3(0.0442, 0.0733, 0.0119);
uniform vec3 dirt_mean = vec3(0.0600, 0.0354, 0.0162);
uniform vec3 shingle_mean = vec3(0.1363, 0.1125, 0.0772);
uniform vec3 rock_mean = vec3(0.0750, 0.0710, 0.0622);
// Metres per tile.
uniform float grass_tile = 2.0;
uniform float dirt_tile = 2.0;
uniform float shingle_tile = 1.5;
uniform float rock_tile = 4.0;
uniform float detail = 0.8;          // how far the textures' own colour varies the paint
uniform float bump = 1.0;

// The lighthouse's rock and the holm (Look.crag_mat): 1 draws the rock in beds split by
// joints, tears the turf's edge where it breaks over the rock, and lays the tide's band
// round the foot: a pale line of barnacles, then dark, wet and weedy down to the water.
uniform float strata = 0.0;
uniform float sea_y = -0.35;
// The waves run up it (off for ground far from any sea).
uniform float washed = 0.0;

uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
// How wet the night is (Look.soak).
global uniform float wet;
// How much stands up out of the ground (Settings; see stands.gdshaderinc): 0 none.
global uniform float relief;
// How deep it is between the pebbles, and the clods, and how far off it still shows (m).
uniform float shingle_deep = 0.045;
uniform float dirt_deep = 0.03;
const float RELIEF_FAR = 20.0;

#include "res://shaders/waves.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash1(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// One layer laid on from above: its colour over its average, which way it faces, and how
// open, how rough and how high it is there.
void from_above(sampler2D albedo, sampler2D slopes, sampler2D orh, vec3 mean_colour, vec2 uv, vec2 dx, vec2 dy, vec3 n, out vec3 colour, out vec3 faces, out vec3 stuff) {
	colour = textureGrad(albedo, uv, dx, dy).rgb / mean_colour;
	stuff = textureGrad(orh, uv, dx, dy).rgb;
	// X and Y only: a normal map is kept as two channels. Z is rebuilt.
	vec2 xy = textureGrad(slopes, uv, dx, dy).xy * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
	xy *= bump;
	faces = normalize(vec3(xy.x + n.x, z * n.y, -xy.y + n.z));
}

// How far down the eye's line goes before there's something in its way: 0 at the highest
// crowns, 1 at the bottom of the deepest hollow. `run`: how far across the picture it goes on
// its way there.
float down_to(sampler2D orh, vec2 uv, vec2 dx, vec2 dy, vec2 run, float steps) {
	vec2 size = vec2(textureSize(orh, 0));
	vec2 sx = dx * size;
	vec2 sy = dy * size;
	float copy = max(0.25 * log2(max(dot(sx, sx) * dot(sy, sy), 1e-12)), 0.0);
	float stride = 1.0 / steps;
	float down = 0.0;
	float over = 1.0 - textureLod(orh, uv, copy).b;
	float was = over;
	for (int i = 0; i < 14; i++) {
		if (over <= 0.0 || down >= 1.0) {
			break;
		}
		was = over;
		down += stride;
		over = 1.0 - down - textureLod(orh, uv + run * down, copy).b;
	}
	return down > 0.0 ? down - stride * (1.0 - clamp(was / max(was - over, 1e-4), 0.0, 1.0)) : 0.0;
}

// The rock from one of its three sides.
void from_side(vec2 uv, vec2 dx, vec2 dy, float much, inout vec3 colour, inout vec3 stuff, out vec3 t) {
	colour += textureGrad(rock_albedo, uv, dx, dy).rgb * much;
	stuff += textureGrad(rock_orh, uv, dx, dy).rgb * much;
	vec2 xy = textureGrad(rock_normal, uv, dx, dy).xy * 2.0 - 1.0;
	t = vec3(xy * bump, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void fragment() {
	vec3 n = normalize(wnrm);
	float w_rock = clamp(UV.x, 0.0, 1.0);
	float w_shingle = clamp(UV.y, 0.0, 1.0) * (1.0 - w_rock);
	float w_dirt = clamp(UV2.x, 0.0, 1.0) * (1.0 - w_rock) * (1.0 - w_shingle);
	float w_grass = max(0.0, 1.0 - w_rock - w_shingle - w_dirt);

	float torn = 0.0;
	if (strata > 0.5) {
		// The vertices blend turf into rock over a metre: cut that to a ragged edge.
		float rag = vnoise(wpos.xz * 1.7 + wpos.y) * 0.6 + vnoise(wpos.xz * 6.0 - wpos.y * 3.0) * 0.4;
		float cut = clamp(UV.x, 0.0, 1.0) + (rag - 0.5) * 0.7;
		float hard = smoothstep(0.44, 0.56, cut);
		// The shadow under the turf's lip.
		torn = smoothstep(0.42, 0.56, cut) * (1.0 - smoothstep(0.56, 0.82, cut));
		w_rock = hard;
		w_shingle = clamp(UV.y, 0.0, 1.0) * (1.0 - w_rock);
		w_dirt = clamp(UV2.x, 0.0, 1.0) * (1.0 - w_rock) * (1.0 - w_shingle);
		w_grass = max(0.0, 1.0 - w_rock - w_shingle - w_dirt);
	}

	vec4 w = vec4(w_grass, w_dirt, w_shingle, w_rock);
	vec2 top = wpos.xz;
	vec2 tdx = dFdx(top);
	vec2 tdy = dFdy(top);
	// Pebbles and clods, near to, stand up and hide what's behind them.
	float hollow = 1.0;
	float off = length(VERTEX);
	if (relief > 0.5 && off < RELIEF_FAR && max(w.y, w.z) > 0.3) {
		vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		float much = (1.0 - smoothstep(RELIEF_FAR * 0.5, RELIEF_FAR, off)) * smoothstep(0.3, 0.6, max(w.y, w.z));
		vec2 line = -eye.xz / max(dot(eye, n), 0.24) * much;
		float steps = ceil(mix(14.0, 5.0, smoothstep(0.2, 0.9, eye.y)));
		float down;
		if (w.z >= w.y) {
			line *= shingle_deep;
			down = down_to(shingle_orh, top / shingle_tile, tdx / shingle_tile, tdy / shingle_tile, line / shingle_tile, steps);
		} else {
			line *= dirt_deep;
			down = down_to(dirt_orh, top / dirt_tile, tdx / dirt_tile, tdy / dirt_tile, line / dirt_tile, steps);
		}
		top += line * down;
		hollow = mix(1.0, mix(1.0, 0.45, smoothstep(0.4, 0.95, down)), much);
	}
	vec3 ga = vec3(1.0);
	vec3 da = vec3(1.0);
	vec3 sa = vec3(1.0);
	vec3 ra = vec3(1.0);
	vec3 gn = n;
	vec3 dn = n;
	vec3 sn = n;
	vec3 rn = n;
	vec3 gs = vec3(1.0, 0.85, 0.5);
	vec3 ds = gs;
	vec3 ss = gs;
	vec3 rs = gs;
	if (w.x > 0.01) {
		from_above(grass_albedo, grass_normal, grass_orh, grass_mean, top / grass_tile, tdx / grass_tile, tdy / grass_tile, n, ga, gn, gs);
	}
	if (w.y > 0.01) {
		from_above(dirt_albedo, dirt_normal, dirt_orh, dirt_mean, top / dirt_tile, tdx / dirt_tile, tdy / dirt_tile, n, da, dn, ds);
	}
	if (w.z > 0.01) {
		from_above(shingle_albedo, shingle_normal, shingle_orh, shingle_mean, top / shingle_tile, tdx / shingle_tile, tdy / shingle_tile, n, sa, sn, ss);
	}
	vec3 gdx = dFdx(wpos) / rock_tile;
	vec3 gdy = dFdy(wpos) / rock_tile;
	if (w.w > 0.01) {
		vec3 bw = pow(abs(n), vec3(6.0));
		bw /= (bw.x + bw.y + bw.z);
		// (A side it hardly faces isn't worth the reading.)
		bw *= step(vec3(0.04), bw);
		bw /= (bw.x + bw.y + bw.z);
		vec3 at = wpos / rock_tile;
		vec3 tx = vec3(0.0, 0.0, 1.0);
		vec3 ty = tx;
		vec3 tz = tx;
		ra = vec3(0.0);
		rs = vec3(0.0);
		if (bw.x > 0.0) {
			from_side(at.zy, gdx.zy, gdy.zy, bw.x, ra, rs, tx);
		}
		if (bw.y > 0.0) {
			from_side(at.xz, gdx.xz, gdy.xz, bw.y, ra, rs, ty);
		}
		if (bw.z > 0.0) {
			from_side(at.xy, gdx.xy, gdy.xy, bw.z, ra, rs, tz);
		}
		ra /= rock_mean;
		tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
		ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
		tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
		rn = normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);
	}
	// Where two meet, whatever stands higher is what's seen: pebbles out of the turf, turf in
	// the rock's cracks.
	vec4 stands = w + vec4(gs.b, ds.b, ss.b, rs.b) * 0.55 * step(vec4(0.01), w);
	stands = max(stands - (max(max(stands.x, stands.y), max(stands.z, stands.w)) - 0.22), vec4(0.0)) * step(vec4(0.01), w);
	w = stands / max(stands.x + stands.y + stands.z + stands.w, 0.0001);
	w_grass = w.x;
	w_dirt = w.y;
	w_shingle = w.z;
	w_rock = w.w;
	vec3 stuff = gs * w.x + ds * w.y + ss * w.z + rs * w.w;

	vec3 det = ga * w_grass + da * w_dirt + sa * w_shingle + ra * w_rock;
	det = mix(vec3(1.0), det, detail);
	vec3 paint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float soak = clamp(UV2.y, 0.0, 1.0);
	if (strata > 0.5) {
		float steep = 1.0 - smoothstep(0.55, 0.9, n.y);
		// Where the paint is still half turf, the rock keeps its own grey.
		float lum = dot(paint, vec3(0.35, 0.5, 0.15));
		float green = smoothstep(0.0, 0.35, (paint.g - max(paint.r, paint.b)) / max(paint.g, 0.001));
		paint = mix(paint, vec3(lum) * vec3(1.12, 1.0, 0.86), green * w_rock * 0.85);
		// Beds, a few degrees off level and none the same thickness.
		float y = wpos.y + wpos.x * 0.05 - wpos.z * 0.035 + (vnoise(wpos.xz * 0.45) - 0.5) * 0.5 + (vnoise(wpos.xz * 2.6 + wpos.y) - 0.5) * 0.07;
		float bed = y / 0.46;
		bed += 0.28 * sin(bed * 1.7) + 0.14 * sin(bed * 4.1);
		float id = floor(bed);
		float f = fract(bed);
		float cleft = smoothstep(0.13, 0.0, f) + smoothstep(0.95, 1.0, f) * 0.6;
		float lip = smoothstep(0.72, 0.9, f) * (1.0 - smoothstep(0.93, 1.0, f));
		// Joints: upright cracks, each bed split at its own places.
		vec2 across = abs(n.x) > abs(n.z) ? vec2(wpos.z, 1.0) : vec2(wpos.x, -1.0);
		float s = across.x / 1.15 + hash1(id * 3.7 + across.y) * 7.0 + (vnoise(wpos.xy * 3.0 + wpos.z) - 0.5) * 0.22;
		float js = fract(s);
		float joint = smoothstep(0.045, 0.0, min(js, 1.0 - js)) * step(0.3, hash1(floor(s + 0.5) + id * 13.1));
		float block = 0.8 + 0.4 * hash1(floor(s) * 1.3 + id * 7.7);
		float k = steep * w_rock;
		paint *= mix(1.0, block, k * 0.75);
		paint *= mix(1.0, 1.32, lip * k * 0.7);
		paint *= mix(1.0, 0.26, clamp(cleft + joint, 0.0, 1.0) * k * 0.85);
		// Rain's stain down the faces.
		float run = vnoise(vec2(across.x * 2.4, wpos.y * 0.35));
		paint *= mix(1.0, 0.72, smoothstep(0.55, 0.8, run) * k);
		paint *= 1.0 - torn * 0.62;
		rn = normalize(rn + vec3(0.0, (lip * 0.9 - smoothstep(0.2, 0.0, f) * 1.1) * k, 0.0));
		// The tide's reach.
		float up = wpos.y - sea_y + (vnoise(wpos.xz * 1.3) - 0.5) * 0.28 + (vnoise(wpos.xz * 7.0) - 0.5) * 0.1;
		float reach = 1.0 - smoothstep(0.5, 0.62, up);
		float barn = smoothstep(0.42, 0.52, up) * (1.0 - smoothstep(0.62, 0.76, up)) * step(0.45, vnoise(wpos.xz * 14.0 + wpos.y * 11.0));
		vec3 weed = mix(vec3(0.022, 0.015, 0.005), vec3(0.026, 0.032, 0.008), smoothstep(0.55, 0.9, vnoise(wpos.xz * 1.1)));
		float grown = (1.0 - smoothstep(0.18, 0.4, up)) * smoothstep(0.4, 0.62, vnoise(wpos.xz * 2.3 + 9.0) * 0.7 + vnoise(wpos.xz * 7.0) * 0.35);
		paint = mix(paint, vec3(0.32, 0.31, 0.27), barn * w_rock * 0.4);
		paint *= mix(1.0, 0.42, reach * w_rock);
		paint = mix(paint, weed, grown * w_rock * 0.8);
		paint *= mix(1.0, 0.55, (1.0 - smoothstep(0.1, 0.4, up)) * w_shingle);
		soak = max(soak, reach * w_rock);
		soak = max(soak, (1.0 - smoothstep(0.1, 0.4, up)) * w_shingle * 0.8);
	}
	vec3 look = clamp(paint * det * hollow, vec3(0.0), vec3(1.0));
	float white = 0.0;
	float film = 0.0;
	if (washed > 0.5) {
		vec3 wash = sea_wash(wpos, sea_y, foam_tex);
		look *= mix(1.0, 0.55, wash.x * (1.0 - soak * 0.7));
		soak = max(soak, wash.x);
		film = wash.z;
		look = mix(look, look * 0.6 + vec3(0.022, 0.045, 0.042), film * 0.7);
		white = wash.y;
		look = mix(look, vec3(0.58, 0.62, 0.62), white);
	}
	// The night's own wet: turf only a little, earth and rock dark and shining, water lying in
	// the low places of the worn ground.
	float rain = wet * (1.0 - soak) * (w_grass * 0.35 + w_dirt + w_shingle * 0.8 + w_rock * 0.9);
	look *= mix(1.0, 0.72, rain);
	float lies = smoothstep(0.60, 0.68, vnoise(wpos.xz * 0.55) * 0.65 + vnoise(wpos.xz * 1.9 + 4.0) * 0.35 + (0.45 - ds.b) * 0.3) * smoothstep(0.985, 0.998, n.y) * w_dirt * smoothstep(0.5, 1.0, wet);
	look *= mix(1.0, 0.5, lies);
	ALBEDO = look;

	vec3 nw = normalize(gn * w_grass + dn * w_dirt + sn * w_shingle + rn * w_rock + n * 0.001);
	nw = normalize(mix(nw, n, max(film * 0.7, lies * 0.9)));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float rough = min(stuff.g * (1.1 * w_grass + 1.08 * w_dirt + 0.97 * w_shingle + 1.0 * w_rock), 1.0);
	rough = mix(rough, 0.2 + 0.32 * rough, rain * 0.85);
	rough = mix(rough, 0.18, lies);
	ROUGHNESS = mix(mix(mix(rough, 0.18 + 0.2 * rough, soak), 0.10, film), 0.85, white);
	SPECULAR = mix(0.3, 0.55, max(soak, rain * 0.6));
	AO = mix(stuff.r, 1.0, max(film, lies));
	AO_LIGHT_AFFECT = 0.35;
}
