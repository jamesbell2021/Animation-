shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, ambient_light_disabled, specular_disabled;
// Rain (Weather): each drop a thin soft streak along its fall, turned to the eye, bright
// at the drop and gone at the end of its tail. It shines where there's light to catch: a
// street lamp, the harbour light, a gun going off.

uniform vec3 colour : source_color = vec3(0.72, 0.78, 0.88);
// How plain it is in the dark, and how much more so in a light.
uniform float plain = 0.66;
uniform float catches = 0.7;
// Half its width close to, and its length (m); and the least it's drawn, of the
// picture's height, so that it's still a line from overhead.
uniform float thick = 0.005;
uniform float longer = 1.4;
uniform float least = 0.0010;

varying flat float odd;
varying flat float near;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float off = max(length(to), 0.01);
	to /= off;
	vec3 along = MODEL_MATRIX[1].xyz / max(length(MODEL_MATRIX[1].xyz), 0.0001);
	vec3 across = cross(along, to);
	float turned = length(across);
	across = turned > 0.02 ? across / turned : normalize(cross(vec3(0.31, 0.9, 0.31), to));
	odd = fract(float(INSTANCE_ID) * 0.61803);
	float line = off * least * 2.0 / abs(PROJECTION_MATRIX[1][1]);
	float wide = max(thick, line);
	// (A drop by the lens is a short one: at its full length it's a wire down the picture.)
	float drawn = longer * mix(0.6, 1.25, odd) * mix(0.22, 1.0, smoothstep(1.5, 12.0, off));
	vec3 p = at + across * VERTEX.x * 2.0 * wide * 1.6 + along * VERTEX.y * drawn;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// Nothing right across the lens, and fainter far off, where it's drawn wider than it is.
	near = smoothstep(1.2, 8.0, off) * mix(0.35, 1.0, odd * odd) * pow(thick / wide, 0.45);
}

void fragment() {
	float x = (UV.x * 2.0 - 1.0) * 1.6;
	float soft = exp(-x * x * 2.2) - 0.0036;
	// (UV.y is 0 at the drop, 1 at the end of its tail.)
	float tail = smoothstep(0.0, 0.05, UV.y) * pow(max(1.0 - UV.y, 0.0), 0.8);
	ALBEDO = colour;
	EMISSION = colour * 0.85;
	ROUGHNESS = 1.0;
	ALPHA = clamp(soft, 0.0, 1.0) * tail * near * plain;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += min(LIGHT_COLOR * ATTENUATION * catches, vec3(6.0));
	}
}
