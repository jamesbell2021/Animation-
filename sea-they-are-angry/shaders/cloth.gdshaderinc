// What people have on, as cloth: a pea jacket's felted wool, worn denim, canvas, linen, knitting
// you can count the stitches of, tweed, oilskin, leather, rubber boots. The model's own texture
// has the colours and the folds; this lays the stuff itself over it, running the way each piece
// was cut, with its creases, its faded ridges, its hems, and the damp round its feet.
//
// art/textures/cloth/<model>.png says what is where (art/source/characters/cloth_masks.py), and
// fabrics.jpg has the cloths (art/source/textures/build_cloth.py). The shader that includes this
// calls dressed() with its colour and slope, and hands `fuzz` and the rest to cloth_light.

uniform sampler2DArray fabrics : repeat_enable, filter_linear_mipmap_anisotropic;
// The one picture, read two ways: what it's made of and which way it runs are kinds, and mustn't
// run into each other; how worn it is, and how near a hem, must.
uniform sampler2D cloth_tex : repeat_disable, filter_nearest;
uniform sampler2D worn_tex : repeat_disable, filter_linear_mipmap;
// How many metres across the model's whole texture is. None: nothing's known of its clothes.
uniform float cloth_wide = 0.0;
global uniform float wet;
// What the picture setting asks for (Look.relief): on Low (0) the weave's looked up at one size
// only, not between two.
global uniform float relief;

// In the order cloth_masks.py has them (FABRICS):
//                              skin  hair  wool  twill canv. linen knit  tweed oils. leath rubb. metal plain wax   cord
const float C_LAYER[15]  = { 0.0,  0.0,  0.0,  1.0,  2.0,  3.0,  4.0,  5.0,  6.0,  7.0,  6.0,  6.0,  0.0,  6.0,  0.0 };
// One repeat of its picture (metres), and how far apart its threads are drawn (metres).
const float C_TILE[15]   = { 1.0, 1.0, 0.30, 0.15, 0.30, 0.27, 0.150, 0.30, 0.30, 0.34, 0.30, 0.30, 1.0, 0.30, 0.26 };
const float C_THREAD[15] = { 1.0, 1.0, 0.0036, 0.0011, 0.0022, 0.0016, 0.0026, 0.0024, 0.0030, 0.0034, 0.0030, 0.0030, 1.0, 0.0030, 0.0030 };
// Seen from further off, where its threads would run together, they're drawn bigger, up to this
// many times twice as big: it must read as cloth from where the game's played.
const float C_MOST[15]   = { 0.0,  0.0,  1.8,  3.0,  2.0,  2.4,  1.3,  1.8,  0.8,  1.0,  0.5,  0.0,  0.0,  1.0,  1.6 };
// How deep the weave is, how much lighter and darker its threads are, and how creased it gets
// (soft creases, or the sharp ones of what's stiff).
const float C_DEPTH[15]  = { 0.0,  0.0,  1.10, 1.00, 1.25, 0.95, 1.35, 1.10, 0.18, 0.60, 0.07, 0.10, 0.0,  0.40, 0.80 };
const float C_TONE[15]   = { 0.0,  0.0,  2.10, 0.70, 1.35, 0.70, 1.50, 1.25, 0.60, 0.75, 0.25, 0.15, 0.0,  0.90, 1.10 };
const float C_CREASE[15] = { 0.0,  0.0,  0.40, 0.70, 0.75, 0.65, 0.22, 0.34, 0.50, 0.40, 0.18, 0.0,  0.0,  0.45, 0.50 };
const float C_SHARP[15]  = { 0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  1.0,  1.0,  1.0,  0.0,  0.0,  1.0,  0.0 };
// How it fades along its folds, whether it's hemmed, how it takes the wet, and how much
// lighter it is than it's painted where it's painted dark: no cloth is as black as that, and
// there's no seeing what black's made of.
const float C_FADE[15]   = { 0.0,  0.0,  0.28, 0.48, 0.30, 0.10, 0.22, 0.25, 0.22, 0.55, 0.20, 0.0,  0.0,  0.45, 0.40 };
const float C_HEM[15]    = { 0.0,  0.0,  0.8,  1.0,  1.0,  0.8,  0.0,  0.7,  0.9,  0.7,  0.0,  0.0,  0.0,  1.0,  0.8 };
const float C_SOAK[15]   = { 0.0,  0.3,  0.6,  0.8,  0.9,  0.9,  0.7,  0.7,  0.15, 0.4,  0.0,  0.0,  0.3,  0.3,  0.8 };
const float C_LIFT[15]   = { 0.0,  0.2,  1.15, 1.25, 0.70, 0.60, 1.00, 1.10, 0.20, 0.80, 0.50, 0.0,  0.2,  0.70, 0.90 };
// How rough, how much it throws back looked at straight, and how fuzzy.
const float C_ROUGH[15]  = { 0.62, 0.62, 0.96, 0.86, 0.90, 0.84, 0.95, 0.95, 0.36, 0.48, 0.44, 0.34, 0.80, 0.56, 0.92 };
const float C_SPEC[15]   = { 0.42, 0.40, 0.25, 0.30, 0.28, 0.32, 0.25, 0.25, 0.50, 0.50, 0.50, 0.60, 0.35, 0.42, 0.28 };
const float C_FUZZ[15]   = { 0.0,  0.15, 0.50, 0.14, 0.12, 0.15, 0.65, 0.48, 0.0,  0.0,  0.0,  0.0,  0.0,  0.0,  0.60 };

// How far across the crease picture is (metres), and where a hem's stitches run.
const float CREASED = 0.46;
const float HEM_WIDE = 0.020;
const float STITCHES = 0.0075;

// One cloth at one size: slope (across, up the cloth) and how light.
vec3 weave(vec2 p, vec2 px, vec2 py, float layer, float tile) {
	vec3 w = textureGrad(fabrics, vec3(p / tile, layer), px / tile, py / tile).rgb;
	return vec3(w.rg * 2.0 - 1.0, w.b * 2.0);
}

// Lays the cloth over a person's own colour `c` and slope `s` (as a normal map has it, x over z),
// and says how rough it is, how much it throws back, how fuzzy, and whether it's metal. `soaked`:
// come up out of the sea. `fine`: how much of its weave to show; at 0, only what light does on it.
void dressed(vec2 uv, float soaked, float fine, inout vec3 c, inout vec2 s, out float rough, out float spec, out float fuzzy, out float metal) {
	vec4 m = texture(cloth_tex, uv);
	int red = int(m.r * 255.0 + 0.5);
	int k = min(red / 16, 14);
	float low = float(red - (red / 16) * 16) / 15.0;
	rough = C_ROUGH[k];
	spec = C_SPEC[k];
	fuzzy = C_FUZZ[k];
	metal = k == 11 ? 0.85 : 0.0;
	vec4 worn = texture(worn_tex, uv);
	float fold = worn.b * 2.0 - 1.0;
	float grey = dot(c, vec3(0.30, 0.55, 0.15));
	c *= 1.0 + C_LIFT[k] * exp(-24.0 * grey);
	grey = dot(c, vec3(0.30, 0.55, 0.15));
	if (fine > 0.0 && C_DEPTH[k] > 0.0) {
		// Where it is on its own cloth, in metres: across it, and down it.
		float turn = m.g * 255.0 / 256.0 * TAU;
		vec2 down = vec2(cos(turn), sin(turn));
		vec2 side = vec2(down.y, -down.x);
		vec2 at = uv * cloth_wide;
		vec2 dx = dFdx(at);
		vec2 dy = dFdy(at);
		vec2 p = vec2(dot(at, side), dot(at, down));
		vec2 px = vec2(dot(dx, side), dot(dx, down));
		vec2 py = vec2(dot(dy, side), dot(dy, down));
		// How much of it one pixel covers.
		float covers = sqrt(max(dot(dx, dx), dot(dy, dy)));
		float bigger = clamp(log2(covers * 2.6 / C_THREAD[k]), 0.0, C_MOST[k]);
		float step_ = floor(bigger);
		float tile = C_TILE[k] * exp2(step_);
		vec3 w = weave(p, px, py, C_LAYER[k], tile);
		float on = bigger - step_;
		if (on > 0.02 && relief > 0.5) {
			w = mix(w, weave(p + 0.37, px, py, C_LAYER[k], tile * 2.0), smoothstep(0.0, 1.0, on));
		}
		vec3 crease = weave(p.yx * vec2(1.0, -1.0) + 0.19, px.yx * vec2(1.0, -1.0), py.yx * vec2(1.0, -1.0), 8.0 + C_SHARP[k], CREASED);
		// (Its picture is turned a quarter round: a sleeve and a trouser leg crease across.)
		vec2 q = w.xy * C_DEPTH[k];
		q += vec2(crease.y, -crease.x) * C_CREASE[k];
		float light = max(1.0 + (w.z - 1.0) * C_TONE[k], 0.15) * (1.0 + (crease.z - 1.0) * C_CREASE[k] * 2.0);
		// Turned back and stitched down along its edges: a ridge, a furrow where the thread
		// draws it in, and the thread.
		float near = worn.a;
		if (C_HEM[k] > 0.0 && near > 0.35) {
			float d = (1.0 - near) * HEM_WIDE - STITCHES;
			float thin = max(0.0011, covers * 0.8);
			float line = exp(-d * d / (thin * thin)) * min(1.0, 0.0022 / thin) * C_HEM[k];
			light *= 1.0 - 0.45 * line;
			light *= 1.0 + 0.07 * C_HEM[k] * smoothstep(0.001, -0.002, d);
		}
		light = mix(1.0, light, fine);
		q *= fine;
		// (Its lighter threads are paler as well as brighter, or on navy they'd not be seen.)
		c = c * light + (mix(vec3(grey), c, 0.5) * 0.6 + 0.006) * max(light - 1.0, 0.0);
		vec2 d = side * q.x - down * q.y;
		s += vec2(d.x, -d.y);
		// The tops of the threads rub smooth; what's down between them doesn't shine.
		rough = clamp(rough - (light - 1.0) * 0.14, 0.05, 1.0);
	}
	// Faded and rubbed along the ridges, grubby in the bottoms.
	c = mix(c, mix(vec3(grey), c, 0.75) * 1.75 + 0.014, max(fold, 0.0) * 0.60 * C_FADE[k]);
	c *= 1.0 - 0.38 * max(-fold, 0.0) * C_FADE[k];
	// The wet: it comes up from the ground, and down with the rain.
	float soak = clamp(max(low * low * 0.7 * smoothstep(0.1, 0.4, wet), smoothstep(0.45, 1.0, wet) * 0.8), 0.0, 1.0);
	soak = max(soak, soaked);
	c *= 1.0 - 0.34 * soak * C_SOAK[k];
	fuzzy *= 1.0 - 0.7 * soak;
	spec = mix(spec, 0.5, soak);
	rough *= 1.0 - soak * mix(0.38, 0.30, C_SOAK[k]);
}
