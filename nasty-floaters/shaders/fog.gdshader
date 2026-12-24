shader_type canvas_item;
// Thick fog with a clear patch around your ship. Drawn over the world, under the names and HUD.

uniform vec2 centre = vec2(800.0, 450.0);   // your ship, in screen pixels
uniform vec2 screen = vec2(1600.0, 900.0);
uniform float radius = 500.0;               // how far you can see, in screen pixels
uniform float amount = 0.0;                 // 0 = clear, 1 = thick
uniform float base = 0.0;                   // haze even close up (used for the projector)
uniform vec2 drift = vec2(0.0);             // moves the fog with the world
uniform float time_s = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 px = floor(UV * screen / 4.0) * 4.0;   // chunky, to match the pixel art
	vec2 q = (px + drift) / 170.0;
	float n = noise(q + time_s * 0.06) * 0.65 + noise(q * 2.3 - time_s * 0.09) * 0.35;
	float d = distance(px, centre) / radius;
	float a = smoothstep(0.62, 1.05, d + (n - 0.5) * 0.3);
	a = max(a, base * n * 1.6);
	COLOR = vec4(mix(vec3(0.66, 0.73, 0.75), vec3(0.82, 0.87, 0.88), n), a * amount * 0.97);
}
