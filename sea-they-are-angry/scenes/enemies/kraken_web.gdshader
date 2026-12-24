shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// The skin between two of the kraken's arms, near their roots: hung between the same two
// curves the arms themselves are swept along (kraken_arm.gdshader), so it never parts
// from them. The mesh is a flat sheet: UV.x from one arm to the other, UV.y from the
// body out.

uniform vec3 one[18];
uniform vec3 two[18];
/// How far out along the arms it runs, in points of the curve: at the arms, and at the
/// middle of its hem.
uniform float reach = 11.0;
uniform float hem = 5.0;
uniform vec3 middle;
uniform float sea = -0.35;
uniform float awash = 1.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 pale : source_color = vec3(1.0);
uniform float clock = 0.0;

varying vec3 upward;

vec3 along_one(float f) {
	int i = clamp(int(f), 0, 16);
	return mix(one[i], one[i + 1], f - float(i));
}

vec3 along_two(float f) {
	int i = clamp(int(f), 0, 16);
	return mix(two[i], two[i + 1], f - float(i));
}

vec3 sheet(vec2 q) {
	float edge = abs(q.x * 2.0 - 1.0);
	float f = q.y * mix(hem, reach, pow(edge, 2.2));
	vec3 a = along_one(f), b = along_two(f);
	vec3 p = mix(a, b, q.x);
	float wide = distance(a, b);
	float open = 4.0 * q.x * (1.0 - q.x);
	vec3 out_ = p - middle;
	out_.y *= 0.3;
	out_ = normalize(out_ + vec3(0.0001));
	// It bellies out and sags between the arms, and gathers in folds toward the body.
	p += (out_ * 0.14 - vec3(0.0, 0.03, 0.0)) * wide * open * q.y;
	p.y += 0.55 * smoothstep(0.0, 0.3, q.y);
	p += (out_ + vec3(0.0, 0.6, 0.0)) * sin(q.x * 25.1 + 0.6 * sin(clock * 0.7)) * 0.11 * open * smoothstep(0.1, 0.5, q.y);
	p.y += 0.12 * sin(clock * 1.3 + q.x * 3.0 + middle.x) * open * q.y;
	// Near the water it floats, awash, rather than sinking out of sight.
	p.y += max(sea + 0.10 - p.y, 0.0) * 0.92 * smoothstep(0.08, 0.35, q.y) * awash;
	return p;
}

void vertex() {
	vec3 p = sheet(UV);
	vec3 du = sheet(UV + vec2(0.02, 0.0)) - sheet(UV - vec2(0.02, 0.0));
	vec3 dv = sheet(UV + vec2(0.0, 0.03)) - sheet(max(UV - vec2(0.0, 0.03), vec2(0.0)));
	vec3 n = cross(du, dv);
	VERTEX = p;
	NORMAL = dot(n, n) > 0.0000001 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	NORMAL *= sign(NORMAL.y + 0.0001);
	upward = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	// The back's hide from the arms' own sheet, thin and paler toward the hem, with veins.
	vec3 c = texture(albedo_tex, vec2(0.12 + UV.y * 0.22, 0.03 + 0.13 * abs(UV.x - 0.5) * 2.0)).rgb;
	float vein = pow(abs(sin(UV.x * 12.56 + sin(UV.y * 9.0) * 0.7)), 14.0);
	c = mix(c, c * vec3(1.5, 0.95, 0.85), vein * 0.5);
	c = mix(c, vec3(0.42, 0.30, 0.26), smoothstep(0.86, 1.0, UV.y) * 0.45);
	ALBEDO = c * pale;
	vec3 n = normalize(upward);
	float over = dot(n, VIEW);
	NORMAL = over < 0.0 ? -n : n;
	if (over < 0.0) {
		ALBEDO = mix(c, vec3(0.45, 0.33, 0.29), 0.6) * pale;
	}
	ROUGHNESS = 0.42;
	SPECULAR = 0.45;
	RIM = 0.3;
	RIM_TINT = 0.5;
	BACKLIGHT = vec3(0.10, 0.04, 0.03);
}
