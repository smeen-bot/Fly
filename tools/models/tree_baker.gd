extends RefCounted
## Takes the pictures of a tree from every side that TreePicture holds. Needs the Forward+ renderer.
## From PelvisBass' Godot-Experiments, MIT, changed: see src/world/trees/CREDITS.md.

const CELL := 192
const EXT_MIN_ELEV_RAD: float = -0.18 # about 10 degrees below the horizon


## Decodes extended-hemisphere octahedral UV in [0, 1]^2 into unit local direction (-10.3 deg .. +90 deg).
## Same as hemi_octa_decode() in tree_views.gdshaderinc.
static func hemi_octa_decode(oct_uv: Vector2) -> Vector3:
	var e: Vector2 = oct_uv * 2.0 - Vector2.ONE
	var tx: float = (e.x + e.y) * 0.5
	var ty: float = (e.x - e.y) * 0.5
	var y_oct: float = maxf(1.0 - absf(tx) - absf(ty), 0.0)
	var hemi: Vector3 = Vector3(tx, y_oct, ty).normalized()
	var elev: float = asin(clampf(hemi.y, 0.0, 1.0))
	var ext_elev: float = lerpf(EXT_MIN_ELEV_RAD, PI * 0.5, elev / (PI * 0.5))
	var horiz := Vector2(hemi.x, hemi.z)
	if horiz.length_squared() > 1e-10:
		horiz = horiz.normalized()
	else:
		horiz = Vector2(1.0, 0.0)
	var ce: float = cos(ext_elev)
	return Vector3(horiz.x * ce, sin(ext_elev), horiz.y * ce).normalized()


## Builds the exact right-handed Camera3D basis looking from `dir` toward origin.
## Same as compute_frame_basis() in tree_views.gdshaderinc.
static func frame_basis(dir: Vector3) -> Basis:
	var d: Vector3 = dir.normalized()
	var up_ref: Vector3 = Vector3(0.0, 0.0, 1.0) if absf(d.y) > 0.999 else Vector3(0.0, 1.0, 0.0)
	var right: Vector3 = up_ref.cross(d).normalized()
	var up: Vector3 = d.cross(right).normalized()
	return Basis(right, up, d)


## Colour, texture, roughness and leaf flag of a tree material. Leaves are materials with transparency
## or with a telling name.
static func read_material(material: Material) -> Dictionary:
	var result: Dictionary = {"tint": Color.WHITE, "texture": null, "roughness": 0.75, "is_leaf": false}
	var base: BaseMaterial3D = material as BaseMaterial3D
	if base == null:
		return result
	result["tint"] = base.albedo_color
	result["texture"] = base.albedo_texture
	result["roughness"] = base.roughness
	var is_leaf: bool = base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	for word: String in ["leaf", "leaves", "twig", "needle", "foliage"]:
		is_leaf = is_leaf or base.resource_name.to_lower().contains(word)
	result["is_leaf"] = is_leaf
	return result


## Renders all views in a separate viewport, three passes each, which takes 3 x 12 x 12 frames. Null on failure.
static func bake_scene(host: Node, tree_mesh: Mesh) -> TreePicture:
	const grid_size := TreePicture.GRID
	const cell_res := CELL
	var bake_shader: Shader = load("res://tools/models/tree_bake.gdshader")
	# Create completely isolated World3D SubViewport so main scene lighting/geometry never interferes
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.use_hdr_2d = true # Linear RGBA16F render target: exact linear Normals/Depth/ORM with zero gamma distortion!
	vp.msaa_3d = Viewport.MSAA_4X # Preserves fine sub-pixel leaf sprigs cleanly!
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.size = Vector2i(cell_res, cell_res)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)

	# Neutral linear unshaded environment inside the bake viewport
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var target_root := MeshInstance3D.new()
	target_root.mesh = tree_mesh
	vp.add_child(target_root)

	# Compute tight bounding sphere & replace materials with our 3-pass bake materials
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(target_root, meshes)
	var bounds: Dictionary = _compute_bounding_sphere(meshes)
	var b_center: Vector3 = bounds["center"]
	var b_radius: float = float(bounds["radius"])

	var bake_mats: Array[ShaderMaterial] = _setup_bake_materials(meshes, bake_shader, b_center, b_radius)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = b_radius * 2.0
	cam.near = 0.05
	cam.far = b_radius * 6.0
	cam.current = true
	# Or the camera would glide from one side to the next, and the pictures would lean
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(cam)

	var atlas_dim: int = grid_size * cell_res
	var alb_atlas: Image = Image.create(atlas_dim, atlas_dim, false, Image.FORMAT_RGBA8)
	var nrm_atlas: Image = Image.create(atlas_dim, atlas_dim, false, Image.FORMAT_RGBA8)
	var surface_atlas: Image = Image.create(atlas_dim, atlas_dim, false, Image.FORMAT_RGBA8)

	var tree: SceneTree = host.get_tree()
	await tree.process_frame

	for iy: int in range(grid_size):
		var v_oct: float = float(iy) / float(maxi(grid_size - 1, 1))
		for ix: int in range(grid_size):
			var u_oct: float = float(ix) / float(maxi(grid_size - 1, 1))
			var dir: Vector3 = hemi_octa_decode(Vector2(u_oct, v_oct))
			var basis: Basis = frame_basis(dir)
			cam.global_transform = Transform3D(basis, b_center + dir * (b_radius * 2.4))

			for bm: ShaderMaterial in bake_mats:
				bm.set_shader_parameter("bake_cam_dir", dir)

			# Pass 0: Albedo + Alpha (convert HDR linear -> sRGB RGBA8 for exact albedo storage)
			for bm: ShaderMaterial in bake_mats:
				bm.set_shader_parameter("pass_mode", 0)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var img_alb: Image = vp.get_texture().get_image()
			img_alb.linear_to_srgb()
			if img_alb.get_format() != Image.FORMAT_RGBA8:
				img_alb.convert(Image.FORMAT_RGBA8)

			# Pass 1: Object-Space Normal (exact linear -> RGBA8, NO gamma curve!)
			for bm: ShaderMaterial in bake_mats:
				bm.set_shader_parameter("pass_mode", 1)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var img_nrm: Image = vp.get_texture().get_image()
			if img_nrm.get_format() != Image.FORMAT_RGBA8:
				img_nrm.convert(Image.FORMAT_RGBA8)

			# Pass 2: Depth (R), Roughness (G), Leaf SSS (B) (exact linear -> RGBA8, NO gamma curve!)
			for bm: ShaderMaterial in bake_mats:
				bm.set_shader_parameter("pass_mode", 2)
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var img_d: Image = vp.get_texture().get_image()
			if img_d.get_format() != Image.FORMAT_RGBA8:
				img_d.convert(Image.FORMAT_RGBA8)

			var rect := Rect2i(0, 0, cell_res, cell_res)
			var corner := Vector2i(ix, iy) * cell_res
			alb_atlas.blit_rect(img_alb, rect, corner)
			nrm_atlas.blit_rect(img_nrm, rect, corner)
			surface_atlas.blit_rect(img_d, rect, corner)

	vp.queue_free()

	var atlases: Array[Image] = _finish_atlases(alb_atlas, nrm_atlas, surface_atlas, cell_res)
	if atlases.is_empty():
		return null

	var data := TreePicture.new()
	data.center = b_center
	data.radius = b_radius
	data.albedo = _to_texture(atlases[0], false)
	data.normal_depth = _to_texture(atlases[1], true)
	data.surface = _to_texture(atlases[2], false)
	return data

static func _to_texture(image: Image, keep_exact: bool) -> Texture2D:
	image.generate_mipmaps()
	var texture := PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	var mode := PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS if keep_exact else PortableCompressedTexture2D.COMPRESSION_MODE_BPTC
	texture.create_from_image(image, mode)
	return texture


## Runs tree_bake.glsl on its own rendering device. Returns colour, normal + depth, and
## occlusion + roughness + leaf atlases, or nothing on failure.
static func _finish_atlases(albedo: Image, normal: Image, surface: Image, cell_res: int) -> Array[Image]:
	var rd: RenderingDevice = RenderingServer.create_local_rendering_device()
	if rd == null:
		push_error("Baking trees needs the Forward+ renderer")
		return []
	var source := RDShaderSource.new() # compiled here because Godot imports nothing in tools/
	source.source_compute = FileAccess.get_file_as_string("res://tools/models/tree_bake.glsl")
	var shader: RID = rd.shader_create_from_spirv(rd.shader_compile_spirv_from_source(source))
	var pipeline: RID = rd.compute_pipeline_create(shader)
	var size: Vector2i = albedo.get_size()

	var format := RDTextureFormat.new()
	format.width = size.x
	format.height = size.y
	format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	format.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT)
	var textures: Array[RID] = []
	for image: Image in [albedo, normal, surface, surface]:
		textures.append(rd.texture_create(format, RDTextureView.new(), [image.get_data()]))
	format.format = RenderingDevice.DATA_FORMAT_R16G16_SINT
	var nearest: Array[RID] = [rd.texture_create(format, RDTextureView.new()), rd.texture_create(format, RDTextureView.new())]

	var sets: Array[RID] = []
	for i: int in 2:
		var uniforms: Array[RDUniform] = []
		var bound: Array[RID] = textures + ([nearest[i], nearest[1 - i]] as Array[RID])
		for binding: int in bound.size():
			var uniform := RDUniform.new()
			uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			uniform.binding = binding
			uniform.add_id(bound[binding])
			uniforms.append(uniform)
		sets.append(rd.uniform_set_create(uniforms, shader, 0))

	var steps: Array[Vector2i] = [Vector2i(0, 0)] # stage, stride
	var stride: int = nearest_po2(cell_res) >> 1
	while stride > 0:
		steps.append(Vector2i(1, stride))
		stride >>= 1
	steps.append(Vector2i(2, 0))
	var list: int = rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipeline)
	for i: int in steps.size():
		rd.compute_list_bind_uniform_set(list, sets[i % 2], 0)
		var push := PackedInt32Array([steps[i].x, steps[i].y, cell_res, 0]).to_byte_array()
		rd.compute_list_set_push_constant(list, push, push.size())
		rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		rd.compute_list_add_barrier(list)
	rd.compute_list_end()
	rd.submit()
	rd.sync()

	var results: Array[Image] = []
	for texture: RID in [textures[0], textures[1], textures[3]]:
		results.append(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, rd.texture_get_data(texture, 0)))
	for rid: RID in sets + textures + nearest + ([pipeline, shader] as Array[RID]):
		rd.free_rid(rid)
	rd.free()
	return results


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_meshes(c, out)


static func _compute_bounding_sphere(meshes: Array[MeshInstance3D]) -> Dictionary:
	var min_v := Vector3(1e9, 1e9, 1e9)
	var max_v := Vector3(-1e9, -1e9, -1e9)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		var aabb: AABB = mi.mesh.get_aabb()
		for k: int in range(8):
			var c: Vector3 = xf * aabb.get_endpoint(k)
			min_v = min_v.min(c)
			max_v = max_v.max(c)

	var center: Vector3 = (min_v + max_v) * 0.5
	var max_r2: float = 0.01
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		for s: int in range(mi.mesh.get_surface_count()):
			var arr: Array = mi.mesh.surface_get_arrays(s)
			if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var p: Vector3 = xf * v
				var d2: float = p.distance_squared_to(center)
				if d2 > max_r2:
					max_r2 = d2

	# Add small 4% padding so silhouettes never clip cell borders
	return {
		"center": center,
		"radius": sqrt(max_r2) * 1.04,
	}


static func _setup_bake_materials(
		meshes: Array[MeshInstance3D],
		bake_shader: Shader,
		b_center: Vector3,
		b_radius: float
) -> Array[ShaderMaterial]:
	var created: Array[ShaderMaterial] = []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var orig_mat: Material = mi.get_active_material(s)
			var bm := ShaderMaterial.new()
			bm.shader = bake_shader
			bm.set_shader_parameter("bake_bounds_center", b_center)
			bm.set_shader_parameter("bake_bounds_radius", b_radius)

			var info: Dictionary = read_material(orig_mat)
			var is_leaf: bool = info["is_leaf"]
			bm.set_shader_parameter("albedo_tint", info["tint"])
			if info["texture"] != null:
				bm.set_shader_parameter("albedo_tex", info["texture"])
			bm.set_shader_parameter("use_albedo_tex", 1.0 if info["texture"] != null else 0.0)
			bm.set_shader_parameter("use_alpha_scissor", 1.0 if is_leaf else 0.0)
			bm.set_shader_parameter("alpha_scissor", 0.18)
			bm.set_shader_parameter("roughness_val", info["roughness"])
			bm.set_shader_parameter("sss_mask_val", 1.0 if is_leaf else 0.0)

			mi.set_surface_override_material(s, bm)
			created.append(bm)
	return created
