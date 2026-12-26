shader_type spatial;
render_mode cull_disabled;
// Grass, flowers and weeds in tufts: vertex-coloured blades that lean and shake in the
// wind (wind.gdshaderinc). A gust shows as it crosses the ground: the blades it lays over
// turn their pale backs up.
// Normals point up so the field shades as one soft surface, not as cards.

// How much of the wind it feels (in a lee, less).
uniform float sway = 1.0;

#include "res://shaders/wind.gdshaderinc"

varying float pale;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A blade's a hand's breadth of nothing seen from up a tower: the further off, the wider
	// it's drawn (Look.grass_tuft_mesh; the flowers have no width to draw).
	VERTEX += NORMAL * UV.x * max(1.0, length(w - CAMERA_POSITION_WORLD) * 0.085);
	vec2 root = MODEL_MATRIX[3].xz;
	float gust = wind_gust(root) * sway;
	// Each blade bends over from its root, the taller the further, and never longer for it.
	float tall = max(w.y - MODEL_MATRIX[3].y, 0.0);
	vec2 push = wind_push(w.xz, gust) * sway;
	float hard = length(push);
	float over = min(hard * (0.35 + tall * 1.5), 1.05);
	vec2 to = push / max(hard, 0.0001) * sin(over) * tall;
	vec3 local = inverse(mat3(MODEL_MATRIX)) * vec3(to.x, (cos(over) - 1.0) * tall, to.y);
	VERTEX += local;
	pale = gust * smoothstep(0.05, 0.3, tall);
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
}

void fragment() {
	// Vertex colours are sRGB; convert to linear like a vertex_color_is_srgb material.
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = mix(c, c * 1.35 + vec3(0.012, 0.016, 0.010), pale * 0.75);
	ROUGHNESS = mix(0.95, 0.7, pale);
	SPECULAR = 0.2;
	// A lantern among it lights it through.
	BACKLIGHT = c * 0.7;
}
