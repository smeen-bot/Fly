shader_type spatial;
render_mode skip_vertex_transform;
// Boulders on the mountains, in the heath and along the shores, each turned and drawn out its own way, in the ground's own rock.

#include "ground_cover.gdshaderinc"

uniform sampler2DArray colours : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray reliefs : filter_linear_mipmap_anisotropic, repeat_enable;
// Metres, of a large one.
uniform float size = 6.0;

varying vec3 v_place;
varying vec3 v_normal;
varying float v_above;
varying float v_shade;

void vertex() {
	vec2 corner = MODEL_MATRIX[3].xz;
	Spot spot = spot_of(corner, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec2 kinds = kinds_of(spot.map.rgb);
	float light = dot(spot.map.rgb, vec3(0.3, 0.6, 0.1));
	float shore = smoothstep(4.0, 1.5, spot.place.y);
	float yard = smoothstep(0.95, 0.99, spot.normal.y) * smoothstep(0.2, 0.15, light) * (1.0 - shore); // roads and towns are grey too
	float chance = mix(0.12 * (1.0 - kinds.y), 0.45, kinds.x) * (1.0 - yard) + shore * 0.5;
	vec4 more = chances(ivec2(mod(round(corner / spacing), round(1536.0 / spacing))) + 4001);
	float grown = spot.fade * mix(0.15, 1.0, pow(more.x, 5.0)) * size;
	if (spot.luck.z > chance || spot.map.a > 0.6 || spot.map.a < 0.45 || spot.place.y < -1.0 || spot.normal.y < 0.66 || spot.fade <= 0.0) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		vec3 drawn = mix(vec3(0.7), vec3(1.25), more.yzw) * vec3(1.0, 0.65, 1.0);
		vec3 axis = normalize(more.zwy - 0.5 + vec3(0.0, 1e-3, 0.0));
		float turn = spot.luck.w * 6.283;
		vec3 a = axis * sin(turn * 0.5);
		float w = cos(turn * 0.5);
		vec3 at = VERTEX + 2.0 * cross(a, cross(a, VERTEX) + w * VERTEX);
		vec3 up = NORMAL + 2.0 * cross(a, cross(a, NORMAL) + w * NORMAL);
		at *= drawn * grown;
		v_normal = normalize(up / drawn);
		v_above = at.y / grown + 0.35;
		v_place = spot.place + at + vec3(0.0, 0.25 * grown, 0.0);
		VERTEX = (VIEW_MATRIX * vec4(v_place, 1.0)).xyz;
	}
	v_shade = mix(0.75, 1.15, more.y);
	NORMAL = (VIEW_MATRIX * vec4(v_normal, 0.0)).xyz;
}

void fragment() {
	vec3 planes = pow(abs(v_normal), vec3(4.0));
	planes /= planes.x + planes.y + planes.z;
	const float METRES = 12.0;
	vec3 uv_x = vec3(vec2(v_place.z, -v_place.y) / METRES, 0.0);
	vec3 uv_y = vec3(v_place.xz / METRES, 0.0);
	vec3 uv_z = vec3(vec2(v_place.x, -v_place.y) / METRES, 0.0);
	vec4 colour = texture(colours, uv_x) * planes.x + texture(colours, uv_y) * planes.y + texture(colours, uv_z) * planes.z;
	vec4 x = texture(reliefs, uv_x);
	vec4 y = texture(reliefs, uv_y);
	vec4 z = texture(reliefs, uv_z);
	vec2 tx = (x.xy * 2.0 - 1.0) * planes.x;
	vec2 ty = (y.xy * 2.0 - 1.0) * planes.y;
	vec2 tz = (z.xy * 2.0 - 1.0) * planes.z;
	vec3 normal = normalize(v_normal + vec3(ty.x + tz.x, tx.y + tz.y, tx.x - ty.y));
	float moss = smoothstep(0.55, 0.85, normal.y + (colour.a - 0.5) * 0.7) * smoothstep(3.0, 8.0, v_place.y) * 0.75;
	float wet = 1.0 - smoothstep(0.8, 2.0, v_place.y);
	vec3 rock = vec3(0.155, 0.152, 0.144) * 2.0 * colour.rgb * v_shade;
	vec3 paint = mix(rock, vec3(0.072, 0.080, 0.034) * (0.5 + colour.a), moss) * mix(1.0, 0.42, wet);
	ALBEDO = as_seen(paint);
	NORMAL = (VIEW_MATRIX * vec4(normal, 0.0)).xyz;
	vec3 planed = vec3(x.b, y.b, z.b);
	ROUGHNESS = mix(mix(dot(planed, planes), 0.95, moss), 0.38, wet);
	SPECULAR = mix(0.25, 0.5, wet);
	AO = dot(vec3(x.a, y.a, z.a), planes) * smoothstep(-0.3, 0.5, v_above);
	AO_LIGHT_AFFECT = 0.5;
}
