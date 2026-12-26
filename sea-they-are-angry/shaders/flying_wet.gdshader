shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Wet things in the air: slime, spit and thrown water (FX, HordeGore). Each is a card
// turned to the eye along the way it flies, drawn as what it is: a round drop with a
// string of it trailing behind, beaded, thinning to nothing. Close to, it's no thicker
// than slime is; from overhead it's as wide as it needs to be to be seen from there.

// Half its width close to (m), its length, and how much wider it is for each metre off.
uniform float thick = 0.005;
uniform float longer = 0.09;
uniform float far_off = 0.0007;
// 1: slime, murky right through. 0: water, clear in the middle.
uniform float murk = 1.0;

varying vec3 side;
varying flat float odd;
varying float near;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float off = max(length(to), 0.01);
	to /= off;
	float size = max(length(MODEL_MATRIX[1].xyz), 0.0001);
	vec3 along = MODEL_MATRIX[1].xyz / size;
	vec3 across = cross(along, to);
	float turned = length(across);
	across = turned > 0.02 ? across / turned : normalize(cross(vec3(0.31, 0.9, 0.31), to));
	float wide = max(thick, off * far_off);
	float tall = max(longer, 2.6 * wide);
	// (Coming straight at the eye a string's a dot, not nothing.)
	vec3 up = cross(to, across) * 2.2 * wide + along * tall;
	vec3 p = at + (across * VERTEX.x * 2.0 * wide * 1.5 + up * VERTEX.y) * size;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	side = normalize((VIEW_MATRIX * vec4(across, 0.0)).xyz);
	NORMAL = vec3(0.0, 0.0, 1.0);
	odd = fract(float(INSTANCE_ID) * 0.61803);
	// Not across the eye's own nose.
	near = smoothstep(0.5, 1.8, off);
}

void fragment() {
	// From the head of it to the end of the tail.
	float s = UV.y;
	float head = sqrt(max(0.0, 1.0 - pow(1.0 - min(s / 0.2, 1.0), 2.0)));
	float rest = clamp((s - 0.2) / 0.8, 0.0, 1.0);
	float neck = mix(1.0, 0.42 + 0.22 * odd, smoothstep(0.0, 0.3, rest)) * pow(1.0 - rest, 0.55);
	float bead = 1.0 - 0.4 * smoothstep(0.05, 0.4, rest) * (0.5 + 0.5 * sin(rest * (9.0 + 9.0 * odd) + odd * 19.0));
	float w = head * neck * bead;
	// (The card's half as wide again as the drop: the string wavers inside it.)
	float x = (UV.x * 2.0 - 1.0) * 1.5 + 0.5 * sin(rest * 4.6 + odd * 23.0) * rest;
	float r = abs(x) / max(w, 0.001);
	if (r >= 1.0) {
		discard;
	}
	float bulge = sqrt(1.0 - r * r);
	NORMAL = normalize(side * sign(x) * r + vec3(0.0, 0.0, bulge));
	float deep = bulge * w;
	ALBEDO = COLOR.rgb * mix(1.45, 0.75, deep * murk);
	// (Slime's never dark against the light: some comes through it.)
	BACKLIGHT = COLOR.rgb * 0.45 * murk;
	ROUGHNESS = 0.14;
	SPECULAR = 0.5;
	float solid = mix(mix(0.42, 0.24, deep), mix(0.6, 0.97, deep), murk);
	ALPHA = COLOR.a * solid * smoothstep(1.0, 0.72, r) * near;
}
