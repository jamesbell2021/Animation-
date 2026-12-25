shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
// White water in the air (FX._sheet): gouts of it thrown up off the sea, from a picture of
// four (art/source/textures/build_whitewater.py). It goes up whole, tears into strings and
// comes down as drops; and it's white by whatever light there is, from any side of it.

uniform sampler2D bursts : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// How much of the sun or the moon it takes (main.gd): by moonlight a wall of it is grey.
global uniform float smoke_lit;

varying flat vec2 cell;
varying flat vec2 turn;
varying flat float flip;
varying flat float odd;
varying float age;

void vertex() {
	mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	turn = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	vec2 p = VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	VERTEX = vec3(turn.x * p.x - turn.y * p.y, turn.y * p.x + turn.x * p.y, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	odd = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float k = floor(odd * 3.999);
	cell = vec2(mod(k, 2.0), floor(k * 0.5));
	flip = step(0.5, fract(odd * 17.0));
	age = INSTANCE_CUSTOM.y;
}

void fragment() {
	vec2 uv = clamp(vec2(mix(UV.x, 1.0 - UV.x, flip), UV.y), 0.004, 0.996);
	vec4 s = texture(bursts, (cell + uv) * 0.5);
	// The thin of it goes first.
	float cut = mix(0.05, 0.74, pow(clamp(age, 0.0, 1.0), 1.3));
	// And what's left goes to drops: never big flakes of it.
	float torn = texture(noise, uv * vec2(9.0, 6.0) + odd * 7.0).r * 0.6 + texture(noise, uv * vec2(23.0, 15.0) - odd * 5.0).r * 0.4;
	float much = s.a - (torn - 0.32) * 1.5 * smoothstep(0.05, 0.6, age);
	float a = smoothstep(cut, cut + 0.26, much) * min(COLOR.a * 1.6, 1.0);
	float d = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	a *= smoothstep(0.0, 0.25, VERTEX.z - behind.z / behind.w);
	// (Nor right across the camera's nose.)
	a *= smoothstep(1.0, 4.0, -VERTEX.z);
	vec2 n = s.rg * 2.0 - 1.0;
	n.x = mix(n.x, -n.x, flip);
	n = vec2(turn.x * n.x - turn.y * n.y, turn.y * n.x + turn.x * n.y);
	NORMAL = vec3(n, sqrt(max(0.02, 1.0 - dot(n, n))));
	ALBEDO = COLOR.rgb * mix(0.55, 1.2, s.b);
	ROUGHNESS = 1.0;
	ALPHA = a;
}

void light() {
	// Through it as well as off it. (Spray is white: it takes less of a light's colour than
	// of its strength, or by a blue moon it's blue.)
	float d = 0.5 + 0.5 * dot(NORMAL, LIGHT);
	vec3 lit = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, 0.5);
	DIFFUSE_LIGHT += mix(0.42, 1.0, d) * ATTENUATION * lit / PI * (LIGHT_IS_DIRECTIONAL ? 1.25 * smoke_lit : 0.32);
}
