// A keeper seen through whatever hides them (a hut's roof, the tower, a wall): what the two
// passes that draw it share (Ghost). keeper_shape lays down which part of them is in front,
// keeper_outline then tints that one skin of them and no more. (Drawn in one pass, every
// layer they wear showed through the one over it, and they piled up into a flat cut-out.)
// Player and Fighter put it on only while a wall, a tower or a roof really stands in the
// way; playing alone, a room's roof is cut away instead (Interior). Only for a view from
// above, as with the horde (mob_hidden): from behind a shoulder or through a keeper's own
// eyes, a wall is a wall.

// It comes and goes softly.
uniform float level = 1.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// What's in their hands (Held.mask): a box in its own frame. Held out in front of them
// it isn't what's hiding them.
uniform mat4 held_from_world;
uniform vec3 held_low = vec3(1.0);
uniform vec3 held_high = vec3(-1.0);
// Where they stand: no wall comes this near the middle of them, so what's nearer the
// camera and inside this is only their own near side.
uniform vec3 body_at = vec3(0.0, -10000.0, 0.0);
const float BODY = 0.42;
// And the parts that swing further out than that, elbow to fingertips and knee to toe.
uniform vec3 limb_from[4];
uniform vec3 limb_to[4];
const float LIMB = 0.16;

varying float from_above;

// Nearer than anything in the scene, and in the same order among themselves as ever.
vec4 in_front(vec4 clip) {
	clip.z = mix(clip.w, clip.z, 0.5);
	return clip;
}

bool their_own(vec3 p) {
	for (int i = 0; i < 4; i++) {
		vec3 along = limb_to[i] - limb_from[i];
		float t = clamp(dot(p - limb_from[i], along) / max(dot(along, along), 0.0001), 0.0, 1.0);
		if (distance(p, limb_from[i] + along * t) < LIMB) {
			return true;
		}
	}
	return false;
}

// Hidden: something nearer the camera than this point of the keeper, by a margin, and
// not the keeper's own arm or leg, or what they're holding.
bool hidden(vec3 at_view, sampler2D depths, vec2 uv, mat4 from_clip, mat4 to_world) {
	vec4 v = from_clip * vec4(uv * 2.0 - 1.0, texture(depths, uv).r, 1.0);
	v.xyz /= v.w;
	if (v.z < at_view.z + 0.45) {
		return false;
	}
	vec3 front = (to_world * vec4(v.xyz, 1.0)).xyz;
	vec3 h = (held_from_world * vec4(front, 1.0)).xyz;
	vec3 b = front - body_at;
	return !((all(greaterThan(h, held_low)) && all(lessThan(h, held_high))) || (length(b.xz) < BODY && b.y > -0.2 && b.y < 2.1) || their_own(front));
}
