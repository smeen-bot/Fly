shader_type canvas_item;
// Shows the jet the way the cockpit's green screen would.

uniform float contrast = 2.3;
uniform float brightness = 0.95;

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	float light = dot(colour.rgb / max(colour.a, 0.001), vec3(0.3, 0.59, 0.11));
	light = clamp((light - 0.52) * contrast + 0.5, 0.0, 1.0) * brightness;
	COLOR = vec4(vec3(0.05, 0.95, 0.07) * light, colour.a);
}
