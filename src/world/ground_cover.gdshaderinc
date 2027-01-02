// What GroundCover's shaders share: where each thing stands. Nothing is stored: every cell of the map always grows the same thing, and the shader
// works out which. The cells repeat after 1,536 m, which goes into the jumps of Fortun valley a whole number of times.

#include "land_map.gdshaderinc"

global uniform bool thermal_view;

// Metres between cells, and how far things are seen.
uniform float spacing = 1.0;
uniform float seen = 100.0;
// Rectangles of pavement: a corner's x and z, the direction of its sides, and its size.
uniform vec4 paved[12];
uniform vec2 paved_size[12];
uniform int paved_count = 0;

struct Spot {
	vec3 place;
	vec3 normal;
	vec4 luck; // four chances from 0 to 1
	vec4 map;  // the ground's colour, whose alpha is Terrain.CLEARED near buildings
	float fade; // 1 near, 0 where it ends
};

vec4 chances(ivec2 cell) {
	uvec2 at = uvec2(cell);
	uvec4 v = uvec4(at.x, at.y, at.x ^ at.y, at.x + 7919u * at.y) * 1664525u + 1013904223u;
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	v ^= v >> uvec4(16u);
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	return vec4(v & uvec4(0xffffu)) / 65535.0;
}

Spot spot_of(vec2 corner, vec3 eye) {
	Spot spot;
	float cells = round(1536.0 / spacing);
	spot.luck = chances(ivec2(mod(round(corner / spacing), cells)));
	vec2 at = corner + spot.luck.xy * spacing;
	vec2 grid = at * _vertex_density;
	vec2 first = floor(grid);
	vec2 part = grid - first;
	float here = height_of(first);
	float right = height_of(first + vec2(1.0, 0.0));
	float below = height_of(first + vec2(0.0, 1.0));
	float across = height_of(first + vec2(1.0));
	// The lower of the two ways to split the square into triangles.
	float one = part.x + part.y < 1.0 ? here + (right - here) * part.x + (below - here) * part.y
			: across + (below - across) * (1.0 - part.x) + (right - across) * (1.0 - part.y);
	float other = part.x > part.y ? here + (right - here) * part.x + (across - right) * part.y : here + (below - here) * part.y + (across - below) * part.x;
	spot.place = vec3(at.x, min(one, other), at.y);
	spot.normal = normalize(vec3(here - right + below - across, 2.0 * _vertex_spacing, here - below + right - across));
	spot.map = texelFetch(_color_maps, pixel_of(grid), 0);
	spot.fade = 1.0 - smoothstep(0.7, 0.95, distance(spot.place, eye) / seen);
	for (int i = 0; i < paved_count; i++) {
		vec2 off = at - paved[i].xy;
		vec2 along = vec2(dot(off, paved[i].zw), dot(off, vec2(-paved[i].w, paved[i].z)));
		if (all(greaterThan(along, vec2(-0.6))) && all(lessThan(along, paved_size[i] + 0.6))) {
			spot.fade = 0.0;
		}
	}
	return spot;
}

// The targeting pod's picture takes orange for fire.
vec3 as_seen(vec3 colour) {
	return thermal_view ? vec3(dot(colour, vec3(0.3, 0.6, 0.1))) : colour;
}
