shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, alpha_to_coverage;
// Tufts of grass, or cushions of heather, cut out of a picture that has the two side by side.

#include "ground_cover.gdshaderinc"

uniform sampler2D tufts : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool heather = false;
// Metres, of a large one.
uniform vec2 size = vec2(0.9, 0.5);

varying vec3 v_tint;

void vertex() {
	vec2 corner = MODEL_MATRIX[3].xz;
	Spot spot = spot_of(corner, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec2 kinds = kinds_of(spot.map.rgb);
	float chance = (1.0 - kinds.x) * (heather ? (1.0 - kinds.y) * 0.75 : mix(0.25, 1.0, kinds.y));
	float grown = spot.fade * mix(0.55, 1.15, spot.luck.w);
	bool cleared = spot.map.a > 0.6;
	if (heather ? cleared : spot.map.a > 0.9) { // roads have none at all
		chance = 0.0;
	}
	if (cleared) { // mown
		grown *= 0.5;
	}
	if (spot.luck.z > chance || spot.map.a < 0.45 || spot.place.y < 1.5 || spot.normal.y < 0.72 || grown <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		float turn = spot.luck.w * 6.283 * 7.0;
		vec3 at = VERTEX * vec3(size.x, size.y, size.x) * grown;
		at.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at.xz;
		float sway = heather ? 0.02 : 0.10;
		at.xz += VERTEX.y * VERTEX.y * grown * sway * vec2(sin(TIME * 1.9 + corner.x * 0.7 + corner.y * 0.3), cos(TIME * 1.4 + corner.y * 0.6));
		at.y -= dot(at.xz, spot.normal.xz) / spot.normal.y + 0.04;
		VERTEX = (VIEW_MATRIX * vec4(spot.place + at, 1.0)).xyz;
	}
	v_tint = mix(vec3(1.0), spot.map.rgb / max(dot(spot.map.rgb, vec3(0.3, 0.6, 0.1)), 0.01), 0.5) * mix(0.7, 1.1, fract(spot.luck.z * 37.0));
	v_tint *= heather ? vec3(1.0) : vec3(0.95, 0.94, 1.2); // less yellow than the picture
	UV.x = UV.x * 0.5 + (heather ? 0.5 : 0.0);
	// Lit like the ground it stands on, or every card would catch the sun its own way.
	NORMAL = (VIEW_MATRIX * vec4(normalize(spot.normal + vec3(0.0, 0.5, 0.0)), 0.0)).xyz;
}

void fragment() {
	vec4 picture = texture(tufts, UV);
	ALBEDO = as_seen(picture.rgb * v_tint * (heather ? 0.75 : 1.0));
	ALPHA = picture.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ALPHA_ANTIALIASING_EDGE = 0.2;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tufts, 0));
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL; // both sides the same: cull_disabled turns the back's around
	AO = mix(0.35, 1.0, 1.0 - UV.y);
	AO_LIGHT_AFFECT = 0.7;
	BACKLIGHT = ALBEDO * 0.35;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
