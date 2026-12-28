shader_type spatial;
// One cone of an afterburner's exhaust. The mesh is an open cylinder whose top sits at the nozzle.
// Premultiplied alpha adds light to the picture while ALPHA is 0 and covers what is behind while it is 1.

render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The targeting pod is looking: paint the purple that thermal.gdshader turns white-hot.
global uniform bool thermal_view;

// 0 is out, 1 is full afterburner.
instance uniform float power : hint_range(0.0, 1.0) = 0.0;

uniform vec3 near_colour : source_color = vec3(1.0, 0.75, 0.45);
uniform vec3 far_colour : source_color = vec3(1.0, 0.3, 0.06);
uniform float energy = 1.1;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// Metres of the mesh, and the share of them that a barely lit plume reaches.
uniform float height = 5.0;
uniform float shortest = 0.3;
// Shock diamonds along the cone. 0 is a smooth one.
uniform float diamonds = 0.0;
uniform float flow = 5.0;

varying float along;

// 1 where the shock waves cross, 0 halfway between.
float shock(float at) {
	return diamonds > 0.0 ? abs(fract(at * diamonds) * 2.0 - 1.0) : 0.0;
}

void vertex() {
	along = UV.y * 2.0;
	float ripple = textureLod(noise, vec2(UV.x, along * 0.6 - TIME * flow * 0.5), 0.0).r - 0.5;
	float width = 1.0 + ripple * 0.5 * along;
	if (diamonds > 0.0) {
		width *= mix(1.0, 0.4, shock(along));
	}
	VERTEX.xz *= width;
	VERTEX.y += along * height * (1.0 - mix(shortest, 1.0, power));
}

void fragment() {
	float back = clamp(along, 0.0, 1.0); // antialiasing reaches past the mesh, where the powers below have no answer
	float grain = texture(noise, vec2(UV.x, back * 0.8 - TIME * flow)).r
			* texture(noise, vec2(UV.x * 2.0 + 0.3, back * 1.7 - TIME * flow * 1.6)).r * 4.0;
	// Soft at the outline, but not gone when seen from straight behind, where all of the cone is outline.
	float body = mix(0.35, 1.0, abs(dot(normalize(NORMAL), VIEW)));
	float fade = pow(1.0 - back, 1.6) * smoothstep(0.0, 0.04, back);
	float glow = body * fade * power * mix(0.6, 1.4, clamp(grain, 0.0, 1.0));
	float cross_over = diamonds > 0.0 ? mix(0.15, 1.5, pow(shock(back), 3.0)) : 1.0;
	ALBEDO = mix(near_colour, far_colour, sqrt(back)) * energy * glow * cross_over;
	ALPHA = 0.0;
	if (thermal_view) {
		ALPHA = smoothstep(0.02, 0.2, glow);
		ALBEDO = vec3(1.0, 0.0, 1.0) * ALPHA;
	}
}
