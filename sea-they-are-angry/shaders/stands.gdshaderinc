// Stone that stands up out of its joints. The surfaces' pictures (art/textures/scans) say how
// high every point of a street stands as well as its colour: so each point looked at is found
// by going down the eye's own line until there's stone in the way. A stone hides the joint
// behind it and shows its near side, and as the eye moves they pass across each other, as
// they would if every one of them had been modelled. Then the same along each light's line:
// one stone throws its shade on the next, and the joints lie dark between them.
//
// A shader using this has `orh_tex` (its blue is the height). Its fragment() asks found() what
// is seen at a place on the picture, reads everything it reads there, and keeps the answer
// (`stood`) for the lights to ask unshaded().

// How far the deepest joint lies under the highest crown: in metres where the ways below are
// so many repeats of the picture to a metre, else as a part of one repeat (metres over
// metres). At 0 it's as flat as it was.
uniform float deep = 0.0;
// How much of this the picture setting asks for (Settings): 0 none, 1 the stones, 2 the
// stones and the shade they throw.
global uniform float relief;

// It's gone by this many metres off, where a stone is a few points across.
const float RELIEF_FAR = 34.0;

// Which way the picture lies, as the eye has it: across it, up it, and out of it.
varying vec3 way_across;
varying vec3 way_up;
varying vec3 way_out;
// Where on the picture the eye's line ended (xy), how high that stands (z), and how much of
// all this there is so far off (w). And how fine a copy of the picture to read there.
varying vec4 stood;
varying float fine;

// How fine a copy: a picture looked at along the street is squeezed one way and not the
// other, so halfway between the two, or the joints would be smoothed away with it.
float fine_copy(vec2 dx, vec2 dy) {
	vec2 size = vec2(textureSize(orh_tex, 0));
	vec2 sx = dx * size;
	vec2 sy = dy * size;
	return max(0.25 * log2(max(dot(sx, sx) * dot(sy, sy), 1e-12)), 0.0);
}

float high_at(vec2 at, float copy, float water) {
	return max(textureLod(orh_tex, at, copy).b, water);
}

// What's seen, looking at the place `at` from `off` metres away; `eye` is the way to the eye
// (across the picture, down it, out of it). `water`: how high it stands in the joints, if it
// does (nothing's seen under it).
vec4 found(vec2 at, vec3 eye, float off, float copy, float water) {
	if (deep <= 0.0 || relief < 0.5 || off >= RELIEF_FAR) {
		return vec4(at, 1.0, 0.0);
	}
	float much = 1.0 - smoothstep(RELIEF_FAR * 0.55, RELIEF_FAR, off);
	float steep = max(eye.z, 0.2);
	// How far across the picture the line goes on its way from the crowns to the joints.
	vec2 run = -eye.xy / steep * deep * much;
	float steps = ceil(mix(mix(22.0, 7.0, smoothstep(0.2, 0.9, steep)), 5.0, smoothstep(5.0, RELIEF_FAR * 0.8, off)));
	float stride = 1.0 / steps;
	float down = 0.0;
	float over = 1.0 - high_at(at, copy, water);
	float was = over;
	for (int i = 0; i < 22; i++) {
		if (over <= 0.0 || down >= 1.0) {
			break;
		}
		was = over;
		down += stride;
		over = 1.0 - down - high_at(at + run * down, copy, water);
	}
	if (down > 0.0) {
		// Somewhere in the last stride: halve it twice, and draw a straight line for the rest.
		float a = down - stride;
		float b = down;
		for (int i = 0; i < 2; i++) {
			float m = (a + b) * 0.5;
			float o = 1.0 - m - high_at(at + run * m, copy, water);
			if (o > 0.0) {
				a = m;
				was = o;
			} else {
				b = m;
				over = o;
			}
		}
		down = mix(a, b, clamp(was / max(was - over, 1e-4), 0.0, 1.0));
	}
	return vec4(at + run * down, 1.0 - down, much);
}

// How much of a light gets to the place that was found: 1, or less with a stone in its way.
// `to`: the way to the light (across the picture, down it, out of it).
float unshaded(vec4 place, float copy, vec3 to) {
	if (place.w <= 0.0 || relief < 1.5 || to.z <= 0.0) {
		return 1.0;
	}
	vec2 run = to.xy / max(to.z, 0.22) * deep;
	float room = 1.0 - place.z;
	float worst = 0.0;
	for (int i = 1; i <= 4; i++) {
		float up = room * (float(i) - 0.35) * 0.25;
		float stone = textureLod(orh_tex, place.xy + run * up, copy).b;
		// (What's close by throws a harder edge than what's farther up the line.)
		worst = max(worst, (stone - place.z - up) * (5.0 - float(i)));
	}
	return 1.0 - clamp(worst * 1.6, 0.0, 0.92) * place.w;
}

// (To be said in light().)
#define SHADE_OF(l) unshaded(stood, fine, vec3(dot(l, way_across), -dot(l, way_up), dot(l, way_out)))
