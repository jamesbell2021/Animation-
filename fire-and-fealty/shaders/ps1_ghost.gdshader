shader_type spatial;
// The same as ps1.gdshader, but see-through: roofs and trees lifted out of the way of what is under them.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
#define GHOST
#include "res://shaders/ps1.gdshaderinc"
