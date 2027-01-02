shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;
// The ground: rock, grass, heath and stones laid by the colour and the slope of the map, for Terrain3D to draw with.
// vertex() and the first half of fragment() are after Terrain3D's own shader (MIT, Cory Petkovsek, Roope Palmroos and contributors).
// All patterns repeat after 1,536 m or a part of it, which goes into the jumps of Fortun valley a whole number of times.

#include "res://src/world/land_map.gdshaderinc"

uniform vec3 _target_pos = vec3(0.0);
uniform float _mesh_size = 48.0;
uniform float _subdiv = 1.0;

uniform sampler2DArray colours : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray reliefs : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;

const int ROCK = 0;
const int TURF = 1;
const int HEATH = 2;
const int STONES = 3;
// Metres that a texture is wide, from tools/textures/paint_ground.py, and its depth from highest to lowest as a share of that.
const float SIZES[4] = {32.0, 8.0, 16.0, 8.0};
const float DEPTHS[4] = {0.028, 0.012, 0.018, 0.044};
// Every texture is laid a second time, this many times larger, and alone beyond so many of its widths.
const float LARGER = 8.0;
const float SEEN = 40.0;
// Parallax ends here, in metres, and looks this many times along the view.
const float PARALLAX = 70.0;
const int LOOKS = 12;

varying vec3 v_vertex;
// Metres that the ground stands out from what is around it.
varying float v_ridge;

float height_around(vec2 point) {
	return 0.25 * (height_of(point + vec2(3.0, 0.0)) + height_of(point - vec2(3.0, 0.0)) + height_of(point + vec2(0.0, 3.0)) + height_of(point - vec2(0.0, 3.0)));
}

void vertex() {
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Geomorphing between the rings of the mesh.
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ?
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) * round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start = v_vertex.xz * _vertex_density;
	vec2 end = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;
	UV = v_vertex.xz * _vertex_density;

	if (min(min(pixel_of(start - vec2(0.5)).z, pixel_of(start + vec2(1.0)).z), pixel_of(end).z) < 0) {
		v_vertex.x = 0.0 / 0.0; // past the edge of the land
	} else {
		v_vertex.y = mix(height_of(start), height_of(end), vertex_lerp);
		v_ridge = v_vertex.y - mix(height_around(start), height_around(end), vertex_lerp);
	}
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

// What the textures give at a place, added up with weights.
struct Sample {
	vec3 colour;
	float height;
	vec3 tilt; // of the normal, in the world
	float rough;
	float open;
};

// Parallax: moves uv to where the view, which goes along by this much from the highest to the lowest point, meets the texture's relief.
vec2 sink(float layer, vec2 uv, vec2 along, vec4 dd) {
	float before = 1.0;
	float ray = 1.0;
	float last = 1.0;
	for (int i = 1; i <= LOOKS; i++) {
		ray = 1.0 - float(i) / float(LOOKS);
		float here = textureGrad(colours, vec3(uv + along * (1.0 - ray), layer), dd.xy, dd.zw).a;
		if (here >= ray) {
			ray += (here - ray) / max(here - ray + last - before, 1e-4) / float(LOOKS);
			break;
		}
		last = ray;
		before = here;
	}
	return uv + along * (1.0 - ray);
}

// Adds a texture laid on one of the world's planes. across and up are the plane's axes, up the one against the texture's rows.
void lay(int kind, vec2 uv, vec4 dd, vec3 across, vec3 up, vec3 view, float facing, float distance, float weight, inout Sample sum) {
	float layer = float(kind);
	float size = SIZES[kind];
	uv /= size;
	dd /= size;
	vec3 far_uv = vec3(uv / LARGER + 0.37, layer);
	vec4 colour = textureGrad(colours, far_uv, dd.xy / LARGER, dd.zw / LARGER);
	vec4 relief = textureGrad(reliefs, far_uv, dd.xy / LARGER, dd.zw / LARGER);
	colour.rgb = mix(vec3(0.5), colour.rgb, kind == ROCK ? 0.7 : 1.0); // its cracks would be wide enough to drive in
	vec2 tilt = relief.xy * 2.0 - 1.0;
	float near = 1.0 - smoothstep(SEEN * 0.5, SEEN, distance / size);
	if (near > 0.0) {
		// Where two planes meet, two reliefs that move apart would smear.
		float deep = (1.0 - smoothstep(PARALLAX * 0.5, PARALLAX, distance)) * smoothstep(0.6, 0.95, weight);
		if (deep > 0.0) {
			uv = sink(layer, uv, vec2(dot(view, across), -dot(view, up)) / max(facing, 0.35) * DEPTHS[kind] * deep, dd);
		}
		vec4 near_colour = textureGrad(colours, vec3(uv, layer), dd.xy, dd.zw);
		vec4 near_relief = textureGrad(reliefs, vec3(uv, layer), dd.xy, dd.zw);
		colour = mix(colour, vec4(near_colour.rgb * mix(vec3(1.0), colour.rgb * 2.0, 0.6), near_colour.a), near);
		tilt = tilt * mix(1.0, 0.6, near) + (near_relief.xy * 2.0 - 1.0) * near;
		relief.ba = mix(relief.ba, near_relief.ba, near);
	}
	sum.colour += colour.rgb * weight;
	sum.height += colour.a * weight;
	sum.tilt += (across * tilt.x + up * tilt.y) * weight;
	sum.rough += relief.b * weight;
	sum.open += relief.a * weight;
}

void fragment() {
	// The land's normal and the map's colour between the four points around. 9 and 4 lookups.
	vec2 uv = UV;
	vec2 first = floor(uv);
	vec2 part = uv - first;
	ivec3 at = pixel_of(first);
	bool whole = max(at.x, at.y) < int(_region_size) - 2; // all in one region
	float heights[9];
	for (int i = 0; i < 9; i++) {
		ivec2 by = ivec2(i % 3, i / 3);
		heights[i] = i == 8 ? 0.0 : texelFetch(_height_maps, whole ? at + ivec3(by, 0) : pixel_of(first + vec2(by)), 0).r;
	}
	vec2 slope = mix(
			mix(vec2(heights[0] - heights[1], heights[0] - heights[3]), vec2(heights[1] - heights[2], heights[1] - heights[4]), part.x),
			mix(vec2(heights[3] - heights[4], heights[3] - heights[6]), vec2(heights[4] - heights[5], heights[4] - heights[7]), part.x), part.y);
	vec3 normal = normalize(vec3(slope.x, _vertex_spacing, slope.y));

	vec3 ddx = dFdxCoarse(v_vertex);
	vec3 ddy = dFdyCoarse(v_vertex);
	float mip = log2(max(length(ddx.xz), length(ddy.xz)) * _vertex_density);
	vec4 map;
	if (whole || mip > 2.0) {
		map = textureLod(_color_maps, vec3((vec2(at.xy) + part + 0.5) * _region_texel_size, float(at.z)), max(mip, 0.0));
	} else {
		map = mix(mix(texelFetch(_color_maps, at, 0), texelFetch(_color_maps, pixel_of(first + vec2(1.0, 0.0)), 0), part.x),
				mix(texelFetch(_color_maps, pixel_of(first + vec2(0.0, 1.0)), 0), texelFetch(_color_maps, pixel_of(first + vec2(1.0)), 0), part.x), part.y);
	}

	vec3 view = v_vertex - CAMERA_POSITION_WORLD;
	float distance = length(view);
	view /= distance;
	float facing = -dot(view, normal);
	vec4 flat_dd = vec4(ddx.xz, ddy.xz);
	vec3 clouds = textureGrad(wear, v_vertex.xz / 1536.0, flat_dd.xy / 1536.0, flat_dd.zw / 1536.0).rgb;
	vec3 blots = textureGrad(wear, v_vertex.xz / 192.0, flat_dd.xy / 192.0, flat_dd.zw / 192.0).rgb;

	// Which materials, and how much of each.
	float ragged = blots.r - 0.5;
	float tide = v_vertex.y + ragged * 1.5;
	map.rgb = mix(map.rgb, vec3(0.16, 0.155, 0.14), (1.0 - smoothstep(1.2, 2.4, tide)) * smoothstep(0.42, 0.48, map.a)); // washed clean
	vec2 kinds = kinds_of(map.rgb);
	kinds = mix(kinds, vec2(0.0, 1.0), smoothstep(0.55, 0.7, map.a)); // turf where it is kept clear: by runways and houses
	float light = max(dot(map.rgb, vec3(0.3, 0.6, 0.1)), smoothstep(0.55, 0.7, map.a));
	float steep = 1.0 - normal.y;
	float ridge = clamp(v_ridge / 9.0, -1.0, 1.0);
	float bare = max(kinds.x, smoothstep(0.24, 0.42, steep));
	bare = smoothstep(0.3, 0.7, bare + ragged * 0.9 * (1.0 - abs(bare * 2.0 - 1.0) * 0.6) + ridge * 0.25);
	float shore = 1.0 - smoothstep(2.0, 5.0, tide);
	// Stones lie where it is level and dark (gravel, yards and roads) or by the sea, and in drifts below the cliffs.
	float loose = max(smoothstep(0.06, 0.02, steep) * smoothstep(0.2, 0.15, light), shore * smoothstep(0.3, 0.12, steep));
	loose = max(loose, smoothstep(0.55, 0.7, blots.b) * smoothstep(0.36, 0.28, steep) * smoothstep(0.1, 0.16, steep) * (0.5 - ridge));
	float green = clamp(kinds.y + ragged * 0.5 * kinds.y, 0.0, 1.0);
	vec4 share = vec4(bare * (1.0 - loose), (1.0 - bare) * green, (1.0 - bare) * (1.0 - green), bare * loose); // in the order of the constants

	// Each one's textures, and the higher parts of one over the lower of another.
	vec3 colour = vec3(0.0);
	vec3 tilt = vec3(0.0);
	float rough = 0.0;
	float open = 0.0;
	float total = 0.0;
	float streaks = 0.0;
	for (int kind = 0; kind < 4; kind++) {
		if (share[kind] < 0.02) {
			continue;
		}
		Sample sum = Sample(vec3(0.0), 0.0, vec3(0.0), 0.0, 0.0);
		if (kind == ROCK) { // on all three planes, so that it is not drawn out on cliffs
			vec3 planes = pow(abs(normal), vec3(5.0));
			planes = max(planes / (planes.x + planes.y + planes.z) - 0.08, 0.0);
			planes /= planes.x + planes.y + planes.z;
			if (planes.y > 0.0) {
				lay(ROCK, v_vertex.xz, flat_dd, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0), view, facing, distance, planes.y, sum);
			}
			if (planes.x > 0.0) {
				vec4 dd = vec4(ddx.z, -ddx.y, ddy.z, -ddy.y);
				vec2 side = vec2(v_vertex.z, -v_vertex.y);
				lay(ROCK, side, dd, vec3(0.0, 0.0, 1.0), vec3(0.0, 1.0, 0.0), view, facing, distance, planes.x, sum);
				streaks += planes.x * textureGrad(wear, side / 384.0, dd.xy / 384.0, dd.zw / 384.0).g;
			}
			if (planes.z > 0.0) {
				vec4 dd = vec4(ddx.x, -ddx.y, ddy.x, -ddy.y);
				vec2 side = vec2(v_vertex.x, -v_vertex.y);
				lay(ROCK, side, dd, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), view, facing, distance, planes.z, sum);
				streaks += planes.z * textureGrad(wear, side / 384.0, dd.xy / 384.0, dd.zw / 384.0).g;
			}
		} else {
			lay(kind, v_vertex.xz, flat_dd, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, -1.0), view, facing, distance, 1.0, sum);
		}
		float weight = pow(share[kind], 1.5) * exp2((sum.height - 0.5) * 7.0);
		colour += sum.colour * weight;
		tilt += sum.tilt * weight;
		rough += sum.rough * weight;
		open += sum.open * weight;
		total += weight;
	}
	colour *= 2.0 * map.rgb / total;
	tilt /= total;
	rough /= total;
	open /= total;

	// Weather. Large patches are paler and darker, ridges are scoured and hollows gather soil, water runs down the cliffs and blackens them.
	colour *= 0.72 + 0.56 * clouds.r;
	colour *= mix(vec3(1.0), vec3(0.67, 0.68, 0.67), bare); // the map's rock is pale, as it was seen from above
	colour *= 1.0 + bare * ridge * 0.45;
	float black = bare * smoothstep(0.52, 0.8, streaks) * smoothstep(0.2, 0.4, steep);
	colour *= 1.0 - 0.6 * black;
	rough -= 0.25 * black;
	float lichen = bare * smoothstep(0.62, 0.8, blots.g) * (1.0 - black) * (1.0 - shore);
	colour = mix(colour, colour * vec3(0.97, 1.03, 0.84), lichen);
	// By the sea stone is wet, and covered in weed up to where the tide goes.
	float wet = bare * (1.0 - smoothstep(0.6, 2.2, tide));
	colour = mix(colour, colour * 0.42, wet);
	colour = mix(colour, vec3(0.030, 0.031, 0.014), bare * (1.0 - smoothstep(0.1, 1.0, tide)) * 0.75);
	rough = mix(rough, 0.38, wet);

	// Lakes are painted on the ground.
	float lake = smoothstep(0.37, 0.33, map.a + ragged * 0.06);
	colour = mix(colour, map.rgb, lake);
	tilt *= smoothstep(-0.1, 0.35, facing) * 0.6 + 0.4; // seen along the slope, it would turn away from the eye
	if (lake > 0.0) { // ripples, drifting
		vec2 drift = v_vertex.xz + TIME * vec2(0.7, 0.4);
		vec2 ripples = textureGrad(reliefs, vec3(drift / 48.0, float(TURF)), flat_dd.xy / 48.0, flat_dd.zw / 48.0).xy
				+ textureGrad(reliefs, vec3(-drift.yx / 32.0, float(HEATH)), flat_dd.xy / 32.0, flat_dd.zw / 32.0).xy - 1.0;
		tilt = mix(tilt, vec3(ripples.x, 0.0, -ripples.y) * 0.22, lake);
	}
	open = mix(open, 1.0, lake);

	NORMAL = (VIEW_MATRIX * vec4(normalize(normal + tilt), 0.0)).xyz;
	ALBEDO = colour;
	ROUGHNESS = mix(clamp(rough, 0.3, 1.0), 0.12, lake);
	SPECULAR = mix(0.25, 0.5, max(wet, lake));
	AO = open;
	AO_LIGHT_AFFECT = 0.35;
}
