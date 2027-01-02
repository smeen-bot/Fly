// The repeating materials of all buildings, painted by tools/textures/paint_buildings.py, with relief that shifts with the
// eye (parallax occlusion mapping) and weather. Used by building.gdshader and city.gdshader.

uniform sampler2DArray surfaces_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surfaces_relief : filter_linear_mipmap_anisotropic, repeat_enable;
// R clouds, G chips, B streaks that run down, A spots. All but the spots are spread evenly from 0 to 1.
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
// Metres from the eye within which the relief is real depth, not only shading.
uniform float deep_within = 30.0;

const int CONCRETE = 0;
const int CLADDING = 1;
const int STEEL = 2;
const int BOARDS = 3;
const int PLASTER = 4;
const int TILES = 5;
const int FELT = 6;
const int UPRIGHT_BOARDS = 7;
const int GLASS = 8;
const int LIT = 9;
// Metres that a picture is wide, and from its lowest to its highest point.
const float SIZES[8] = {6.0, 2.0, 3.0, 2.0, 4.0, 2.4, 4.0, 2.0};
const float DEPTHS[8] = {0.0, 0.045, 0.0, 0.022, 0.0, 0.07, 0.0, 0.022};
const int STEPS = 10;

struct Surface {
	vec3 colour; // to multiply paint with, 1 on average
	vec3 bump;
	float rough;
	float sky; // how much of it this place sees
};

// metres: across and down the surface. look: from the surface to the eye, as x across, y up and z out of it.
Surface surface_at(int layer, vec2 metres, vec3 look, float away) {
	vec2 uv = metres / SIZES[layer];
	vec2 dx = dFdx(metres) / SIZES[layer]; // in this order, for where the layer changes within a face
	vec2 dy = dFdy(metres) / SIZES[layer];
	float depth = DEPTHS[layer] * (1.0 - smoothstep(deep_within * 0.6, deep_within, away));
	if (depth > 0.001) {
		vec2 shift = vec2(-look.x, look.y) / max(look.z, 0.15) * depth / SIZES[layer] / float(STEPS);
		float before = 0.0;
		float gap = 0.0;
		for (int i = 0; i < STEPS; i++) {
			gap = (1.0 - textureGrad(surfaces_color, vec3(uv, float(layer)), dx, dy).a) * float(STEPS) - float(i);
			if (gap <= 0.0) {
				break;
			}
			before = gap;
			uv += shift;
		}
		uv += shift * gap / max(before - gap, 0.001) * step(gap, 0.0);
	}
	vec4 relief = textureGrad(surfaces_relief, vec3(uv, float(layer)), dx, dy);
	Surface found;
	found.colour = textureGrad(surfaces_color, vec3(uv, float(layer)), dx, dy).rgb * 2.0;
	vec2 slope = relief.rg * 2.0 - 1.0;
	found.bump = vec3(slope, sqrt(max(1.0 - dot(slope, slope), 0.05)));
	found.rough = relief.b;
	found.sky = relief.a;
	return found;
}
