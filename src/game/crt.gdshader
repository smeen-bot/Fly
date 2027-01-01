shader_type canvas_item;
// The glass of the cockpit's screen, drawn over everything on it: glow, lines, a band running down, and dark edges.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
/** Size in the layout's pixels. */
uniform vec2 size = vec2(1046.0, 685.0);
uniform float corner = 17.0;
uniform float glow = 0.55;

void fragment() {
	vec3 colour = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 around = (textureLod(screen, SCREEN_UV, 2.0).rgb + textureLod(screen, SCREEN_UV, 3.5).rgb) * 0.5;
	// None inside what is lit, so that dark letters on it stay dark.
	colour += around * glow * (1.0 - colour) * (1.0 - smoothstep(0.35, 0.65, around.g));
	vec2 at = UV * size;
	colour *= mod(at.y, 3.72) < 1.86 ? 0.84 : 1.0;
	float band = at.y - (mod(TIME, 5.0) / 5.0 * (size.y + 158.0) - 158.0);
	colour = mix(colour, vec3(0.43, 1.0, 0.59), band > 0.0 && band < 158.0 ? band / 158.0 * 0.1 : 0.0);
	// Darker towards the edges, except what is lit.
	vec2 edge = min(at, size - at);
	float shade = smoothstep(0.0, 90.0, min(edge.x, edge.y));
	colour *= mix(0.35 + 0.65 * smoothstep(0.1, 0.5, colour.g), 1.0, shade);
	vec2 past = max(vec2(corner) - edge, 0.0);
	COLOR = vec4(colour, 1.0 - smoothstep(corner - 1.0, corner + 0.5, length(past)));
}
