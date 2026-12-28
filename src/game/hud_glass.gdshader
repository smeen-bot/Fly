shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// The glass of the head-up display. Its picture is focused far away: each symbol stays over its place in the sky wherever the head is,
// and is cut off at the edge of the glass. Works in the cockpit's own 3D world, whose axes are the aircraft's.

uniform sampler2D picture : source_color, filter_linear;
// Tangent of half the picture's width, and of how far its middle is above the nose. The same as in cockpit_hud.gd.
uniform float half_width = 0.13;
uniform float middle = -0.05;
uniform float brightness = 1.0;
uniform vec4 tint : source_color = vec4(0.5, 0.75, 0.6, 0.03);

void fragment() {
	vec3 way = (INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;
	vec2 at = vec2(way.x, middle - way.y / -way.z) / vec2(-way.z, 1.0) / (2.0 * half_width) + 0.5;
	vec4 light = way.z < 0.0 && all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0))) ? textureLod(picture, at, 0.0) : vec4(0.0);
	ALPHA = mix(tint.a, 1.0, light.a);
	ALBEDO = mix(tint.rgb, light.rgb / max(light.a, 0.001) * brightness, light.a / ALPHA);
}
