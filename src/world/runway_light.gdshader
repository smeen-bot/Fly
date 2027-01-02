shader_type spatial;
render_mode unshaded, shadows_disabled;
// A runway light: as small as a real one from close by, and larger further off, so that it still shows from the air.

uniform vec3 colour : source_color;

void vertex() {
	vec3 middle = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX *= mix(0.27, 1.0, smoothstep(10.0, 250.0, length(middle)));
}

void fragment() {
	ALBEDO = colour;
}
