shader_type spatial;
// The airbase's pavement: paved asphalt lanes, concrete slabs on the apron, rubber where jets touch down, worn paint and
// snow blown in from the edges. Everything is placed by the metres of Airbase's own frame, so paint lies on the same
// surface that shows through where it has worn off. COLOR is the paint, and its alpha is 1 on paint and 0 on bare ground.

const int PIECES = 6;

uniform sampler2D asphalt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 asphalt_tint : source_color;
uniform vec3 concrete_tint : source_color;
uniform vec3 snow_tint : source_color;
// Lowest x and z, then highest x and z, of each piece in Airbase.PAVED. The runway is first and the apron third.
uniform vec4 pieces[PIECES];
// How far from the middle of the runway most jets touch down.
uniform float touchdown = 1130.0;
uniform float asphalt_tile = 3.0;
uniform float concrete_tile = 5.0;
uniform float lane = 7.5;
uniform float slab = 7.5;

varying vec2 place;

void vertex() {
	place = VERTEX.xz;
}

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

float cloudy(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.7 + 17.0) * 0.3 + noise(p * 6.1 + 5.0) * 0.15;
}

bool within(vec2 p, vec4 box) {
	return all(greaterThanEqual(p, box.xy)) && all(lessThanEqual(p, box.zw));
}

bool paved(vec2 p) {
	for (int i = 0; i < PIECES; i++) {
		if (within(p, pieces[i])) {
			return true;
		}
	}
	return false;
}

// Metres to the snow beside the pavement, up to 5. Where two pieces touch there is none.
float to_edge(vec2 p) {
	float nearest = 5.0;
	for (int i = 0; i < PIECES; i++) {
		if (!within(p, pieces[i] + vec4(-0.05, -0.05, 0.05, 0.05))) { // rounding puts some pixels just outside
			continue;
		}
		vec4 away = vec4(p - pieces[i].xy, pieces[i].zw - p);
		if (away.x < nearest && !paved(p - vec2(away.x + 0.1, 0.0))) { nearest = away.x; }
		if (away.y < nearest && !paved(p - vec2(0.0, away.y + 0.1))) { nearest = away.y; }
		if (away.z < nearest && !paved(p + vec2(away.z + 0.1, 0.0))) { nearest = away.z; }
		if (away.w < nearest && !paved(p + vec2(0.0, away.w + 0.1))) { nearest = away.w; }
	}
	return nearest;
}

// 1 on a line this many metres wide between cells. Fades instead of flickering once thinner than a pixel.
float joint(float along, float cell, float width) {
	float off = abs(fract(along / cell + 0.5) - 0.5) * cell;
	float pixel = fwidth(along);
	float drawn = max(width, pixel);
	return (1.0 - smoothstep(drawn * 0.5, drawn * 0.5 + pixel, off)) * width / drawn;
}

void fragment() {
	bool apron = within(place, pieces[2]);
	bool runway = within(place, pieces[0]);
	vec3 bump;
	vec3 ground;
	float rough;
	float seams;
	if (apron) {
		vec2 cell = floor(place / slab);
		float luck = hash(cell);
		vec2 uv = place / concrete_tile + vec2(luck, hash(cell + 31.0)); // no two slabs alike
		vec3 grain = texture(concrete_color, uv).rgb / textureLod(concrete_color, vec2(0.5), 16.0).rgb;
		ground = concrete_tint * mix(vec3(1.0), grain, 0.8) * mix(0.86, 1.1, luck);
		bump = texture(concrete_normal, uv).xyz;
		rough = texture(concrete_roughness, uv).r;
		seams = max(joint(place.x, slab, 0.07), joint(place.y, slab, 0.07));
		float oil = smoothstep(0.72, 0.9, cloudy(place * 0.21)) * 0.4;
		ground *= 1.0 - oil;
		rough -= oil * 0.4;
	} else {
		vec2 uv = place / asphalt_tile;
		vec3 mean = textureLod(asphalt_color, vec2(0.5), 16.0).rgb;
		// A second, turned and larger copy hides that the texture repeats.
		vec3 wide = texture(asphalt_color, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.23).rgb / mean;
		ground = asphalt_tint * texture(asphalt_color, uv).rgb / mean * mix(vec3(1.0), wide, 0.6);
		bump = texture(asphalt_normal, uv).xyz;
		rough = texture(asphalt_roughness, uv).r;
		// Laid in lanes along the runway, with some stretches renewed since.
		vec2 cell = vec2(floor(place.x / lane), 0.0);
		float shifted = place.y + hash(cell) * 90.0;
		cell.y = floor(shifted / 90.0);
		float luck = hash(cell + 7.0);
		ground *= mix(0.88, 1.12, luck) * (luck > 0.86 ? 0.72 : 1.0);
		seams = max(joint(place.x, lane, 0.06), joint(shifted, 90.0, 0.08)) * 0.8;
		// Cracks across it, sealed with tar.
		float wander = place.y + (noise(place * vec2(0.35, 0.02)) - 0.5) * 5.0 + (noise(place * 1.7) - 0.5) * 0.5;
		seams = max(seams, joint(wander, 34.0, 0.09) * step(0.45, hash(vec2(floor(wander / 34.0 + 0.5), floor(place.x / 15.0)))));
	}
	ground *= mix(0.8, 1.18, cloudy(place * 0.035));
	ground *= 1.0 - 0.65 * seams;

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
		worn = smoothstep(0.5, 0.78, cloudy(place * 1.3) * 0.6 + noise(place * 11.0) * 0.3 + seams * 0.4);
		vec3 paint = COLOR.rgb * mix(0.8, 1.0, cloudy(place * 0.4));
		ground = mix(ground, mix(paint, vec3(0.02), rubber * 0.75), 1.0 - worn * 0.75);
	}

	// Drifts from the edges, and thin veils that the wind drags across.
	float drift = cloudy(place * vec2(0.45, 0.13)) * 1.7 + noise(place * 2.3) * 0.4 - 0.35;
	float snow = 1.0 - smoothstep(0.0, 0.55, to_edge(place) - drift + 0.3);
	float veil = smoothstep(0.56, 0.86, cloudy(mat2(vec2(0.9, 0.44), vec2(-0.44, 0.9)) * place * vec2(0.035, 0.012) + 3.0));
	snow = max(snow, veil * 0.4 * smoothstep(0.25, 0.8, cloudy(place * vec2(1.3, 0.4))));
	snow *= 1.0 - rubber * 0.7;

	ALBEDO = mix(ground, snow_tint, snow);
	ROUGHNESS = clamp(mix(rough, 0.95, snow), 0.35, 1.0);
	SPECULAR = mix(0.4, 0.2, snow);
	vec2 slope = (bump.xy * 2.0 - 1.0) * (1.0 - snow) * (1.0 - 0.6 * rubber);
	// The texture's green points up the picture, which is -z here.
	vec3 facing = normalize(vec3(slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(facing, 0.0)).xyz);
}
