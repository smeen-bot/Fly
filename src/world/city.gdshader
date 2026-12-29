shader_type spatial;
// The buildings of City: walls in the instance's colour under a dark roof. For Forward+; one texture-free pass.

global uniform bool thermal_view;

uniform vec3 roof_colour : source_color = vec3(0.25, 0.25, 0.26);

void fragment() {
	vec3 colour = mix(COLOR.rgb, roof_colour, UV.x);
	// The targeting pod's picture takes orange for fire, so it sees no colour in red and yellow walls.
	ALBEDO = thermal_view ? vec3(dot(colour, vec3(0.3, 0.6, 0.1))) : colour;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
