shader_type spatial;
// The room round the table. Its lamps are not the game's: they never move, and nothing in there is looked at for long, so
// their light is worked out at the corners and blended across the faces.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;
#include "res://shaders/snap.gdshaderinc"
#include "res://shaders/steady.gdshaderinc"

uniform sampler2DArray tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 lamps[8];                      // where, from the middle of the table top, and how far off it is half as bright
uniform vec4 hues[8] : source_color;
uniform vec3 gloom : source_color;          // what there is where no lamp reaches
uniform vec2 table_half;
uniform vec2 room;                          // from the middle to each wall, and how far down the floor is
uniform float glow = 0.0;                   // 1 for what shines by itself

global uniform vec2 snap_res;
global uniform bool smooth_picture;

varying flat float layer;
varying vec3 lit;

void vertex() {
	layer = UV2.x;
	vec3 p = VERTEX;
	lit = gloom;
	for (int i = 0; i < 8; i++) {
		vec3 d = lamps[i].xyz - p;
		float far = length(d);
		lit += hues[i].rgb * max(0.0, 0.3 + 0.7 * dot(NORMAL, d / max(far, 0.01))) / (1.0 + far * far / (lamps[i].w * lamps[i].w));
	}
	// The table keeps the light off the carpet round its feet, and furniture and walls keep it out of the corners.
	if (p.y < -1.0) {
		lit *= mix(0.16, 1.0, smoothstep(-2.0, 30.0, length(max(abs(p.xz) - table_half, vec2(0.0)))));
	}
	if (NORMAL.y > 0.7 && p.y < 1.0 - room.y) {
		lit *= mix(0.4, 1.0, smoothstep(0.0, 40.0, room.x - max(abs(p.x), abs(p.z))));
	}
	lit = mix(lit, vec3(1.0), glow);
	POSITION = snapped((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, MODELVIEW_NORMAL_MATRIX * NORMAL, PROJECTION_MATRIX, snap_res);
}

void fragment() {
	ALBEDO = clamp((smooth_picture ? steady(tex, UV, layer) : blocky(tex, UV, layer)).rgb * COLOR.rgb * lit, 0.0, 1.0);
}
