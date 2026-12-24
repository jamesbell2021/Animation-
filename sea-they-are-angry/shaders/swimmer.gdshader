shader_type spatial;
// A fish, drawn one or a shoal at a time (MultiMesh). It swims by bending: a wave runs
// down it from the nose, wider toward the tail. The sea is drawn solid, so a fish under
// it is put, in depth only, just above the surface along the eye's line to it: it shows
// through the water where it is, and is still hidden by a quay or a hull in front of it.
// The deeper it lies the more the water takes of it.
//
// INSTANCE_CUSTOM: where the wave has got to; how hard it swims; how it catches the
// light as it turns; how much of it is there (0 to 1).
render_mode cull_disabled, depth_draw_always;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float sea_y = -0.35;
// 1: may be under water. 0: out of it (a fish on a line, or in the hand).
uniform float under = 1.0;
uniform vec3 water : source_color = vec3(0.05, 0.17, 0.18);
uniform float murk = 0.75;
// A lone fish has no instance data: these stand in for it.
uniform bool alone = false;
uniform vec4 lone = vec4(0.0, 0.5, 0.0, 1.0);
uniform float bend = 0.0;

#include "res://shaders/waves.gdshaderinc"

varying float down;
// How much of what's under water can be seen from here: looking across it, only sky.
varying float clear;
varying vec4 own;

void vertex() {
	own = alone ? lone : INSTANCE_CUSTOM;
	float k = clamp(VERTEX.z + 0.5, 0.0, 1.1);
	float wave = sin(own.x - k * 4.6) * own.y * (0.012 + 0.12 * k * k);
	// Turning or hanging, the whole of it curves.
	VERTEX.x += wave + bend * (k - 0.35) * (k - 0.35);
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	down = under > 0.5 ? max(0.0, sea_y - w.y) : 0.0;
	// (Water makes what's in it look shallower than it is.)
	if (down > 0.0) {
		w.y = sea_y - down * 0.75;
		w.x += sin(TIME * 1.9 + w.z * 2.3) * 0.02 * down;
	}
	clear = down > 0.0 ? smoothstep(0.16, 0.5, normalize(INV_VIEW_MATRIX[3].xyz - w.xyz).y) : 1.0;
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * w;
	if (down > 0.0) {
		vec3 eye = INV_VIEW_MATRIX[3].xyz;
		// (Just over whatever wave is above it.)
		vec2 slope;
		float plane = sea_y + sea_swell(w.xz, slope).y + 0.14 + 0.25 * storm;
		if (eye.y > plane + 0.05) {
			vec3 q = eye + (w.xyz - eye) * ((plane - eye.y) / (w.y - eye.y));
			vec4 qc = PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
			float z = qc.z / qc.w;
			z += (clip.z / clip.w - z) * 0.04;
			clip.z = z * clip.w;
		}
	}
	POSITION = clip;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float lost = 1.0 - exp(-down * murk);
	ALBEDO = mix(c, water, lost * 0.85);
	ROUGHNESS = mix(0.32, 0.9, step(0.001, down));
	SPECULAR = mix(0.6, 0.1, step(0.001, down));
	EMISSION = c * own.z * (1.0 - lost);
	if (under > 0.5) {
		ALPHA = clamp(own.w * clear * mix(1.0, 0.38, clamp(down * 0.55, 0.0, 1.0)), 0.0, 1.0);
	}
}
