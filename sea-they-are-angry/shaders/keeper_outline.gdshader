shader_type spatial;
// A keeper seen through whatever hides them (a hut's roof, the tower, a wall), in their
// own colour: drawn over everything, but only where the scene is nearer the camera than
// the keeper, strongest at the silhouette's edge. Player.set_outline puts it on only while
// a wall, a tower or a roof really stands in the way; playing alone, a room's roof is cut
// away instead (Interior). Only for a view from above, as with the horde (mob_hidden): from
// behind a shoulder or through a keeper's own eyes, a wall is a wall.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, blend_mix, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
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

void vertex() {
	from_above = smoothstep(0.52, 0.70, INV_VIEW_MATRIX[2].y);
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

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	// Hidden: something nearer the camera than this point of the keeper, by a margin, and
	// not the keeper's own arm or leg, or what they're holding.
	float hidden = step(VERTEX.z + 0.45, v.z);
	vec3 front = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec3 h = (held_from_world * vec4(front, 1.0)).xyz;
	vec3 b = front - body_at;
	if ((all(greaterThan(h, held_low)) && all(lessThan(h, held_high))) || (length(b.xz) < BODY && b.y > -0.2 && b.y < 2.1) || their_own(front)) {
		hidden = 0.0;
	}
	float rim = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = hidden * from_above * (0.2 + 0.75 * pow(rim, 1.4));
}
