shader_type spatial;
render_mode cull_disabled;
// A villager's skirt, or the tails of a long coat (Outfits, OutfitDrape). It hangs from
// the hips and is told where each thigh has gone. Every point of it lies where the
// furthest-out of the three would carry it (the hips, the left thigh, the right): the
// front over whichever leg is forward, the back over whichever is behind, and between
// the legs it is drawn across from one to the other. So no leg comes through it.

uniform mat4 leg_l = mat4(1.0);
uniform mat4 leg_r = mat4(1.0);
uniform float top_y = 0.0;
uniform float long = 0.45;

void vertex() {
	vec3 v = VERTEX;
	vec3 l = (leg_l * vec4(v, 1.0)).xyz;
	vec3 r = (leg_r * vec4(v, 1.0)).xyz;
	// -Z is forward; the person's left is -X.
	float ahead = -normalize(vec3(v.x, 0.0, v.z) + vec3(0.0, 0.0, 0.0001)).z;
	vec3 out_of = vec3(ahead * -v.z, ahead * -l.z, ahead * -r.z);
	float side = v.x;
	vec3 score = out_of * 30.0 - vec3(0.6, max(0.0, side) * 26.0, max(0.0, -side) * 26.0);
	score -= max(score.x, max(score.y, score.z));
	vec3 w = exp(score);
	w /= w.x + w.y + w.z;
	// Gathered at the waist, it stays with the hips.
	float free = smoothstep(0.0, 0.3, (top_y - v.y) / long);
	vec3 to = v * w.x + l * w.y + r * w.z;
	VERTEX = mix(v, to, free);
	vec3 n = NORMAL * w.x + mat3(leg_l) * NORMAL * w.y + mat3(leg_r) * NORMAL * w.z;
	NORMAL = normalize(mix(NORMAL, n, free));
}

void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	// A soft weave, and darker inside.
	if (!FRONT_FACING) {
		ALBEDO *= 0.45;
	}
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
