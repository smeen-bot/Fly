shader_type spatial;
// The buildings and clutter of build_airbase.gd. UV is metres across and down a face. UV2.x is the layer of surfaces.gdshaderinc, UV2.y how
// worn the face is. CUSTOM0 is metres to its left, right, top and bottom edge. COLOR is the paint.

#include "surfaces.gdshaderinc"

global uniform bool thermal_view;

varying flat int layer;
varying vec4 rims;
varying flat float age;
varying vec3 place;

void vertex() {
	layer = int(UV2.x + 0.5);
	age = UV2.y;
	rims = CUSTOM0;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float edge = min(min(rims.x, rims.y), min(rims.z, rims.w));
	vec4 broad = texture(wear, place.xz / 31.0 + place.yy / 19.0);
	if (layer >= GLASS) {
		float dirt = smoothstep(0.2, 0.0, edge) * 0.3 + 0.1 * texture(wear, UV * vec2(0.2, 0.08)).b;
		ALBEDO = mix(COLOR.rgb, vec3(0.12, 0.115, 0.10), dirt * 0.5);
		ROUGHNESS = mix(0.05, 0.3, dirt);
		SPECULAR = 0.8;
		vec2 waves = texture(wear, UV / 6.0).rg - 0.5;
		NORMAL = normalize(NORMAL + (TANGENT * waves.x + BINORMAL * waves.y) * 0.02); // no pane is quite flat
		if (layer == LIT) {
			// A lamp is narrow. Anything wider is a window with a lit ceiling inside.
			bool lamp = min(rims.x + rims.y, rims.z + rims.w) < 0.7;
			ALBEDO *= lamp ? 1.0 : 0.25;
			EMISSION = COLOR.rgb * (lamp ? 1.3 : 0.05 + 0.4 * exp(-max(rims.z, 0.0) / 0.45));
		}
	} else {
		vec3 look = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
		Surface found = surface_at(layer, UV, look, length(VERTEX));
		vec4 fine = texture(wear, UV / 3.7 + place.zx * 0.013);
		vec3 colour = COLOR.rgb * found.colour * mix(0.82, 1.12, broad.r);
		float rough = found.rough;
		float metal = 0.0;
		// Rain washes dirt down from the top edge, and splashes it up from the ground.
		float streak = smoothstep(0.55, 0.95, texture(wear, vec2(UV.x / 5.0, UV.y / 23.0)).b);
		float washed = streak * exp(-max(rims.z, 0.0) / 2.5) * 0.6;
		float splashed = exp(-max(rims.w, 0.0) / 0.7) * smoothstep(0.1, 0.9, fine.r * 0.6 + broad.r * 0.4);
		bool steel = layer == CLADDING || layer == STEEL;
		vec3 dirt = steel ? vec3(0.10, 0.055, 0.03) : vec3(0.055, 0.056, 0.045);
		colour = mix(colour, mix(dirt, colour * 0.6, 0.5), washed * mix(0.5, 1.0, age));
		colour = mix(colour, vec3(0.075, 0.075, 0.05), splashed * 0.55 * mix(0.6, 1.0, age));
		rough = mix(rough, 0.9, max(washed, splashed) * 0.7);
		// Paint is gone first at the edges, and steel rusts around the bare spots.
		// Only here and there, and not where it would be smaller than a pixel.
		float knocked = smoothstep(0.45, 0.9, texture(wear, UV / 9.0 + place.xz * 0.07).r) * (1.0 - smoothstep(12.0, 45.0, length(VERTEX)));
		float limit = 1.0 - age * (0.03 + 0.62 * knocked * exp(-max(edge, 0.0) / 0.03));
		float gone = smoothstep(limit, limit + 0.05, fine.g);
		float around = smoothstep(limit - 0.16, limit, fine.g) * (1.0 - gone);
		if (steel) {
			colour = mix(colour, vec3(0.10, 0.045, 0.022), around * 0.5);
			colour = mix(colour, mix(vec3(0.11, 0.055, 0.033), vec3(0.26, 0.255, 0.245), fine.r), gone);
			metal = gone * fine.r;
			rough = mix(rough, 0.55, gone);
		} else {
			vec3 under = layer == BOARDS || layer == UPRIGHT_BOARDS ? vec3(0.27, 0.24, 0.20) : COLOR.rgb * 0.62;
			colour = mix(colour, under, gone * 0.8);
			rough = mix(rough, 0.95, gone);
		}
		found.bump.xy += vec2(dFdx(gone), dFdy(gone)) * vec2(0.5, -0.5);
		ALBEDO = colour;
		ROUGHNESS = clamp(rough, 0.2, 1.0);
		METALLIC = metal;
		AO = found.sky;
		AO_LIGHT_AFFECT = 0.4;
		NORMAL = normalize(TANGENT * found.bump.x + BINORMAL * found.bump.y + NORMAL * found.bump.z);
	}
	if (thermal_view) { // the targeting pod's picture takes orange for fire
		ALBEDO = vec3(dot(ALBEDO, vec3(0.3, 0.6, 0.1)));
		EMISSION = vec3(dot(EMISSION, vec3(0.3, 0.6, 0.1)));
	}
}
