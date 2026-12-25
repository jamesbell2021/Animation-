shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// A creature's eye in the fast game: a wet bead with a light behind it, brightest through
// the middle. From overhead it's as big as it has to be to be seen; from the ground, an eye.

uniform vec3 color : source_color = vec3(0.55, 1.0, 0.75);
uniform float energy = 7.0;

void vertex() {
	VERTEX *= mix(0.55, 1.0, smoothstep(4.0, 14.0, length(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz)));
}

void fragment() {
	float through = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = color * energy * mix(0.06, 1.0, through * through * through);
}
