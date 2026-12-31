shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Water that runs down a river: UV is metres across and along it, UV2 how steep it is and metres from its middle to its banks.
// Ripples and foam are carried along for a while and then start over, two of them in turns, so that they can go
// at any speed at any place without being pulled apart.

uniform sampler2D bumps : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep : source_color = vec3(0.05, 0.19, 0.21);
uniform vec3 shallow : source_color = vec3(0.16, 0.33, 0.31);
uniform vec3 foam : source_color = vec3(0.86, 0.92, 0.93);
// Metres a second on level ground, and how much more for every metre down per metre along.
uniform float speed = 3.0;
uniform float speed_steep = 14.0;
const float TURN = 4.0; // seconds
// Far away the ground is drawn with fewer points. This share nearer to the eye, the water stays in front of it.
const float NEARER = 0.0015;

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * (1.0 - NEARER);
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	TANGENT = normalize(MODELVIEW_NORMAL_MATRIX * TANGENT);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	float steep = UV2.x;
	float rate = min(speed + speed_steep * steep, 11.0);
	float turn = TIME / TURN;
	vec2 phase = fract(vec2(turn, turn + 0.5));
	float second = abs(phase.x * 2.0 - 1.0);
	vec2 a = vec2(UV.x, UV.y - (phase.x - 0.5) * TURN * rate);
	vec2 b = vec2(UV.x, UV.y - (phase.y - 0.5) * TURN * rate) + vec2(17.3, 41.7);
	// Drawn out along the river.
	const vec2 WIDE = vec2(1.0 / 26.0, 1.0 / 90.0);
	const vec2 FINE = vec2(1.0 / 6.0, 1.0 / 40.0);
	float waves = mix(texture(bumps, a * WIDE).r, texture(bumps, b * WIDE).r, second);
	float froth = mix(texture(bumps, a * FINE).r, texture(bumps, b * FINE).r, second);
	vec3 bent = mix(texture(ripples, a * WIDE).xyz, texture(ripples, b * WIDE).xyz, second) * 0.5
			+ mix(texture(ripples, a * FINE).xyz, texture(ripples, b * FINE).xyz, second) * 0.5;
	float bank = UV2.y - abs(UV.x); // metres to it
	float edge = 1.0 - smoothstep(0.0, min(4.0, UV2.y * 0.6), bank);
	// White where it is steep, in streaks where it is not, and along the banks.
	float white = smoothstep(0.03, 0.5, steep) * 0.32 + edge * 0.1;
	float streaks = waves * 0.6 + froth * 0.4;
	float foamy = smoothstep(0.57 - white, 0.86 - white * 0.7, streaks) * mix(0.45, 1.0, smoothstep(0.02, 0.2, steep));
	ALBEDO = mix(mix(deep, shallow, clamp(edge * 0.7 + (waves - 0.5) * 0.9, 0.0, 1.0)), foam, foamy);
	ROUGHNESS = mix(0.14, 0.7, foamy);
	SPECULAR = 0.5;
	NORMAL_MAP = bent;
	NORMAL_MAP_DEPTH = mix(0.5, 1.3, smoothstep(0.0, 0.3, steep));
}
