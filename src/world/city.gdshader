shader_type spatial;
render_mode skip_vertex_transform;
// The buildings of City. Each is a box of 1 m drawn out to its size, and CUSTOM0 puts the finer parts in real metres on it. Windows with
// depth, doors, boards and tiles are placed here by the metres of each wall, so that no two sizes of building look stretched.

#include "surfaces.gdshaderinc"

global uniform bool thermal_view;

// The numbers in city.gd.
const int HOUSE = 0;
const int BARN = 1;
const int BLOCK = 2;
const int HALL = 3;
const int WALL = 0;
const int ROOF = 1;
const int ROOF_EDGE = 2;
const int FLAT_ROOF = 3;
const int CHIMNEY = 4;
const int FAN = 5;
const float EAVES = 0.62;

const vec3 WHITE = vec3(0.50, 0.50, 0.47);
const vec3 PANE = vec3(0.022, 0.03, 0.037);

varying flat int part;
varying flat int kind;
varying flat float luck;
varying flat vec2 span; // metres along a wall, and up to its eaves
varying flat float front; // 1 on the long side with the door
varying vec2 at; // metres along a wall and up it, or along a roof and down it

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 turn = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	part = int(CUSTOM0.w + 0.5);
	kind = int(COLOR.a);
	luck = fract(COLOR.a) / 0.9;
	vec3 place = VERTEX * size + CUSTOM0.xyz;
	vec3 facing = NORMAL;
	vec3 along = abs(facing.y) > 0.7 ? vec3(1, 0, 0) : vec3(facing.z, 0, -facing.x);
	at = vec2(dot(place, along), place.y);
	span = vec2(abs(facing.z) > 0.5 ? size.x : size.z, kind >= BLOCK ? size.y : size.y * EAVES);
	front = step(0.5, facing.z);
	if (part == ROOF || part == ROOF_EDGE) {
		float slope = (1.0 - EAVES) * size.y / (size.z * 0.5);
		place.y = size.y - abs(place.z) * slope + CUSTOM0.y;
		if (abs(facing.y) > 0.7) {
			float side = sign(facing.z);
			facing = normalize(vec3(0.0, 1.0, side * slope)) * sign(facing.y);
			along = vec3(side, 0, 0);
			at = vec2(place.x * side, abs(place.z) * sqrt(1.0 + slope * slope));
		}
	} else if (part == FLAT_ROOF || part == FAN) {
		at = place.xz;
		if (part == FAN && min(size.x, size.z) < 9.0) {
			place = vec3(0.0); // no room for it
		}
	} else if (part == CHIMNEY && (kind == BARN || luck < 0.2)) {
		place = vec3(0.0);
	}
	if (part == WALL) {
		at.x += span.x * 0.5;
	}
	VERTEX = (VIEW_MATRIX * vec4(turn * place + MODEL_MATRIX[3].xyz, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * (turn * facing);
	TANGENT = mat3(VIEW_MATRIX) * (turn * along);
	BINORMAL = cross(NORMAL, TANGENT);
}

float chance(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031 + luck);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Metres to the edge of a rectangle around the origin, below 0 inside.
float box(vec2 p, vec2 half_size) {
	vec2 off = abs(p) - half_size;
	return max(off.x, off.y);
}

// The share of a pixel that lies inside an edge.
float inside(float away, float pixel) {
	return clamp(0.5 - away / max(pixel, 0.002), 0.0, 1.0);
}

void fragment() {
	vec3 look = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
	float away = length(VERTEX);
	vec2 wide = fwidth(at);
	float pixel = max(wide.x, wide.y);
	vec3 paint = COLOR.rgb;
	int layer = BOARDS;
	float glass = 0.0; // the share of the pixel that is a pane
	float trim = 0.0; // and that is a frame
	vec3 pane = PANE;
	vec3 frame = WHITE;
	float shade = 1.0;
	float glow = 0.0;
	if (part == WALL) {
		layer = kind == HOUSE ? (luck > 0.35 ? BOARDS : UPRIGHT_BOARDS) : kind == BARN ? UPRIGHT_BOARDS : kind == HALL ? CLADDING : luck > 0.5 ? PLASTER : CONCRETE;
		// The wall is cut into cells with an opening in each: how wide a cell is, and the opening's half size and the height of its middle.
		float cell = kind == HOUSE ? 3.1 : kind == BARN ? 5.0 : kind == BLOCK ? 3.4 : 7.5;
		float storeys = kind == BARN || kind == HALL ? 1.0 : max(floor(span.y / (kind == BLOCK ? 3.1 : 2.6)), 1.0);
		float high = span.y / storeys;
		float count = max(floor(span.x / cell), 1.0);
		cell = span.x / count;
		vec2 number = vec2(floor(at.x / cell), clamp(floor(at.y / high), 0.0, storeys - 1.0));
		vec2 p = vec2(at.x - (number.x + 0.5) * cell, at.y - number.y * high);
		float dice = chance(number + front * 7.0 + span.x);
		vec2 hole = kind == BLOCK ? vec2(cell * 0.33, 0.75) : vec2(0.62 + 0.2 * step(0.7, dice), 0.62);
		float middle = high * 0.56;
		float there = step(kind == HOUSE ? 0.22 : 0.05, dice) * step(hole.x * 2.0 + 0.5, cell);
		bool door = false;
		if (kind == HOUSE && front > 0.5 && number.y == 0.0 && number.x == floor(luck * count * 0.999)) {
			hole = vec2(0.5, 1.05);
			middle = 1.25;
			there = 1.0;
			door = true;
		} else if (kind == BARN) {
			door = number.x == floor(count * 0.5) && (front > 0.5 || span.x < 9.0);
			hole = door ? vec2(min(1.35, span.x * 0.35), min(1.3, span.y * 0.4)) : vec2(0.4, 0.3);
			middle = door ? hole.y + 0.1 : span.y * 0.6;
			there = door ? 1.0 : step(0.55, dice);
		} else if (kind == HALL) {
			door = front > 0.5 && mod(number.x + floor(luck * 3.0), 3.0) < 1.0;
			hole = door ? vec2(1.9, min(2.1, span.y * 0.36)) : vec2(cell * 0.5, 0.45);
			middle = door ? hole.y + 0.05 : span.y - 1.3;
			there = 1.0;
		}
		if (at.y > span.y) { // the gable, with a window under the ridge
			p = vec2(at.x - span.x * 0.5, at.y - span.y);
			hole = vec2(0.5, 0.5);
			middle = 0.75;
			there = step(7.0, span.x) * float(kind == HOUSE);
			door = false;
		}
		p.y -= middle;
		float rim = box(p, hole);
		float border = kind == HALL && !door ? 0.03 : 0.13;
		float hollow = inside(rim, pixel) * there;
		trim = inside(rim - border, pixel) * there - hollow;
		// What lies back in the opening is seen past its edge.
		float deep = door ? 0.06 : 0.13;
		vec2 back = p - look.xy / max(look.z, 0.2) * deep * (1.0 - smoothstep(0.03, 0.12, pixel));
		float seen = inside(box(back, hole), pixel);
		float post = inside(abs(back.x) - 0.035, pixel);
		if (door) {
			float boards = kind == HOUSE ? 0.0 : inside(abs(fract(back.x * 2.0) - 0.5) - 0.46, pixel);
			pane = kind == HOUSE ? (luck > 0.5 ? vec3(0.10, 0.025, 0.02) : vec3(0.03, 0.05, 0.07)) : paint * 0.7;
			pane *= mix(1.0, 0.6, 1.0 - boards * float(kind != HOUSE));
			trim += hollow * (1.0 - seen);
			shade = mix(1.0, 0.45, hollow * (1.0 - seen));
			trim += hollow * seen;
			frame = mix(WHITE, pane, hollow * seen);
			if (kind == HOUSE) {
				float light = inside(box(back - vec2(0.0, 0.45), vec2(0.28, 0.3)), pixel) * hollow;
				glass = light;
				trim -= light;
				pane = PANE;
			}
		} else {
			glass = hollow * seen * (1.0 - post);
			trim += hollow * seen * post;
			trim += hollow * (1.0 - seen); // the side of the opening, which lies in shade
			shade = mix(1.0, 0.45, hollow * (1.0 - seen));
			// Curtains and lamps in some rooms.
			float room = chance(number * 3.1 + 5.0 + front);
			float curtain = step(0.6, room) * step(hole.x * mix(0.35, 0.7, room), abs(back.x)) + step(0.9, room) * step(0.0, back.y);
			pane = mix(PANE, vec3(0.16, 0.155, 0.14), clamp(curtain, 0.0, 1.0) * 0.8);
			glow = step(0.93, chance(number + 11.0)) * glass;
		}
		if (kind <= BARN) { // white boards at the corners and under the eaves
			float corner = min(at.x, span.x - at.x);
			trim = max(trim, inside(corner - 0.13, pixel) * (1.0 - glass) * float(at.y < span.y));
		}
		if (at.y < 0.45 && glass + trim < 0.5) {
			layer = CONCRETE;
			paint = vec3(0.21, 0.21, 0.2);
		}
	} else if (part == ROOF) {
		layer = kind == BARN && luck > 0.5 ? CLADDING : TILES;
		paint = luck < 0.45 ? vec3(0.045, 0.047, 0.05) : luck < 0.7 ? vec3(0.17, 0.062, 0.038) : luck < 0.85 ? vec3(0.085, 0.06, 0.048) : vec3(0.10, 0.105, 0.11);
	} else if (part == ROOF_EDGE) {
		trim = 1.0;
	} else if (part == FLAT_ROOF) {
		layer = FELT;
		paint = mix(vec3(0.05, 0.05, 0.052), vec3(0.13, 0.13, 0.125), luck);
	} else if (part == CHIMNEY) {
		layer = PLASTER;
		paint = luck < 0.6 ? vec3(0.16, 0.06, 0.04) : vec3(0.2, 0.2, 0.19);
	} else {
		layer = STEEL;
		paint = part == FAN ? vec3(0.27, 0.28, 0.285) : vec3(0.07, 0.075, 0.08);
	}

	vec2 down = part == WALL || part > FLAT_ROOF ? vec2(at.x, -at.y) : at;
	Surface found = surface_at(layer, down + luck * 17.0, look, away);
	vec4 broad = texture(wear, at / 27.0 + luck * 3.0);
	float streak = smoothstep(0.5, 0.95, texture(wear, vec2(at.x / 6.0, at.y / 25.0) + luck).b);
	vec3 colour = paint * found.colour * mix(0.78, 1.12, broad.r);
	float rough = found.rough;
	if (part == WALL) {
		float washed = streak * exp(-max(span.y - at.y, 0.0) / 2.0) * 0.4 + smoothstep(1.4, 0.0, at.y) * 0.35 * broad.g;
		colour = mix(colour, colour * 0.35 + vec3(0.012, 0.014, 0.008), washed);
	} else if (part == ROOF || part == FLAT_ROOF) {
		colour = mix(colour, vec3(0.045, 0.055, 0.022), smoothstep(0.72, 0.95, broad.r) * 0.55); // moss
	}
	float flat_share = clamp(trim + glass, 0.0, 1.0);
	colour = mix(colour, frame * mix(0.85, 1.05, broad.g), clamp(trim, 0.0, 1.0));
	colour = mix(colour, pane, glass) * shade;
	rough = mix(rough, mix(0.55, 0.07, glass), flat_share);
	found.bump.xy *= 1.0 - flat_share;
	// The targeting pod's picture takes orange for fire, so it sees no colour in red and yellow walls.
	ALBEDO = thermal_view ? vec3(dot(colour, vec3(0.3, 0.6, 0.1))) : colour;
	EMISSION = thermal_view ? vec3(0.0) : vec3(1.0, 0.62, 0.3) * glow * 0.35;
	ROUGHNESS = clamp(rough, 0.07, 1.0);
	SPECULAR = mix(0.4, 0.8, glass);
	AO = mix(found.sky, 1.0, flat_share);
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = normalize(TANGENT * found.bump.x + BINORMAL * found.bump.y + NORMAL * found.bump.z);
}
