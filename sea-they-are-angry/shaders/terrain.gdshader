shader_type spatial;
// The island's ground: four tiling layers (grass, dirt, shingle, rock) blended by
// weights painted per vertex (Terrain.build_mesh). The colour comes from the painted
// vertex colours, the detail from the textures (each divided by its mean colour, so
// the palette stays as painted), and the relief from their normal maps. Grass, dirt
// and shingle are projected from above; rock is projected from all three sides
// (triplanar), so the cliffs aren't smeared.
// UV.x = rock, UV.y = shingle, UV2.x = dirt, UV2.y = wet (near the sea).

render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 grass_mean = vec3(0.04, 0.07, 0.01);
uniform vec3 dirt_mean = vec3(0.06, 0.035, 0.017);
uniform vec3 shingle_mean = vec3(0.13, 0.11, 0.075);
uniform vec3 rock_mean = vec3(0.07, 0.068, 0.06);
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

vec3 tn(sampler2D s, vec2 uv) {
	// X and Y only: Godot may keep a normal map as two channels. Z is rebuilt.
	vec2 xy = texture(s, uv).xy * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
	return vec3(xy * bump, z);
}

// A tangent-space normal projected from above, onto the surface (whiteout blend).
vec3 top_normal(vec3 t, vec3 n) {
	return normalize(vec3(t.x + n.x, abs(t.z) * n.y, -t.y + n.z));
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

	vec2 top = wpos.xz;
	vec3 ga = texture(grass_albedo, top / grass_tile).rgb / grass_mean;
	vec3 da = texture(dirt_albedo, top / dirt_tile).rgb / dirt_mean;
	vec3 sa = texture(shingle_albedo, top / shingle_tile).rgb / shingle_mean;
	vec3 gn = top_normal(tn(grass_normal, top / grass_tile), n);
	vec3 dn = top_normal(tn(dirt_normal, top / dirt_tile), n);
	vec3 sn = top_normal(tn(shingle_normal, top / shingle_tile), n);

	// Rock from three sides.
	vec3 bw = pow(abs(n), vec3(6.0));
	bw /= (bw.x + bw.y + bw.z);
	vec2 ux = wpos.zy / rock_tile;
	vec2 uy = wpos.xz / rock_tile;
	vec2 uz = wpos.xy / rock_tile;
	vec3 ra = (texture(rock_albedo, ux).rgb * bw.x + texture(rock_albedo, uy).rgb * bw.y + texture(rock_albedo, uz).rgb * bw.z) / rock_mean;
	vec3 tx = tn(rock_normal, ux);
	vec3 ty = tn(rock_normal, uy);
	vec3 tz = tn(rock_normal, uz);
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 rn = normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);

	vec3 det = ga * w_grass + da * w_dirt + sa * w_shingle + ra * w_rock;
	det = mix(vec3(1.0), det, detail);
	vec3 paint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float wet = clamp(UV2.y, 0.0, 1.0);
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
		wet = max(wet, reach * w_rock);
		wet = max(wet, (1.0 - smoothstep(0.1, 0.4, up)) * w_shingle * 0.8);
	}
	vec3 look = clamp(paint * det, vec3(0.0), vec3(1.0));
	float white = 0.0;
	float film = 0.0;
	if (washed > 0.5) {
		vec3 wash = sea_wash(wpos, sea_y, foam_tex);
		look *= mix(1.0, 0.55, wash.x * (1.0 - wet * 0.7));
		wet = max(wet, wash.x);
		film = wash.z;
		look = mix(look, look * 0.6 + vec3(0.022, 0.045, 0.042), film * 0.7);
		white = wash.y;
		look = mix(look, vec3(0.58, 0.62, 0.62), white);
	}
	ALBEDO = look;

	vec3 nw = normalize(gn * w_grass + dn * w_dirt + sn * w_shingle + rn * w_rock + n * 0.001);
	nw = normalize(mix(nw, n, film * 0.7));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ROUGHNESS = mix(mix(mix(0.92 - 0.1 * w_shingle, 0.35, wet), 0.10, film), 0.85, white);
	SPECULAR = mix(0.3, 0.6, wet);
}
