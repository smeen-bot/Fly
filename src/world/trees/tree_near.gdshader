shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// From PelvisBass' Godot-Experiments, MIT, changed: see CREDITS.md.
// A tree near the camera, drawn as a mesh. It is lit like its picture and dissolves into it with distance.

#include "tree_views.gdshaderinc"

global uniform bool thermal_view;

uniform sampler2D albedo : source_color, filter_linear_mipmap;
// 0 = bark, 1 = needles or twigs, which are cut out of the picture
uniform float leaf = 0.0;
uniform float alpha_cutoff = 0.24;
uniform vec3 crown_center;
uniform vec2 fade = vec2(200.0, 260.0);
uniform vec2 shadow_fade = vec2(40.0, 60.0);
uniform vec3 viewer;

varying float v_gone;
varying vec3 v_normal;
varying vec3 v_from_crown;

void vertex() {
	v_gone = mesh_gone(MODEL_MATRIX[3].xyz, viewer, IN_SHADOW_PASS ? shadow_fade : fade);
	v_normal = mat3(MODEL_MATRIX) * NORMAL;
	v_from_crown = mat3(MODEL_MATRIX) * (VERTEX - crown_center);
	if (v_gone >= 0.995) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (v_gone > 0.005 && ign_dither(FRAGCOORD.xy) <= v_gone) {
		discard;
	}
	vec4 seen = texture(albedo, UV, -1.2); // sharper than usual, or the needles melt away with distance
	if (leaf > 0.5 && seen.a < alpha_cutoff) {
		discard;
	}
	// Towards the viewer, as in the pictures, and needles bent outwards from the crown.
	// FRONT_FACING is the wrong way round in reflection probes, so take the side from the geometry.
	vec3 face = cross(dFdx(VERTEX), dFdy(VERTEX));
	face *= sign(dot(face, VIEW));
	vec3 normal = normalize(v_normal);
	normal *= dot(mat3(VIEW_MATRIX) * normal, face) < 0.0 ? -1.0 : 1.0;
	normal = normalize(mix(normal, normalize(v_from_crown), leaf * 0.42));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	ALBEDO = thermal_view ? cold(seen.rgb) : seen.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

void light() {
	float facing_sun = clamp(dot(-LIGHT, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += foliage_diffuse(dot(NORMAL, LIGHT), facing_sun, leaf) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += vec3(foliage_specular(NORMAL, LIGHT, VIEW)) * ATTENUATION * LIGHT_COLOR / PI;
}
