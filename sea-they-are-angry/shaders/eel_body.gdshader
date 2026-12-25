shader_type spatial;
// The Eel's long body. eel.gd says only where the points along it are (tail first, the head
// last): a skin of rings and the fin down its back are drawn through them here.
render_mode cull_disabled;

const int COUNT = 19;
uniform vec3 pts[COUNT];
// Which way its back is at each (eel.gd's _ups).
uniform vec3 ups[COUNT];
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Red and green, the way the surface faces; blue, how dull it is.
uniform sampler2D bumps : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec2 at_;
varying float fin_;

vec3 along(float t) {
	float f = clamp(t, 0.0, 1.0) * float(COUNT - 1);
	int i = min(int(f), COUNT - 2);
	float u = f - float(i);
	vec3 a = pts[max(i - 1, 0)];
	vec3 b = pts[i];
	vec3 c = pts[i + 1];
	vec3 d = pts[min(i + 2, COUNT - 1)];
	return 0.5 * (2.0 * b + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u);
}

void vertex() {
	// UV: round the body, and along it (0 the tail). UV2.x: how far along, in widths of the skin.
	// COLOR: red for the fin, green for its edge, blue how far it's torn there.
	float t = UV.y;
	vec3 c = along(t);
	vec3 fwd = along(min(1.0, t + 0.004)) - along(max(0.0, t - 0.004));
	float l = length(fwd);
	fwd = l > 0.0001 ? fwd / l : vec3(0.0, 0.0, 1.0);
	float at_pt = clamp(t, 0.0, 1.0) * float(COUNT - 1);
	int pt = min(int(at_pt), COUNT - 2);
	vec3 side = cross(fwd, mix(ups[pt], ups[pt + 1], smoothstep(0.0, 1.0, at_pt - float(pt))));
	l = length(side);
	side = l > 0.01 ? side / l : vec3(1.0, 0.0, 0.0);
	vec3 up = cross(side, fwd);
	// eel.gd's _body_radius, with a ripple of muscle going down it.
	float r = mix(0.05, 0.62, smoothstep(0.0, 0.28, t)) * mix(1.0, 0.70, smoothstep(0.72, 0.94, t));
	r *= 1.0 + 0.035 * sin(UV2.x * 8.0 - TIME * 3.2);
	// Its end goes down inside the neck of the head.
	float in_ = smoothstep(0.35, 0.97, distance(c, pts[COUNT - 1]));
	r *= mix(0.55, 1.0, in_);
	float a = UV.x * TAU;
	vec3 n = side * cos(a) + up * sin(a);
	// On the inside of a tight bend its rings would pass through each other: the skin's
	// drawn in there, to stay this side of what it bends about.
	vec3 off = n * r;
	vec3 d1 = c - along(max(0.0, t - 0.014));
	vec3 d2 = along(min(1.0, t + 0.014)) - c;
	float l1 = length(d1);
	float l2 = length(d2);
	if (l1 > 0.0005 && l2 > 0.0005) {
		vec3 bend = (d2 / l2 - d1 / l1) / (0.5 * (l1 + l2));
		float k = length(bend);
		if (k > 0.05) {
			float m = dot(off, bend) / k;
			float x = m * k / 0.78;
			if (m > 0.0) {
				off -= bend / k * (m - m / pow(1.0 + x * x * x * x, 0.25));
			}
		}
	}
	at_ = vec2(UV.x, UV2.x);
	fin_ = COLOR.r;
	if (COLOR.r > 0.5) {
		float tall = 0.40 * smoothstep(0.05, 0.30, t) * smoothstep(0.55, 1.05, distance(c, pts[COUNT - 1])) * mix(0.55, 1.0, COLOR.b);
		tall *= mix(1.0, 0.62, smoothstep(0.72, 0.94, t));
		VERTEX = c + up * (r * 0.95 + COLOR.g * tall) + side * COLOR.g * 0.07 * sin(UV2.x * 11.0 - TIME * 4.0);
		NORMAL = side;
		TANGENT = up;
		BINORMAL = -fwd;
	} else {
		VERTEX = c + off;
		NORMAL = n;
		TANGENT = up * cos(a) - side * sin(a);
		BINORMAL = -fwd;
	}
}

void fragment() {
	vec3 b = texture(bumps, at_).rgb;
	vec3 col = texture(skin, at_).rgb;
	if (fin_ > 0.5) {
		// Thin and dark, with the light coming through it a little. (As pale as the skin, it
		// was a white rag across the neck wherever the lamp caught it.)
		float edge = UV.x;
		float spine = 0.5 + 0.5 * cos(at_.y * 34.0);
		col *= mix(0.30, 0.16, edge) * mix(0.7, 1.25, spine);
		BACKLIGHT = vec3(0.030, 0.022, 0.010) * edge;
	}
	ALBEDO = col * vec3(0.66, 0.68, 0.60);
	NORMAL_MAP = vec3(b.rg, 1.0);
	// (Any bumpier or shinier and a flash of lightning makes foil of it.)
	NORMAL_MAP_DEPTH = 0.30;
	ROUGHNESS = clamp(b.b * 0.80 + 0.20, 0.30, 1.0);
	SPECULAR = 0.22;
	if (fin_ > 0.5) {
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
	// The night sky along its edges, so that its dark side is told from the dark.
	float toward = dot(NORMAL, VIEW);
	EMISSION = vec3(0.030, 0.052, 0.066) * pow(1.0 - clamp(toward, 0.0, 1.0), 3.0) * smoothstep(-0.3, 0.0, toward) + col * vec3(0.05, 0.07, 0.085);
}
