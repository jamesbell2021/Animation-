shader_type spatial;
// A painted miniature. Its sculpt and its brushwork are baked (tools/miniatures); the colours are poured in here, so one
// casting serves both sides and every name.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

#include "res://shaders/snap.gdshaderinc"

uniform sampler2D tone : filter_linear_mipmap_anisotropic, repeat_disable;   // black: wash, grey: base coat, white: highlight
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;   // where the second colour goes
uniform sampler2D form : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;   // which way the sculpt faces
uniform sampler2DArray charges : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 pots[25] : source_color;       // the paints, in the order of POTS in tools/miniatures/kit.py. alpha: how metallic
uniform int charge = 0;      // which coat of arms
uniform vec4 tint = vec4(1.0);
uniform float glow = 0.0;

const int MAIN = 3;
const int TRIM = 5;
const int ARMS = 24;

global uniform vec2 snap_res;
global uniform bool smooth_picture;
global uniform vec3 lamp_pos;
global uniform vec4 lamp_col;
global uniform vec4 ambient_col;
global uniform vec4 fire_a;  // xyz position, w brightness
global uniform vec4 fire_b;
global uniform vec4 fire_c;
global uniform vec4 fire_d;

varying flat vec4 first;
varying flat vec4 second;
varying flat float painted_arms;
varying vec2 arms;
varying vec3 spot;
varying float height;

vec3 firelight(vec4 f, vec3 p, vec3 n) {
	vec3 d = f.xyz - p;
	float r2 = dot(d, d);
	return vec3(1.0, 0.52, 0.18) * f.w * max(0.25, dot(n, normalize(d + vec3(0.0, 0.001, 0.0)))) / (1.0 + r2 * 0.35);
}

void vertex() {
	int pot = int(UV2.x * 255.0 + 0.5);
	first = pots[pot];
	second = pots[int(UV2.y * 255.0 + 0.5)];
	painted_arms = float(pot == ARMS);
	arms = CUSTOM0.xy;
	height = VERTEX.y;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = snapped((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, MODELVIEW_NORMAL_MATRIX * NORMAL, PROJECTION_MATRIX, snap_res);
}

void fragment() {
	float brush = texture(tone, UV).r;
	vec3 facing = texture(form, UV).xyz * 2.0 - 1.0;
	vec3 n = normalize(mat3(MODEL_MATRIX) * facing);

	vec4 base = first;
	if (painted_arms > 0.5) {
		base = mix(pots[MAIN], pots[TRIM], texture(charges, vec3(arms, float(charge))).r);
	}
	base = mix(base, second, texture(mask, UV).r);
	if (height < 0.02 && facing.y < -0.7) {
		base = vec4(0.3, 0.27, 0.24, 0.0);      // nobody paints underneath: bare card, seen when a figure is knocked over
		brush = 0.5;
	}
	// Three coats from one pot, as a painter mixes them: a darker, richer wash, the colour itself, and a pale highlight.
	vec3 wash = base.rgb * (0.1 + 0.25 * base.rgb);
	vec3 light = mix(base.rgb, vec3(1.0, 0.93, 0.8), 0.3) * 1.25;
	vec3 coat = brush < 0.5 ? mix(wash, base.rgb, brush * 2.0) : mix(base.rgb, light, brush * 2.0 - 1.0);

	vec3 to_lamp = lamp_pos - spot;
	float reach = clamp(1.25 - dot(to_lamp, to_lamp) / 2600.0, 0.0, 1.0);
	vec3 l = normalize(to_lamp);
	vec3 lit = ambient_col.rgb * (0.75 + 0.25 * n.y) * (0.35 + 0.65 * reach);
	lit += lamp_col.rgb * max(dot(n, l), 0.0) * reach;
	vec3 fire = firelight(fire_a, spot, n) + firelight(fire_b, spot, n) + firelight(fire_c, spot, n) + firelight(fire_d, spot, n);
	lit += fire;

	// Metal shows the room: the dark table below, the lamplit ceiling above. Kept broad, or it would sparkle in a turn.
	vec3 eye = normalize(spot - CAMERA_POSITION_WORLD);
	vec3 r = reflect(eye, n);
	vec3 room = mix(vec3(0.16, 0.12, 0.1), vec3(0.95, 0.93, 0.95), smoothstep(-0.35, 0.95, r.y));
	float shine = max(dot(r, l), 0.0);
	vec3 metal = lit * 0.45 + room * 0.62 * (0.35 + 0.65 * reach) + (lamp_col.rgb * reach * 1.5 + fire) * pow(shine, 14.0);
	vec3 satin = lit + vec3(0.07) * reach * pow(shine, 9.0) / max(coat, vec3(0.25));
	lit = mix(satin, metal, base.a);

	ALBEDO = clamp(coat * tint.rgb * mix(lit, vec3(1.0), glow) * 1.15, 0.0, 1.0);
}
