shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The blur behind a boathook as it's swept round (HordeFx.arc): brightest at the hook, and
// thinning to a line along the way it came. UV.x goes round the fan from the keeper's right
// to their left, UV.y out along it.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// How far each side of straight ahead the fan goes, and the hook does (degrees).
uniform float half_arc = 85.0;
uniform float half_swing = 95.0;
// How far through the sweep they are: 1 is the end of it, and what's after is it fading.
instance uniform float swung = 0.0;

varying float from_above;

void vertex() {
	from_above = smoothstep(0.42, 0.68, INV_VIEW_MATRIX[2].y);
}

void fragment() {
	// From the left through to the right, as the fighter swings it (fighter.gd).
	float hook = (half_swing + half_arc - 2.0 * half_swing * min(swung, 1.0)) / (2.0 * half_arc);
	float behind = UV.x - hook;
	float trail = smoothstep(-0.03, 0.02, behind) * exp(-max(behind, 0.0) * 2.6);
	// Wide at the hook, a line where it's been.
	float inner = mix(0.12, 0.93, clamp(behind * 1.35, 0.0, 1.0));
	float body = smoothstep(inner, mix(inner, 1.0, 0.8), UV.y) * (1.0 - smoothstep(0.955, 1.0, UV.y));
	// Drawn out into streaks along the way it went.
	float streak = 0.45 + 1.1 * smoothstep(0.3, 0.72, texture(noise, vec2(UV.x * 0.22, UV.y * 1.7)).r);
	float gone = clamp((swung - 1.0) / 0.5, 0.0, 1.0);
	ALBEDO = vec3(0.62, 0.72, 0.76) * trail * body * streak * (1.0 - gone) * (1.0 - gone) * mix(0.4, 1.0, from_above);
}
