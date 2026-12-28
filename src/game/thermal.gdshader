shader_type canvas_item;
// The targeting pod's picture: cold ground and sky dark, warm things white. GroundTarget paints what is warm purple,
// and fire is orange already, so both stand out from a landscape that has no such colours.

uniform sampler2D screen : hint_screen_texture, filter_linear;

void fragment() {
	vec3 seen = texture(screen, SCREEN_UV).rgb;
	float light = dot(seen, vec3(0.3, 0.6, 0.1));
	float hot = smoothstep(0.08, 0.35, min(seen.r, seen.b) - seen.g);
	float fire = smoothstep(0.15, 0.5, seen.r - seen.b);
	float cold = mix(0.42, 0.1, light);
	float grain = fract(sin(dot(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 24.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float glow = mix(cold, 0.78 + 0.22 * light, max(hot, fire));
	COLOR = vec4(vec3(glow + grain * 0.035), 1.0);
}
