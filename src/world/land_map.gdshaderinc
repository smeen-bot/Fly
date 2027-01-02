// The heights and colours of the land, as the Terrain3D add-on (MIT, Cory Petkovsek, Roope Palmroos and contributors) keeps them, for the ground and for what
// stands on it. Terrain3D sets these for its own material, and GroundCover for the others.

uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0;
uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625;
uniform int _region_map_size = 32;
uniform int _region_map[1024];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

// The pixel of a point of the grid, and its region's layer: -1 outside the land.
ivec3 pixel_of(vec2 point) {
	point = round(point);
	ivec2 at = ivec2(floor(point * _region_texel_size)) + _region_map_size / 2;
	bool inside = all(greaterThanEqual(at, ivec2(0))) && all(lessThan(at, ivec2(_region_map_size)));
	return ivec3(ivec2(mod(point, _region_size)), inside ? _region_map[at.y * _region_map_size + at.x] - 1 : -1);
}

float height_of(vec2 point) {
	return texelFetch(_height_maps, pixel_of(point), 0).r;
}

// How much of each material the map's colour stands for: x bare stone, y grass rather than heath.
vec2 kinds_of(vec3 map) {
	float top = max(max(map.r, map.g), max(map.b, 0.001));
	float pale = (top - min(min(map.r, map.g), map.b)) / top;
	return vec2(1.0 - smoothstep(0.15, 0.42, pale), smoothstep(0.02, 0.08, (map.g - map.r) / top));
}
