shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// From PelvisBass' Godot-Experiments, MIT, changed: see CREDITS.md.
// A tree in the distance: a quad facing the camera that shows it from the three nearest of the baked pictures.
// Its depth is the quad's, so that hidden trees are rejected before shading.

#include "tree_views.gdshaderinc"

global uniform bool thermal_view;

uniform sampler2D albedo_alpha_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_depth_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D surface_tex : filter_linear_mipmap, repeat_disable;

uniform vec3 bounding_center = vec3(0.0, 4.0, 0.0);
uniform float bounding_radius = 5.0;
uniform float alpha_cutoff = 0.4; // this and the 0.12 below make the crowns as wide as the meshes'
// Beyond this distance there is no shadow map; the crown is shaded from its baked depth instead.
uniform float shadow_map_range = 2500.0;

// Metres from the viewer between which the picture takes over from the mesh.
uniform vec2 fade = vec2(200.0, 260.0);
uniform vec3 viewer;

// Three views are blended up to here. Beyond, a tree is too small for the jump from one to the next to show.
const float BLEND_RANGE = 1000.0;

varying vec2 v_quad_uv;
varying vec3 v_quad_pos;      // point on the quad, tree space, bounding radius = 1
varying vec3 v_cam_pos;       // camera, same space
varying vec3 v_view_dir;
varying float v_cam_dist;
varying float v_radius;
varying vec3 v_center;
varying vec3 v_axis_x;
varying vec3 v_axis_y;
varying vec3 v_axis_z;
varying float v_visible;
// Handed from fragment() to light()
varying vec2 v_lit_cell;
varying vec2 v_lit_uv;
varying float v_lit_depth;
varying float v_lit_leaf;

void vertex() {
	float scale = length(MODEL_MATRIX[1].xyz);
	v_axis_x = normalize(MODEL_MATRIX[0].xyz);
	v_axis_y = MODEL_MATRIX[1].xyz / scale;
	v_axis_z = normalize(MODEL_MATRIX[2].xyz);
	mat3 to_tree = transpose(mat3(v_axis_x, v_axis_y, v_axis_z));

	v_radius = bounding_radius * scale;
	v_center = (MODEL_MATRIX * vec4(bounding_center, 1.0)).xyz;
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - v_center;
	v_cam_dist = length(to_cam);
	v_cam_pos = to_tree * to_cam / v_radius;
	v_view_dir = normalize(v_cam_pos);

	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(INV_VIEW_MATRIX[1].xyz);
	// Perspective makes a sphere look larger than its radius up close
	v_quad_uv = VERTEX.xy * mix(1.26, 1.02, smoothstep(10.0, 40.0, v_cam_dist));

	v_visible = picture_share(MODEL_MATRIX[3].xyz, viewer, fade);
	if (v_visible <= 0.005) {
		VERTEX = vec3(0.0);
		v_quad_pos = vec3(0.0);
	} else {
		vec3 offset = (right * v_quad_uv.x + up * v_quad_uv.y) * v_radius;
		v_quad_pos = to_tree * offset / v_radius;
		VERTEX = to_tree * (v_center + offset - MODEL_MATRIX[3].xyz) / scale;
	}
	NORMAL = v_view_dir;
}

struct View {
	vec4 albedo;
	vec4 normal_depth;
	vec3 orm;
	vec2 uv;
	vec3 hit;   // surface point, tree space, bounding radius = 1
};

// p is where the ray meets the upright plane through the trunk. Every view shows the trunk there, so the tree stands
// straight and equally tall in all of them.
View sample_view(vec2 cell, vec3 ray, vec3 p) {
	vec3 dir = hemi_octa_decode(cell / (GRID - 1.0));
	vec3 right;
	vec3 up;
	compute_frame_basis(dir, right, up);
	float along = max(dot(ray, dir), 0.25);
	vec2 uv = vec2(dot(p, right), -dot(p, up)) * 0.5 + 0.5;
	const float PAD = 0.006;

	View v;
	v.uv = clamp(uv, vec2(PAD), vec2(1.0 - PAD));
	vec2 atlas = (cell + v.uv) / GRID;
	v.albedo = texture(albedo_alpha_tex, atlas, -1.0); // as crisp as the mesh
	v.normal_depth = texture(normal_depth_tex, atlas);
	v.orm = texture(surface_tex, atlas).rgb;
	if (any(lessThan(uv, vec2(0.004))) || any(greaterThan(uv, vec2(0.996)))) {
		v.albedo.a = 0.0;
	}
	v.hit = p + ray * ((1.0 - 2.0 * v.normal_depth.a - dot(p, dir)) / along);
	return v;
}

void fragment() {
	if (v_visible < 0.995 && ign_dither(FRAGCOORD.xy) >= v_visible) {
		discard;
	}

	vec2 grid_pos = hemi_octa_encode(normalize(v_view_dir)) * (GRID - 1.0);
	vec3 ray = normalize(v_cam_pos - v_quad_pos);
	// From straight above there is no such plane, so it tilts towards the viewer
	vec3 facing = normalize(mix(vec3(ray.x, 0.0, ray.z), ray, smoothstep(0.7, 0.95, ray.y)));
	vec3 p = v_quad_pos - ray * (dot(v_quad_pos, facing) / dot(ray, facing));
	vec2 c0, c1, c2;
	float w0, w1, w2;
	compute_octa_barycentric(grid_pos, c0, c1, c2, w0, w1, w2);

	// Averaging alpha in mipmaps makes sparse crowns vanish; this keeps their coverage about constant.
	vec2 texels = v_quad_uv * 0.5 * vec2(textureSize(albedo_alpha_tex, 0)) / GRID;
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)))));
	float keep = 1.0 + mip * 0.12;

	View v;
	vec3 normal_tree;
	if (v_cam_dist > BLEND_RANGE) {
		v_lit_cell = round(grid_pos);
		v = sample_view(v_lit_cell, ray, p);
		v.albedo.a *= keep;
		normal_tree = v.normal_depth.rgb * 2.0 - 1.0;
	} else {
		View a = sample_view(c0, ray, p);
		View b = sample_view(c1, ray, p);
		View c = sample_view(c2, ray, p);
		// A clearly dominant view keeps its own outline, otherwise thin parts fade in the average
		vec3 own = vec3(a.albedo.a, b.albedo.a, c.albedo.a) * smoothstep(vec3(0.42), vec3(0.78), vec3(w0, w1, w2));
		float alpha = max(a.albedo.a * w0 + b.albedo.a * w1 + c.albedo.a * w2, max(own.x, max(own.y, own.z)) * 0.85) * keep;

		vec3 w = vec3(w0 * a.albedo.a, w1 * b.albedo.a, w2 * c.albedo.a);
		w /= max(w.x + w.y + w.z, 1e-4);
		v.albedo = vec4(a.albedo.rgb * w.x + b.albedo.rgb * w.y + c.albedo.rgb * w.z, alpha);
		v.normal_depth = a.normal_depth * w.x + b.normal_depth * w.y + c.normal_depth * w.z;
		v.orm = a.orm * w.x + b.orm * w.y + c.orm * w.z;
		v.hit = a.hit * w.x + b.hit * w.y + c.hit * w.z;
		normal_tree = v.normal_depth.rgb * 2.0 - 1.0;
		// Shade from the heaviest view
		bool first = w0 >= w1 && w0 >= w2;
		bool second = !first && w1 >= w2;
		v_lit_cell = first ? c0 : (second ? c1 : c2);
		v.uv = first ? a.uv : (second ? b.uv : c.uv);
		v.normal_depth.a = first ? a.normal_depth.a : (second ? b.normal_depth.a : c.normal_depth.a);
	}
	if (v.albedo.a < alpha_cutoff) {
		discard;
	}
	v_lit_uv = v.uv;
	v_lit_depth = v.normal_depth.a;
	v_lit_leaf = v.orm.b;

	mat3 to_world = mat3(v_axis_x, v_axis_y, v_axis_z);
	vec3 n_world = normalize(to_world * normal_tree);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	vec4 hit_view = VIEW_MATRIX * vec4(v_center + to_world * v.hit * v_radius, 1.0);
	// Shadows are looked up where the bark or leaf really is, not on the flat quad
	LIGHT_VERTEX = hit_view.xyz;

	v.albedo.rgb = pow(v.albedo.rgb, vec3(1.2)); // the mesh loses some snow with distance, so be as dark
	ALBEDO = thermal_view ? cold(v.albedo.rgb) : v.albedo.rgb;
	AO = v.orm.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = clamp(v.orm.g, 0.35, 0.96);
	SPECULAR = 0.2;
}

// Shadow of the crown on itself: two steps from the baked surface towards the light.
float shade_from_depth(vec3 light_world) {
	vec3 dir = hemi_octa_decode(v_lit_cell / (GRID - 1.0));
	vec3 right;
	vec3 up;
	compute_frame_basis(dir, right, up);
	vec3 light = vec3(dot(light_world, v_axis_x), dot(light_world, v_axis_y), dot(light_world, v_axis_z));
	vec3 march = vec3(dot(light, right), -dot(light, up), -dot(light, dir)) * 0.5;

	float shade = 0.0;
	for (int i = 0; i < 2; i++) {
		vec3 p = vec3(v_lit_uv, v_lit_depth) + march * (i == 0 ? 0.06 : 0.16);
		if (all(greaterThan(p.xy, vec2(0.01))) && all(lessThan(p.xy, vec2(0.99)))) {
			vec2 atlas = (v_lit_cell + p.xy) / GRID;
			float solid = smoothstep(0.22, 0.60, textureLod(albedo_alpha_tex, atlas, 1.0).a);
			shade += 0.5 * solid * smoothstep(0.02, 0.08, p.z - textureLod(normal_depth_tex, atlas, 1.0).a);
		}
	}
	return 1.0 - 0.8 * shade;
}

void light() {
	float lit = ATTENUATION;
	float beyond = smoothstep(shadow_map_range * 0.8, shadow_map_range, v_cam_dist);
	if (beyond > 0.0 && LIGHT_IS_DIRECTIONAL) {
		float shade = 0.7; // average of a crown, for trees too small to resolve it
		if (v_cam_dist < 190.0) {
			vec3 light_world = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
			shade = mix(shade_from_depth(light_world), shade, smoothstep(150.0, 190.0, v_cam_dist));
		}
		lit *= mix(1.0, shade, beyond);
	}
	float facing_sun = clamp(dot(-LIGHT, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += foliage_diffuse(dot(NORMAL, LIGHT), facing_sun, v_lit_leaf) * lit * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += vec3(foliage_specular(NORMAL, LIGHT, VIEW)) * lit * LIGHT_COLOR / PI;
}
