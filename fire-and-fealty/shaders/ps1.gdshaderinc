// The scenery and everything else on and round the table. It is painted the way the figures are (miniature.gdshader): each
// surface has its brushwork and its relief on a sheet, and the lamp is worked out for every pixel, so that it catches the
// edge of a stone. The faults of the 1990s console this game takes after twinkle when the camera turns, so each is a
// setting of its own and starts switched off:
//  * no sub-pixel precision, so vertices land on whole pixels and models shiver (snap_res)
//  * no perspective correction, so textures swim across big polygons (warp)
//  * one texel picked per pixel, so distant grass boils (smooth_picture off)
#include "res://shaders/snap.gdshaderinc"
#include "res://shaders/steady.gdshaderinc"

// One layer for each surface on the sheet (MeshKit.dress), so that no amount of blending mixes one with its neighbour.
uniform sampler2DArray tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray form : filter_linear_mipmap_anisotropic, repeat_enable;   // red and green: the way the relief faces. blue: gloss
uniform float relief = 0.0;   // 1 if there is a sheet of it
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
varying vec3 spot;
varying vec3 facing;
varying flat float layer;

vec3 firelight(vec4 f, vec3 p, vec3 n) {
	if (f.w <= 0.0) {
		return vec3(0.0);
	}
	vec3 d = f.xyz - p;
	float r2 = dot(d, d);
	return vec3(1.0, 0.52, 0.18) * f.w * max(0.25, dot(n, normalize(d + vec3(0.0, 0.001, 0.0)))) / (1.0 + r2 * 0.35);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = mat3(MODEL_MATRIX) * NORMAL;
	POSITION = snapped((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, MODELVIEW_NORMAL_MATRIX * NORMAL, PROJECTION_MATRIX, snap_res);
	// Never zero or less, or a face that runs behind the camera would show random bits of the sheet.
	float w = max(POSITION.w, 0.4);
	layer = UV2.x;
	affine_uv = vec3(UV * w, w);
}

// Leans the face's normal the way its relief does. Which way the sheet lies on the face is told from how it slides from
// one pixel to the next, which saves every corner carrying it.
vec3 carved(vec3 n, vec2 lean, vec2 uv) {
	vec3 px = dFdx(spot), py = dFdy(spot);
	vec2 ux = dFdx(uv), uy = dFdy(uv);
	vec3 a = cross(py, n), b = cross(n, px);
	vec3 along = a * ux.x + b * uy.x, down = a * ux.y + b * uy.y;
	float most = max(dot(along, along), dot(down, down));
	if (most < 1e-14) {
		return n;
	}
	lean *= inversesqrt(most) * sign(dot(px, a));
	return normalize(n * sqrt(max(0.05, 1.0 - min(1.0, dot(lean, lean) * most))) + along * lean.x + down * lean.y);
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
	vec2 uv = mix(UV, affine_uv.xy / affine_uv.z, warp) + scroll * TIME / 64.0;
	vec4 t = smooth_picture ? steady(tex, uv, layer) : blocky(tex, uv, layer);
	vec3 n = normalize(facing);
	float gloss = 0.0;
	if (relief > 0.0) {
		vec3 f = texture(form, vec3(uv, layer), calm + 0.4).xyz;   // light flashes more than paint does
		n = carved(n, (f.xy * 2.0 - 1.0) * relief, uv);
		gloss = f.z;
	}

	vec3 to_lamp = lamp_pos - spot;
	float reach = clamp(1.25 - dot(to_lamp, to_lamp) / 2600.0, 0.0, 1.0);
	vec3 l = normalize(to_lamp);
	vec3 lit = ambient_col.rgb * (0.75 + 0.25 * n.y) * (0.35 + 0.65 * reach);
	lit += lamp_col.rgb * max(dot(n, l), 0.0) * reach;
	lit += firelight(fire_a, spot, n) + firelight(fire_b, spot, n) + firelight(fire_c, spot, n) + firelight(fire_d, spot, n);
	vec3 r = reflect(normalize(spot - CAMERA_POSITION_WORLD), n);
	// Broad enough that it slides over the water instead of sparkling on it.
	vec3 shine = gloss * reach * (lamp_col.rgb * pow(max(dot(r, l), 0.0), 18.0) * 0.55 + vec3(0.07, 0.075, 0.085) * smoothstep(0.0, 1.0, r.y));
	ALBEDO = clamp((t.rgb * COLOR.rgb * tint.rgb * mix(lit, vec3(1.0), glow) + shine) * 1.15, 0.0, 1.0);
}
