shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The light a lamp hangs in the damp round it (Look.halo): bright close in and gone by
// the edge, with no edge to see. It faces the camera, stands a little toward it so the
// lamp's own head doesn't cut it, and thins where it comes near something solid.

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 color : source_color = vec3(1.0, 0.8, 0.5);
uniform float power = 1.0;
instance uniform float level = 1.0;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	at += normalize(CAMERA_POSITION_WORLD - at) * 0.35;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(at, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float l = length(UV * 2.0 - 1.0);
	float edge = max(0.0, 1.0 - l);
	float glow = (0.55 * exp(-l * l * 60.0) + 0.17 * exp(-l * 7.0) + 0.035 * edge) * smoothstep(0.0, 0.5, edge);
	float d = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float room = VERTEX.z - behind.z / behind.w;
	ALBEDO = color * power * level * glow * smoothstep(0.0, 0.6, room);
}
