shader_type spatial;
// The airbase's pavement: paved asphalt lanes, concrete slabs on the apron, rubber where jets touch down, and worn
// paint. Everything is placed by the metres of Airbase's own frame, so paint lies on the same
// surface that shows through where it has worn off. COLOR is the paint, and its alpha is 1 on paint and 0 on bare ground.

#include "pavement.gdshaderinc"

const int PIECES = 6;

uniform sampler2D concrete_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_height : filter_linear_mipmap, repeat_enable;
uniform vec3 concrete_tint : source_color;
// Lowest x and z, then highest x and z, of each piece in Airbase.PAVED. The runway is first and the apron third.
uniform vec4 pieces[PIECES];
// How far from the middle of the runway most jets touch down.
uniform float touchdown = 1130.0;
uniform float concrete_tile = 5.0;
uniform float lane = 7.5;
uniform float slab = 7.5;

varying vec2 place;

void vertex() {
	place = VERTEX.xz;
}

bool within(vec2 p, vec4 box) {
	return all(greaterThanEqual(p, box.xy)) && all(lessThanEqual(p, box.zw));
}

void fragment() {
	bool apron = within(place, pieces[2]);
	bool runway = within(place, pieces[0]);
	vec2 dx = dFdx(place);
	vec2 dy = dFdy(place);
	vec2 pixel = abs(dx) + abs(dy);
	float speck = max(pixel.x, pixel.y);
	float away = length(VERTEX);
	vec3 eye = VIEW * mat3(VIEW_MATRIX * MODEL_MATRIX); // the same as from the inverse, for a frame that is only turned
	vec4 clouds = texture(wear, place / 47.0);
	vec4 broad = texture(wear, place.yx / 210.0);
	vec4 fine = texture(wear, place / 6.3);
	vec2 at;
	vec3 bump;
	vec3 ground;
	float rough;
	float seams;
	float torn;
	if (apron) {
		vec2 cell = floor(place / slab);
		float luck = hash(cell);
		vec2 offset = vec2(luck, hash(cell + 31.0)); // no two slabs alike
		at = sunk(concrete_height, place, offset, concrete_tile, eye, away, slab, dx, dy);
		vec2 uv = at / concrete_tile + offset;
		vec3 grain = textureGrad(concrete_color, uv, dx / concrete_tile, dy / concrete_tile).rgb / textureLod(concrete_color, vec2(0.5), 16.0).rgb;
		grain = mix(grain, vec3(dot(grain, vec3(0.3, 0.6, 0.1))), 0.7); // the picture's stones are purple
		ground = concrete_tint * mix(vec3(1.0), grain, 0.8) * mix(0.84, 1.1, luck);
		ground *= luck > 0.93 ? vec3(1.16, 1.14, 1.1) : vec3(1.0); // cast again not long ago
		bump = textureGrad(concrete_normal, uv, dx / concrete_tile, dy / concrete_tile).xyz;
		rough = textureGrad(concrete_roughness, uv, dx / concrete_tile, dy / concrete_tile).r;
		seams = max(joint(at.x, slab, 0.05, pixel.x), joint(at.y, slab, 0.05, pixel.y));
		torn = cracks(at, slab, speck);
		// Corners and edges of slabs get chipped, and dirt gathers along them.
		vec2 off = abs(fract(at / slab + 0.5) - 0.5) * slab;
		float side = min(off.x, off.y);
		float chipped = smoothstep(0.8, 0.9, fine.g + 0.25 * exp(-side / 0.05) - 0.1) * exp(-side / 0.12);
		ground = mix(ground, concrete_tint * 0.55, chipped * 0.8);
		ground *= 1.0 - 0.3 * exp(-side / 0.22) * clouds.r;
		float oil = smoothstep(0.78, 0.97, texture(wear, place / 17.0 + 0.3).r);
		ground *= 1.0 - oil * vec3(0.42, 0.45, 0.5);
		rough -= oil * 0.35;
	} else {
		at = sunk(asphalt_height, place, vec2(0.0), asphalt_tile, eye, away, 0.0, dx, dy);
		ground = asphalt(at, dx, dy);
		vec2 uv = at / asphalt_tile;
		bump = textureGrad(asphalt_normal, uv, dx / asphalt_tile, dy / asphalt_tile).xyz;
		rough = textureGrad(asphalt_roughness, uv, dx / asphalt_tile, dy / asphalt_tile).r;
		// Laid in lanes along the runway, with some stretches renewed since.
		vec2 cell = vec2(floor(place.x / lane), 0.0);
		float shifted = place.y + hash(cell) * 90.0;
		cell.y = floor(shifted / 90.0);
		float luck = hash(cell + 7.0);
		ground *= mix(0.88, 1.12, luck) * (luck > 0.86 ? 0.72 : 1.0);
		seams = max(joint(at.x, lane, 0.05, pixel.x), joint(shifted, 90.0, 0.08, pixel.y)) * 0.8;
		// Cracks across it, sealed with tar.
		float wander = place.y + (noise(place * vec2(0.35, 0.02)) - 0.5) * 5.0 + (noise(place * 1.7) - 0.5) * 0.5;
		seams = max(seams, joint(wander, 34.0, 0.09, pixel.y) * step(0.45, hash(vec2(floor(wander / 34.0 + 0.5), floor(place.x / 15.0)))));
		torn = runway ? 0.0 : cracks(at, 11.0, speck);
		if (within(place, pieces[1])) { // wheels follow the taxiway's line
			float beside = abs(place.x - (pieces[1].x + pieces[1].z) * 0.5);
			ground *= 1.0 - 0.3 * (exp(-pow((beside - 1.3) / 0.45, 2.0)) + 0.6 * exp(-pow(beside / 0.3, 2.0))) * mix(0.5, 1.0, clouds.b);
		}
	}
	ground *= mix(0.84, 1.15, clouds.r) * mix(0.88, 1.1, broad.r);
	// Grass and moss take hold in the joints, and soil creeps in from the sides.
	vec3 moss = vec3(0.035, 0.045, 0.018);
	ground = mix(ground, mix(vec3(0.012), moss, smoothstep(0.4, 0.75, clouds.r)), max(seams * 0.75, torn * 0.85));
	rough = mix(rough, 0.95, torn);

	float worn = 0.0;
	float rubber = 0.0;
	if (runway) {
		float streaks = noise(place * vec2(3.1, 0.025)) * 0.6 + noise(place * vec2(9.0, 0.06) + 40.0) * 0.4;
		float here = exp(-pow((abs(place.y) - touchdown) / 230.0, 2.0));
		rubber = clamp(here * exp(-pow(place.x / 6.5, 2.0)) * mix(0.5, 1.5, streaks), 0.0, 0.88);
		rubber = max(rubber, 0.3 * exp(-pow(place.x / 5.0, 2.0)) * streaks); // the rest of the roll
		ground = mix(ground, vec3(0.012), rubber);
		rough = mix(rough, 0.62, rubber);
	}
	if (COLOR.a > 0.5) {
		// Paint stays longest in the hollows between the stones.
		float high = apron ? 0.5 : textureGrad(asphalt_height, at / asphalt_tile, dx / asphalt_tile, dy / asphalt_tile).r;
		worn = smoothstep(0.62, 0.86, clouds.g * 0.25 + fine.r * 0.35 + high * 0.35 + seams * 0.4 + torn * 0.4);
		vec3 paint = COLOR.rgb * mix(0.72, 1.0, fine.r) * mix(0.85, 1.0, clouds.b);
		ground = mix(ground, mix(paint, vec3(0.02), rubber * 0.75), 1.0 - worn * 0.85);
		rough = mix(rough, 0.6, 0.5 * (1.0 - worn));
	}
	// Some of it is still damp from the last rain.
	float damp = smoothstep(0.62, 0.9, texture(wear, place / 71.0 + 0.5).r) * 0.5 * (1.0 - rubber);
	ground *= 1.0 - damp * 0.35;
	rough = mix(rough, 0.42, damp);

	ALBEDO = ground;
	ROUGHNESS = clamp(rough, 0.35, 1.0);
	SPECULAR = 0.4;
	vec2 slope = (bump.xy * 2.0 - 1.0) * (1.0 - 0.6 * rubber);
	// The texture's green points up the picture, which is -z here.
	vec3 facing = normalize(vec3(slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz);
	AO = 1.0 - 0.6 * max(seams, torn);
	AO_LIGHT_AFFECT = 0.5;
}
