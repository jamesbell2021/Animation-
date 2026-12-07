shader_type canvas_item;
// Pixel-art sea, worked out in world space so it scrolls with the camera.
// Two dithered shades of teal plus little wave dashes that drift and blink.

uniform float time_s = 0.0;
uniform vec3 deep : source_color = vec3(0.055, 0.33, 0.38);
uniform vec3 mid : source_color = vec3(0.07, 0.37, 0.42);
uniform vec3 crest : source_color = vec3(0.23, 0.56, 0.60);

varying vec2 world_pos;

void vertex() {
	world_pos = VERTEX;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

void fragment() {
	vec2 p = floor(world_pos);
	vec3 col = deep;
	// Big slow swells, dithered between two shades so it stays pixel art.
	float n = sin(p.x * 0.011 + time_s * 0.30) + sin(p.y * 0.016 - time_s * 0.22) + sin((p.x + p.y) * 0.006 + time_s * 0.12);
	if (n * 0.22 + 0.5 > 0.60 + hash(p) * 0.14) {
		col = mid;
	}
	// Wave dashes: one per cell, drifting east, fading in and out.
	vec2 cell_size = vec2(30.0, 15.0);
	vec2 q = p + vec2(floor(time_s * 5.0), 0.0);
	vec2 cell = floor(q / cell_size);
	vec2 f = q - cell * cell_size;
	float h = hash(cell + 17.0);
	float phase = sin(time_s * 0.9 + h * 6.283);
	float len = 3.0 + floor(h * 5.0);
	vec2 start = vec2(floor(hash(cell + 3.1) * (cell_size.x - 9.0)), floor(hash(cell + 7.7) * (cell_size.y - 2.0)));
	if (phase > 0.2 && f.y == start.y && f.x >= start.x && f.x < start.x + len * phase) {
		col = crest;
	}
	if (phase > 0.75 && f.y == start.y + 1.0 && f.x >= start.x + 1.0 && f.x < start.x + len - 1.0) {
		col = mix(col, crest, 0.5);
	}
	COLOR = vec4(col, 1.0);
}
