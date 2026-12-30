// How wet stone and standing water shine (wet_stone, puddle): as the engine has it, but no
// light's image in it burns white. The moon (or the sun), looked at where the whole of it lay,
// was a white hole in the street; so was a muzzle flash or a lantern held over a puddle. (A
// directional light's own light_specular does nothing.) fragment() says `f0` and `moon`.

// How much of the moon lies in damp stone; in standing water, an eighth of that.
uniform float moon_glint = 0.65;
// And as bright as it ever gets there, looked at just where it lies: a sheen on the setts.
uniform float moon_most = 0.22;
// Any other light's: how bright it gets looked at along the street, and from above.
const float LAMP_ALONG = 0.60;
const float LAMP_ABOVE = 0.20;

// What it throws back of a light it's looked at straight, and the moon's share.
varying float f0;
varying float moon;

// (A shader whose stones stand up says how much of a light gets between them.)
#ifndef SHADE_OF
#define SHADE_OF(light) 1.0
#endif

// The engine's own (Lambert, and GGX for the shine), but for how bright the shine gets.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	float much = ATTENUATION;
	if (nl * much > 0.0005) {
		much *= SHADE_OF(LIGHT);
	}
	DIFFUSE_LIGHT += LIGHT_COLOR * (nl / PI) * much;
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
	vec3 shine = LIGHT_COLOR * (nl * d * g * f) * much * SPECULAR_AMOUNT;
	if (LIGHT_IS_DIRECTIONAL) {
		shine *= moon;
		shine /= 1.0 + max(shine.r, max(shine.g, shine.b)) / moon_most;
	} else {
		float steep = dot(VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		shine /= 1.0 + max(shine.r, max(shine.g, shine.b)) / mix(LAMP_ALONG, LAMP_ABOVE, smoothstep(0.5, 0.8, steep));
	}
	SPECULAR_LIGHT += shine;
}
