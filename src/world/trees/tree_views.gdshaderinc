// From PelvisBass' Godot-Experiments, MIT, changed: see CREDITS.md.
// What the tree shaders share: which of the baked pictures shows a side of the tree, the change from mesh to picture,
// and the light. The baker (tools/models/tree_baker.gd) has the first two functions too; change both together.

const float GRID = 12.0; // TreePicture.GRID
const float EXT_MIN_ELEV = -0.18; // -10.3 deg below horizon for ground-level upward views
const float HALF_PI = 1.57079632679;

vec2 hemi_octa_encode(vec3 d) {
	float ext_elev = asin(clamp(d.y, EXT_MIN_ELEV, 1.0));
	float elev = clamp((ext_elev - EXT_MIN_ELEV) / (HALF_PI - EXT_MIN_ELEV), 0.0, 1.0) * HALF_PI;
	vec2 horiz = (length(d.xz) > 1e-5) ? normalize(d.xz) : vec2(1.0, 0.0);
	vec3 hemi = vec3(horiz.x * cos(elev), max(sin(elev), 0.0001), horiz.y * cos(elev));
	hemi /= (abs(hemi.x) + abs(hemi.y) + abs(hemi.z));
	vec2 e = vec2(hemi.x + hemi.z, hemi.x - hemi.z);
	return clamp(e * 0.5 + 0.5, vec2(0.0), vec2(1.0));
}

vec3 hemi_octa_decode(vec2 uv) {
	vec2 e = uv * 2.0 - 1.0;
	vec2 t = vec2(e.x + e.y, e.x - e.y) * 0.5;
	float y_oct = max(1.0 - abs(t.x) - abs(t.y), 0.0);
	vec3 hemi = normalize(vec3(t.x, y_oct, t.y));
	float elev = asin(clamp(hemi.y, 0.0, 1.0));
	float ext_elev = mix(EXT_MIN_ELEV, HALF_PI, elev / HALF_PI);
	vec2 horiz = (length(hemi.xz) > 1e-5) ? normalize(hemi.xz) : vec2(1.0, 0.0);
	float ce = cos(ext_elev);
	return normalize(vec3(horiz.x * ce, sin(ext_elev), horiz.y * ce));
}

void compute_frame_basis(vec3 d, out vec3 right, out vec3 up) {
	vec3 up_ref = (abs(d.y) > 0.999) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	right = normalize(cross(up_ref, d));
	up = normalize(cross(d, right));
}

void compute_octa_barycentric(
		vec2 grid_pos,
		out vec2 c0,
		out vec2 c1,
		out vec2 c2,
		out float w0,
		out float w1,
		out float w2
) {
	vec2 cell0 = min(floor(grid_pos), vec2(GRID - 2.0));
	vec2 frac = clamp(grid_pos - cell0, vec2(0.0), vec2(1.0));
	c0 = cell0;
	c2 = cell0 + vec2(1.0, 1.0);
	if (frac.x > frac.y) {
		c1 = cell0 + vec2(1.0, 0.0);
		w0 = 1.0 - frac.x;
		w1 = frac.x - frac.y;
		w2 = frac.y;
	} else {
		c1 = cell0 + vec2(0.0, 1.0);
		w0 = 1.0 - frac.y;
		w1 = frac.y - frac.x;
		w2 = frac.x;
	}
}

float ign_dither(vec2 frag_coord) {
	return fract(52.9829189 * fract(dot(frag_coord, vec2(0.06711056, 0.00583715))));
}

// The picture appears in the first half of the fade and the mesh goes in the second, so that one of them is always whole.
// Were both half there, a tree would thin out wherever their outlines differ.
float picture_share(vec3 foot, vec3 viewer, vec2 fade) {
	return smoothstep(fade.x, mix(fade.x, fade.y, 0.5), distance(foot, viewer));
}

// The share of the mesh that is gone.
float mesh_gone(vec3 foot, vec3 viewer, vec2 fade) {
	return smoothstep(mix(fade.x, fade.y, 0.5), fade.y, distance(foot, viewer));
}

const vec3 THROUGH_COLOR = vec3(0.6, 0.71, 0.89); // pale, or it would tint the snow on the twigs
const float THROUGH = 0.3;

// Light on thin needles and twigs. Returns the factor for DIFFUSE_LIGHT; the engine multiplies that by ALBEDO itself.
//   facing_sun  1 when looking straight into the light
//   leaf        0 = bark, 1 = needles or twigs
vec3 foliage_diffuse(float n_dot_l, float facing_sun, float leaf) {
	float wrap = 0.3 * leaf;
	float front = clamp((n_dot_l + wrap) / (1.0 + wrap), 0.0, 1.0);
	float through = facing_sun * facing_sun * facing_sun * 1.2 + clamp(0.3 - 0.5 * n_dot_l, 0.0, 1.0) * 0.4;
	vec3 tint = THROUGH_COLOR / dot(THROUGH_COLOR, vec3(0.2126, 0.7152, 0.0722));
	return vec3(front) + tint * (through * leaf * THROUGH);
}

// Faint sheen. Leaves point everywhere, so a strong highlight on an averaged normal reads as pale blotches.
float foliage_specular(vec3 n, vec3 l, vec3 v) {
	float n_dot_h = clamp(dot(n, normalize(l + v)), 0.0, 1.0);
	return pow(n_dot_h, 24.0) * 0.05 * clamp(dot(n, l) * 4.0, 0.0, 1.0);
}

// The targeting pod's picture takes orange for fire, and pine bark is orange.
vec3 cold(vec3 color) {
	return vec3(dot(color, vec3(0.3, 0.6, 0.1)));
}
