// How wet stone and standing water shine (wet_stone, puddle): lamps, flashes and fires just
// as the engine has them, and the moon (or the sun) held back. Looked at where the whole of
// it lay, it was a white hole in the street. (A directional light's own light_specular does
// nothing.) fragment() says `f0` and `moon`.

// How much of the moon lies in damp stone; in standing water, an eighth of that.
uniform float moon_glint = 0.65;
// And as bright as it ever gets there, looked at just where it lies: a sheen on the setts.
uniform float moon_most = 0.22;

// What it throws back of a light it's looked at straight, and the moon's share.
varying float f0;
varying float moon;

// The engine's own (Lambert, and GGX for the shine), but for the moon's share of the shine.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	DIFFUSE_LIGHT += LIGHT_COLOR * (nl / PI) * ATTENUATION;
	vec3 half_way = VIEW + LIGHT;
	half_way /= max(length(half_way), 0.0001);
	float nh = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, half_way), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.001);
	float k = a / (1.0 - nh * nh + a * a * nh * nh);
	float d = k * k / PI;
	float g = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	float away = 1.0 - lh;
	float f = f0 + (clamp(16.5 * f0, 0.0, 1.0) - f0) * away * away * away * away * away;
	vec3 shine = LIGHT_COLOR * (nl * d * g * f) * ATTENUATION * SPECULAR_AMOUNT;
	if (LIGHT_IS_DIRECTIONAL) {
		shine *= moon;
		shine /= 1.0 + max(shine.r, max(shine.g, shine.b)) / moon_most;
	}
	SPECULAR_LIGHT += shine;
}
