shader_type fog;
// The fog as the air itself (FogBank's body), for the lamps, the lantern and the beam to
// light up and whatever stands in it to cut: mist that lies along the ground and the water
// and moves with the wind, and out on the sea the bank, standing as high as a house. It's
// where the sheets of fog_bank.gdshader say (they share their numbers) and those go on with
// it, out past where the air's worked out.

uniform float density = 0.0;        // how thick the bank is
uniform float mist = 0.0;           // and the mist along the ground
uniform float deep = 0.75;          // how deep that lies (m)
uniform float haze = 0.0;           // the thin haze over everything, down by the sea
uniform float haze_high = 9.0;      // and how far up it goes (m)
uniform float high = 6.5;           // how high the bank stands (m)
uniform float sea = -0.35;
uniform float gap = 60.0;
uniform float flood = 0.0;
uniform vec2 gone = vec2(0.0);      // how far the wind has carried it
uniform vec2 scroll = vec2(0.0);
uniform vec4 isles[3];              // centre x, z, half extents x, z
uniform float isle_yaw[3];
uniform vec4 tongues[4];            // x, z, radius, strength
uniform vec4 holes[16];             // x, z, radius, strength (2 more: over the boiling sea)
uniform vec3 tint : source_color = vec3(0.80, 0.86, 0.90);
uniform vec3 glow : source_color = vec3(0.30, 0.52, 0.50);
uniform float glowing = 0.0;        // how much light of its own the bank has
uniform sampler2D ground : repeat_disable, filter_linear;   // how high the ground is
uniform vec4 ground_rect = vec4(0.0, 0.0, 1.0, 1.0);        // x, z, size x, z
uniform sampler3D billows : repeat_enable, filter_linear;

void fog() {
	vec3 p = WORLD_POSITION;
	vec3 q = vec3(p.x + scroll.x, p.y, p.z + scroll.y);
	vec3 blown = vec3(gone.x, 0.0, gone.y);
	// Slow billows a dozen metres across, rags of three or four that are carried through
	// them by the same wind, and wisps you could reach out and touch.
	float big = texture(billows, (q - blown * 0.45) * vec3(0.021, 0.035, 0.021)).r;
	vec3 turn = vec3(big - 0.5, 0.0, 0.5 - big) * 5.0;
	float rags = texture(billows, (q + turn - blown * 0.75) * vec3(0.071, 0.105, 0.071) + vec3(0.31, TIME * 0.006, 0.17)).r;
	float wisps = texture(billows, (q + turn * 0.5 - blown * 1.1) * vec3(0.21, 0.27, 0.21) + vec3(0.7, -TIME * 0.012, 0.4)).r;
	float body = big * 0.45 + rags * 0.35 + wisps * 0.20;
	// Off every shore by `gap` metres, its edge torn.
	float off = 1.0;
	for (int i = 0; i < 3; i++) {
		vec2 at = p.xz - isles[i].xy;
		float c = cos(-isle_yaw[i]);
		float s = sin(-isle_yaw[i]);
		at = vec2(at.x * c - at.y * s, at.x * s + at.y * c);
		float metres = (length(at / max(isles[i].zw, vec2(0.1))) - 1.0) * min(isles[i].z, isles[i].w);
		float edge = gap + (big - 0.5) * 22.0 + (rags - 0.5) * 8.0 - flood * (gap + 30.0);
		off *= smoothstep(edge - 1.0, edge + 9.0, metres);
	}
	// Tongues of it up the beaches.
	for (int i = 0; i < 4; i++) {
		float r = tongues[i].z * (0.75 + 0.5 * big);
		off = max(off, tongues[i].w * (1.0 - smoothstep(r * 0.45, r + 0.01, distance(p.xz, tongues[i].xy))));
	}
	float lies = max(sea, textureLod(ground, (p.xz - ground_rect.xy) / ground_rect.zw, 0.0).r);
	float up = p.y - lies;
	// The bank stands up off the water, its top all humps and hollows.
	float top = high * (0.35 + 1.3 * big) + (rags - 0.5) * 2.5;
	float bank = off * density * (1.0 - smoothstep(top * 0.45, top, up)) * smoothstep(0.26, 0.60, body);
	// The mist lies in what's low: thick at the ankles, gone by the shoulder.
	float how_deep = deep * (0.45 + 1.1 * big);
	float low = mist * exp(-max(up, 0.0) / how_deep) * smoothstep(0.30, 0.66, body);
	// A light holds it off (it's thin there, not gone: it's what the light is seen in), and
	// the sea boiling tears it open.
	float left = 1.0;
	for (int i = 0; i < 16; i++) {
		float r = holes[i].z * (0.85 + 0.3 * rags);
		float open = holes[i].w > 1.5 ? (holes[i].w - 2.0) * 0.94 : holes[i].w * 0.45;
		left = min(left, 1.0 - open * (1.0 - smoothstep(r * 0.5, r + 0.01, distance(p.xz, holes[i].xy))));
	}
	DENSITY = (bank * 0.30 + low * 0.34) * left + haze * exp(-max(p.y - sea, 0.0) / haze_high) * (0.7 + 0.6 * big);
	ALBEDO = tint;
	EMISSION = glow * glowing * bank * left;
}
