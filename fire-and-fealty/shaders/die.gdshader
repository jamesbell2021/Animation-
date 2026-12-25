shader_type spatial;
// The die: marbled ivory resin, with the number cut into it and rubbed with red. It has a light of its own, because the
// tray is a little scene apart from the table.
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2DArray tex : filter_linear_mipmap, repeat_disable;   // light inside a number, dark outside: tools/make_textures.py
uniform vec3 resin : source_color = vec3(0.93, 0.87, 0.72);
uniform vec3 ink : source_color = vec3(0.56, 0.05, 0.045);
global uniform bool smooth_picture;

const vec3 LAMP = vec3(-0.42, 0.8, 0.43);

varying flat float layer;
varying vec3 facing;
varying vec3 spot;
varying vec3 grain;

void vertex() {
	layer = UV2.x;
	facing = mat3(MODEL_MATRIX) * NORMAL;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	grain = VERTEX;
}

void fragment() {
	vec2 uv = smooth_picture ? UV : (floor(UV * 40.0) + 0.5) / 40.0;
	float inside = texture(tex, vec3(uv, layer)).r - 0.5;
	float soft = max(fwidth(inside), 0.004);
	float cut = smooth_picture ? smoothstep(-soft, soft, inside) : step(0.0, inside);

	vec3 n = normalize(facing);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - spot);
	vec3 lamp = normalize(LAMP);
	if (smooth_picture) {
		// Just inside its outline the number slopes down into the die.
		float step_ = 0.006;
		vec2 slope = vec2(texture(tex, vec3(UV + vec2(step_, 0.0), layer)).r, texture(tex, vec3(UV + vec2(0.0, step_), layer)).r) - 0.5 - inside;
		vec3 across = dFdx(spot) * dFdy(UV).y - dFdy(spot) * dFdx(UV).y;
		vec3 down = dFdy(spot) * dFdx(UV).x - dFdx(spot) * dFdy(UV).x;
		float side = sign(dFdx(UV).x * dFdy(UV).y - dFdx(UV).y * dFdy(UV).x);
		float wall = smoothstep(-0.05, 0.03, inside) * (1.0 - smoothstep(0.08, 0.2, inside));
		n = normalize(n + (normalize(across + vec3(1e-6)) * slope.x + normalize(down + vec3(1e-6)) * slope.y) * side * wall * 9.0);
	}

	float swirl = sin(grain.x * 11.0 + 2.2 * sin(grain.y * 8.0 + grain.z * 5.0)) * sin(grain.z * 9.0 + 1.7 * sin(grain.x * 6.0));
	vec3 body = resin * (1.0 + 0.045 * swirl);
	vec3 coat = mix(body, ink, cut);
	float light = 0.36 + 0.14 * n.y + 0.68 * max(dot(n, lamp), 0.0);
	if (!smooth_picture) {
		light = floor(light * 10.0 + 0.5) / 10.0;
	}
	vec3 lit = coat * light * vec3(1.06, 1.0, 0.92);
	if (smooth_picture) {
		float shine = pow(max(dot(reflect(-lamp, n), eye), 0.0), 38.0);
		float rim = pow(1.0 - max(dot(n, eye), 0.0), 3.0);
		lit += vec3(1.0, 0.96, 0.88) * (shine * 0.42 + rim * 0.12) * (1.0 - 0.6 * cut);
	}
	ALBEDO = clamp(lit, 0.0, 1.0);
}
