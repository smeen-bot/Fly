// What all paved ground shares: asphalt with real depth close to the eye (parallax occlusion mapping), cracks, stains and damp.
// Used by pavement.gdshader and road.gdshader.

uniform sampler2D asphalt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_height : filter_linear_mipmap, repeat_enable;
// R clouds, G chips, B streaks, A spots, as in surfaces.gdshaderinc.
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 asphalt_tint : source_color;
uniform float asphalt_tile = 3.0;
// Metres from the eye within which stones and joints have real depth, and how deep they are.
uniform float deep_within = 22.0;
uniform float stones_deep = 0.014;

const int STEPS = 12;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x), mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

// 1 on a line this many metres wide between cells. Fades instead of flickering once thinner than a pixel.
float joint(float along, float cell, float width, float pixel) {
	float off = abs(fract(along / cell + 0.5) - 0.5) * cell;
	float drawn = max(width, pixel);
	return (1.0 - smoothstep(drawn * 0.5, drawn * 0.5 + pixel, off)) * width / drawn;
}

// 1 on cracks: one runs through some of the cells of a grid this many metres wide, and breaks off at its sides.
float cracks(vec2 p, float cell, float pixel) {
	vec2 key = floor(p / cell);
	vec2 luck = vec2(hash(key + 5.0), hash(key + 11.0));
	if (luck.x < 0.62) {
		return 0.0;
	}
	vec2 middle = (key + 0.3 + 0.4 * vec2(hash(key + 17.0), hash(key + 23.0))) * cell;
	float angle = luck.y * 6.2832;
	float ragged = (noise(p * 0.9) - 0.5) * 1.5 + (noise(p * 4.0) - 0.5) * 0.35 + (noise(p * 17.0) - 0.5) * 0.09;
	float line = abs(dot(p - middle, vec2(cos(angle), sin(angle))) + ragged);
	float wide = 0.018 * smoothstep(0.1, 0.6, noise(p * 0.8 + 40.0));
	float drawn = max(wide, pixel);
	return (1.0 - smoothstep(drawn * 0.4, drawn, line)) * wide / drawn;
}

// Where the eye's ray meets the ground below a point, by heights in a picture this many metres wide.
// eye: to the eye, with y out of the ground. seam: how wide the joints at every `cell` metres are, or 0.
vec2 sunk(sampler2D heights, vec2 p, vec2 offset, float tile, vec3 eye, float away, float cell, vec2 dx, vec2 dy) {
	float fade = 1.0 - smoothstep(deep_within * 0.5, deep_within, away);
	if (fade <= 0.0) {
		return p;
	}
	float deep = stones_deep * (cell > 0.0 ? 2.0 : 1.0);
	vec2 shift = -eye.xz / max(eye.y, 0.12) * deep * fade / float(STEPS);
	float before = 0.0;
	float gap = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float low = (1.0 - textureGrad(heights, p / tile + offset, dx / tile, dy / tile).r) * stones_deep / deep;
		if (cell > 0.0) {
			vec2 off = abs(fract(p / cell + 0.5) - 0.5) * cell;
			low = max(low, 1.0 - smoothstep(0.018, 0.034, min(off.x, off.y)));
		}
		gap = low * float(STEPS) - float(i);
		if (gap <= 0.0) {
			break;
		}
		before = gap;
		p += shift;
	}
	return p + shift * gap / max(before - gap, 0.001) * step(gap, 0.0);
}

// Asphalt's colour at a point; a second, turned and larger copy hides that the texture repeats.
vec3 asphalt(vec2 p, vec2 dx, vec2 dy) {
	vec3 mean = textureLod(asphalt_color, vec2(0.5), 16.0).rgb;
	vec3 wide = texture(asphalt_color, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / asphalt_tile * 0.23).rgb / mean;
	return asphalt_tint * textureGrad(asphalt_color, p / asphalt_tile, dx / asphalt_tile, dy / asphalt_tile).rgb / mean * mix(vec3(1.0), wide, 0.6);
}
