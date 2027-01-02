shader_type spatial;
render_mode skip_vertex_transform;
// A Norwegian main road: worn asphalt with ruts, patches and cracks, a yellow middle line, white edges and gravel shoulders.
// UV is metres across from the middle and along.

#include "pavement.gdshaderinc"

// Shown this much nearer than it is, so that the coarser ground far away does not cut through it. As in river.gdshader.
const float NEARER = 0.0015;
// Half the width of the asphalt, in Road too.
const float EDGE = 3.5;

void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * (1.0 - NEARER);
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	TANGENT = normalize(MODELVIEW_NORMAL_MATRIX * TANGENT);
	BINORMAL = cross(NORMAL, TANGENT);
}

void fragment() {
	vec2 place = UV;
	vec2 dx = dFdx(place);
	vec2 dy = dFdy(place);
	vec2 pixel = abs(dx) + abs(dy);
	float away = length(VERTEX);
	vec4 clouds = texture(wear, place / 47.0);
	vec4 fine = texture(wear, place / 5.3);
	float beside = abs(place.x);
	// Gravel thins out into the grass.
	if (beside > EDGE + 0.45 + 0.9 * fine.r) {
		discard;
	}
	vec3 eye = vec3(dot(VIEW, TANGENT), dot(VIEW, NORMAL), dot(VIEW, BINORMAL));
	vec2 at = sunk(asphalt_height, place, vec2(0.0), asphalt_tile, eye, away, 0.0, dx, dy);
	vec3 ground = asphalt(at, dx, dy);
	vec2 uv = at / asphalt_tile;
	vec3 bump = textureGrad(asphalt_normal, uv, dx / asphalt_tile, dy / asphalt_tile).xyz;
	float rough = textureGrad(asphalt_roughness, uv, dx / asphalt_tile, dy / asphalt_tile).r;
	float high = textureGrad(asphalt_height, uv, dx / asphalt_tile, dy / asphalt_tile).r;

	// Each stretch was laid in its own year, and some holes were filled since.
	float stretch = floor(place.y / 210.0);
	ground *= mix(0.8, 1.25, hash(vec2(stretch, 3.0)));
	vec2 cell = vec2(step(0.0, place.x), floor(place.y / 17.0));
	vec2 within_cell = vec2(beside - 1.7, (fract(place.y / 17.0) - 0.5) * 17.0);
	vec2 reach = vec2(0.5 + hash(cell), 1.0 + 4.0 * hash(cell + 3.0));
	float patched = step(0.8, hash(cell + 8.0)) * step(abs(within_cell.x), reach.x) * step(abs(within_cell.y), reach.y);
	ground *= 1.0 - 0.35 * patched;
	float torn = cracks(at, 7.0, max(pixel.x, pixel.y)) * (1.0 - patched);
	// Studded tyres wear two ruts in each lane, which shine and hold the damp.
	float ruts = exp(-pow((beside - 0.95) / 0.28, 2.0)) + exp(-pow((beside - 2.45) / 0.28, 2.0));
	ground *= 1.0 - 0.2 * ruts * mix(0.5, 1.0, clouds.r);
	rough -= 0.12 * ruts;
	ground *= mix(0.86, 1.14, clouds.r);
	float middle = joint(place.x, 40.0, 0.05, pixel.x);
	ground *= 1.0 - 0.6 * max(torn, middle * 0.7);

	float dash = joint(place.y, 12.0, 9.0, pixel.y); // a warning line, as on narrow and winding roads
	float yellow = joint(place.x, 40.0, 0.12, pixel.x) * dash;
	float white = joint(beside - 3.2, 40.0, 0.12, pixel.x);
	float worn = smoothstep(0.6, 0.85, fine.r * 0.45 + high * 0.4 + clouds.g * 0.2);
	ground = mix(ground, vec3(0.50, 0.31, 0.04), yellow * (1.0 - worn * 0.8));
	ground = mix(ground, vec3(0.55), white * (1.0 - worn * 0.8));

	// The asphalt ends in a broken edge, and gravel takes over.
	float gravel = smoothstep(-0.05, 0.05, beside - EDGE + 0.16 * (fine.g - 0.4) + 0.1 * (fine.r - 0.5));
	vec3 stones = vec3(0.17, 0.155, 0.135) * mix(0.45, 1.5, high) * mix(0.75, 1.1, clouds.g);
	stones = mix(stones, vec3(0.05, 0.06, 0.025), smoothstep(0.35, 1.1, beside - EDGE + fine.b * 0.4));
	ground = mix(ground, stones, gravel);
	rough = mix(rough, 0.95, gravel);

	ALBEDO = ground;
	ROUGHNESS = clamp(rough, 0.35, 1.0);
	SPECULAR = 0.4;
	vec2 slope = bump.xy * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + TANGENT * slope.x - BINORMAL * slope.y);
	AO = 1.0 - 0.5 * torn;
	AO_LIGHT_AFFECT = 0.5;
}
