shader_type spatial;
// How a PlayStation drew a triangle:
//  * no sub-pixel precision, so vertices land on whole pixels and models shimmer as they move
//  * no perspective correction, so textures swim across big polygons
//  * lighting worked out per corner and blended across the face, in screen (gamma) space
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;
#include "res://shaders/snap.gdshaderinc"

// Comes with smaller copies of itself (MeshKit.atlas), because the far side of the board squeezes a
// 64-texel swatch into ten pixels, and picking one texel in six makes the grass boil as the camera moves.
uniform sampler2D tex : filter_nearest_mipmap, repeat_disable;
// The smallest copy in which swatches haven't run together.
uniform float last_copy = 6.0;
// Below zero is crisper and livelier, above is calmer and flatter.
uniform float soften = 0.35;
uniform vec4 tint = vec4(1.0);
// 0 = modern perspective-correct textures, 1 = the full PlayStation swim.
uniform float warp : hint_range(0.0, 1.0) = 0.75;
// Screen-door see-through: the console's way of fading something out.
uniform bool ghost = false;
uniform vec2 scroll = vec2(0.0);
uniform float glow = 0.0;

global uniform vec2 snap_res;
global uniform vec3 lamp_pos;
global uniform vec4 lamp_col;
global uniform vec4 ambient_col;
global uniform vec4 fire_a;  // xyz position, w brightness
global uniform vec4 fire_b;
global uniform vec4 fire_c;
global uniform vec4 fire_d;

varying vec3 affine_uv;
varying vec3 lit;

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
	affine_uv = vec3(UV * w, w);
}

void fragment() {
	if (ghost && mod(floor(FRAGCOORD.x) + floor(FRAGCOORD.y), 2.0) < 1.0) {
		discard;
	}
	vec2 uv = mix(UV, affine_uv.xy / affine_uv.z, warp);
	// How many texels go by per pixel says which copy to use. Whole copies only: no blending between them in 1997.
	vec2 texels = vec2(textureSize(tex, 0));
	vec2 dx = dFdx(uv) * texels;
	vec2 dy = dFdy(uv) * texels;
	float copy = clamp(floor(0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 0.0001)) + 0.5 + soften), 0.0, last_copy);
	if (scroll != vec2(0.0)) {
		// Slide inside one 64-texel tile of the 4x4 atlas, a whole texel at a time.
		vec2 tile = floor(uv * 4.0);
		uv = (tile + fract(uv * 4.0 + floor(TIME * scroll) / 64.0)) / 4.0;
	}
	vec3 c = textureLod(tex, uv, copy).rgb * COLOR.rgb * tint.rgb * lit * 1.15;
	ALBEDO = clamp(c, 0.0, 1.0);
}
