// Models from 1997, drawn as steadily as a modern machine can. Few corners, 64-texel textures and light worked out
// per corner and blended across the face are always there. The console's faults twinkle when the camera turns, so each
// is a setting of its own and starts switched off:
//  * no sub-pixel precision, so vertices land on whole pixels and models shiver (snap_res)
//  * no perspective correction, so textures swim across big polygons (warp)
//  * one texel picked per pixel, so distant grass boils (smooth_picture off)
#include "res://shaders/snap.gdshaderinc"
#include "res://shaders/steady.gdshaderinc"

// One layer for each swatch of the atlas (MeshKit.atlas), so that no amount of blending mixes one with its neighbour.
uniform sampler2DArray tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cells = 4.0;   // swatches along one side of the atlas the corners' UVs were written for
uniform vec4 tint = vec4(1.0);
// 0 = modern perspective-correct textures, 1 = the full PlayStation swim.
uniform float warp : hint_range(0.0, 1.0) = 0.0;
uniform vec2 scroll = vec2(0.0);
uniform float glow = 0.0;

global uniform vec2 snap_res;
global uniform bool smooth_picture;
global uniform vec3 lamp_pos;
global uniform vec4 lamp_col;
global uniform vec4 ambient_col;
global uniform vec4 fire_a;  // xyz position, w brightness
global uniform vec4 fire_b;
global uniform vec4 fire_c;
global uniform vec4 fire_d;

varying vec3 affine_uv;
varying vec3 lit;
varying flat float layer;

vec3 firelight(vec4 f, vec3 p, vec3 n) {
	vec3 d = f.xyz - p;
	float r2 = dot(d, d);
	return vec3(1.0, 0.52, 0.18) * f.w * max(0.25, dot(n, normalize(d + vec3(0.0, 0.001, 0.0)))) / (1.0 + r2 * 0.35);
}

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 to_lamp = lamp_pos - p;
	float reach = clamp(1.25 - dot(to_lamp, to_lamp) / 2600.0, 0.0, 1.0);
	lit = ambient_col.rgb * (0.75 + 0.25 * n.y) * (0.35 + 0.65 * reach);
	lit += lamp_col.rgb * max(dot(n, normalize(to_lamp)), 0.0) * reach;
	lit += firelight(fire_a, p, n) + firelight(fire_b, p, n) + firelight(fire_c, p, n) + firelight(fire_d, p, n);
	lit = mix(lit, vec3(1.0), glow);

	// CUSTOM0 is the true normal of the face, whatever NORMAL pretends for the sake of rounder shading.
	POSITION = snapped((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, MODELVIEW_NORMAL_MATRIX * CUSTOM0.xyz, PROJECTION_MATRIX, snap_res);
	// Never zero or less, or a face that runs behind the camera would show random bits of the atlas.
	float w = max(POSITION.w, 0.4);
	vec2 cell = floor(UV * cells);
	layer = cell.x + cell.y * cells;
	UV = UV * cells - cell;
	affine_uv = vec3(UV * w, w);
}

void fragment() {
#ifdef GHOST
	// The console faded a thing out by leaving out every other pixel. The holes stay put on the screen while the picture
	// slides under them, so a steady picture is properly see-through instead.
	if (!smooth_picture && mod(floor(FRAGCOORD.x) + floor(FRAGCOORD.y), 2.0) < 1.0) {
		discard;
	}
	ALPHA = smooth_picture ? 0.5 : 1.0;
#endif
	vec2 uv = mix(UV, affine_uv.xy / affine_uv.z, warp) + fract(TIME * scroll / 64.0);   // texels a second
	vec4 t = smooth_picture ? steady(tex, uv, layer) : blocky(tex, uv, layer);
	ALBEDO = clamp(t.rgb * COLOR.rgb * tint.rgb * lit * 1.15, 0.0, 1.0);
}
