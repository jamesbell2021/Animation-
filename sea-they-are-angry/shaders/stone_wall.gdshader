shader_type spatial;
// Stone, brick, slate and tile that stand out of the wall or the roof they're in: the look
// Look.textured() gives a surface, with depth (stands.gdshaderinc). A wall's joints are cut
// back into it, a roof's slates lie one over the next, and lamps rake across them.
//
// The picture is laid on a piece from whichever side that piece faces, in its own space, so
// what's built in code needs no texture coordinates; or by the mesh's own (`by_uv`: a roof,
// whose courses follow its eaves; the quay's ashlar).
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Red: how open to the sky; green: how rough; blue: how high it stands.
uniform sampler2D orh_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
// Repeats of the picture to a metre (or to one of the mesh's own units).
uniform float repeats = 1.0;
uniform bool by_uv = false;
uniform float rough = 1.0;
// How much of its roughness it keeps when it's soaked (Look.KEEPS).
uniform float keeps = 1.0;
uniform float bump = 1.0;
uniform float shines = 0.5;
global uniform float wet;

#include "res://shaders/stands.gdshaderinc"

#include "res://shaders/wet_shine.gdshaderinc"

varying vec3 here;
varying vec3 faces;

void vertex() {
	here = VERTEX;
	faces = NORMAL;
	// (Vertex colours are painted as the eye sees them: made light for the sums.)
	COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	vec2 at = UV;
	if (!by_uv) {
		vec3 f = abs(faces);
		if (f.y >= f.x && f.y >= f.z) {
			at = here.xz;
		} else if (f.x >= f.z) {
			at = vec2(here.z, -here.y);
		} else {
			at = vec2(here.x, -here.y);
		}
	}
	at *= repeats;
	vec2 dx = dFdx(at);
	vec2 dy = dFdy(at);
	// How the picture runs over the wall, as the eye has it: repeats to a metre, each way.
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 a = cross(py, NORMAL);
	vec3 b = cross(NORMAL, px);
	float area = dot(px, a);
	area = abs(area) < 1e-14 ? 1e-14 : area;
	vec3 across = (a * dx.x + b * dy.x) / area;
	vec3 down_it = (a * dx.y + b * dy.y) / area;
	way_across = across;
	way_up = -down_it;
	way_out = NORMAL;
	fine = fine_copy(dx, dy);
	stood = found(at, vec3(dot(VIEW, across), dot(VIEW, down_it), dot(VIEW, NORMAL)), length(VERTEX), fine, 0.0);
	at = stood.xy;

	vec3 orh = textureGrad(orh_tex, at, dx, dy).rgb;
	vec3 base = textureGrad(albedo_tex, at, dx, dy).rgb * tint * COLOR.rgb;
	// It's darker down in the joints.
	ALBEDO = base * mix(1.0, mix(0.4, 1.0, smoothstep(0.05, 0.55, stood.z)), stood.w);
	ROUGHNESS = min(rough * orh.g * mix(1.0, keeps, wet), 1.0);
	SPECULAR = shines;
	AO = orh.r;
	AO_LIGHT_AFFECT = 0.3;
	// (A normal map is kept as two channels: the third's worked out.)
	vec2 leans = textureGrad(normal_tex, at, dx, dy).xy * 2.0 - 1.0;
	float out_of = sqrt(max(0.0, 1.0 - dot(leans, leans)));
	leans *= bump;
	NORMAL = normalize(normalize(across) * leans.x - normalize(down_it) * leans.y + NORMAL * out_of);
	f0 = 0.16 * shines * shines;
	moon = moon_glint;
}
