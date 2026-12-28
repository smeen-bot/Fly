shader_type spatial;
// A small lamp with a soft halo that always faces the camera. The targeting pod sees heat, so not this.

render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform bool thermal_view;

uniform vec3 tint : source_color = vec3(1.0);
uniform float energy = 3.0;
// Seconds between flashes of a strobe, or 0 for a steady light, and how long each lasts.
uniform float period = 0.0;
uniform float flash = 0.08;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	if (thermal_view || (period > 0.0 && mod(TIME, period) > flash)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float out_from_middle = length(UV - 0.5) * 2.0;
	ALBEDO = tint * energy;
	ALPHA = smoothstep(0.3, 0.12, out_from_middle) + 0.12 * pow(max(1.0 - out_from_middle, 0.0), 2.0);
}
