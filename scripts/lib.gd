class_name Lib
## Loading helpers: sculpted meshes, materials, textures, sounds.

static var _mesh := {}
static var _mat := {}
static var _snd := {}


static func tex(n: String) -> Texture2D:
	return load("res://assets/tex/%s.png" % n)


## Reads a .bin mesh written by tools/sculpt.py. CUSTOM0 / CUSTOM1 keep the bind-pose position and normal for the shaders.
static func mesh(n: String) -> ArrayMesh:
	if _mesh.has(n):
		return _mesh[n]
	var f := FileAccess.open("res://assets/mesh/%s.bin" % n, FileAccess.READ)
	assert(f != null, "missing mesh " + n)
	var nv := f.get_32()
	var ni := f.get_32()
	var skinned := f.get_32() == 1
	var pos := f.get_buffer(nv * 12)
	var nor := f.get_buffer(nv * 12)
	var col := f.get_buffer(nv * 16).to_float32_array()
	var tan := f.get_buffer(nv * 16)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos.to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = nor.to_vector3_array()
	a[Mesh.ARRAY_TANGENT] = tan.to_float32_array()
	var c := PackedColorArray()
	c.resize(nv)
	for i in nv:
		c[i] = Color(col[i * 4], col[i * 4 + 1], col[i * 4 + 2])
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_CUSTOM0] = pos.to_float32_array()
	a[Mesh.ARRAY_CUSTOM1] = nor.to_float32_array()
	var flags := (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	if skinned:
		a[Mesh.ARRAY_BONES] = f.get_buffer(nv * 16).to_int32_array()
		a[Mesh.ARRAY_WEIGHTS] = f.get_buffer(nv * 16).to_float32_array()
	a[Mesh.ARRAY_INDEX] = f.get_buffer(ni * 4).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	_mesh[n] = m
	return m


## same mesh, but nothing above the line follows the bones below it and the other way round
static func split_mesh(n: String, y: float) -> ArrayMesh:
	var key := n + "/split"
	if _mesh.has(key):
		return _mesh[key]
	var src := mesh(n)
	var a := src.surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	for i in p.size():
		if absf(p[i].x) < .30 and p[i].y > .85:
			for k in range(i * 4, i * 4 + 4):
				if b[k] <= 2:
					b[k] = 2 if p[i].y > y else 0
	a[Mesh.ARRAY_BONES] = b
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_format(0) & ~((1 << Mesh.ARRAY_MAX) - 1) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	_mesh[key] = m
	return m


static func shader_mat(n: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % n)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func pbr(n: String, tri := 0.0, normal := 1.0) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = tex(n + "_a")
	m.normal_enabled = true
	m.normal_texture = tex(n + "_n")
	m.normal_scale = normal
	m.orm_texture = tex(n + "_orm")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if tri > 0.0:
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * tri
		m.uv1_triplanar_sharpness = 8.0
	return m


static func flat(c: Color, rough: float, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


## Materials are matched to Blender's material names.
static func mat(n: String) -> Material:
	if _mat.has(n):
		return _mat[n]
	var m: Material
	match n:
		"wall", "floor", "ceiling", "concrete": m = pbr(n)
		"steel": m = pbr("steel", 1.1)
		"paint": m = pbr("paint", 0.8)
		"door": m = pbr("door", 0.55)
		"cloth": m = pbr("cloth", 0.75)
		"gun": m = pbr("gun", 9.0, 0.6)
		"polymer": m = pbr("polymer", 7.0, 0.7)
		"grip": m = pbr("polymer", 16.0, 1.6)
		"paintw":
			m = pbr("paint", 0.35, 0.4)
			m.albedo_color = Color(1.35, 1.35, 1.25)
		"black": m = flat(Color(0.006, 0.006, 0.007), 0.75)
		"paper": m = flat(Color(0.44, 0.42, 0.36), 0.92)
		"tile": m = flat(Color(0.36, 0.35, 0.31), 0.95)
		"film": m = flat(Color(0.012, 0.022, 0.035), 0.12)
		"brass": m = flat(Color(0.72, 0.50, 0.20), 0.26, 1.0)
		"copper": m = flat(Color(0.64, 0.32, 0.18), 0.30, 1.0)
		"glow": m = flat(Color(0.25, 1.0, 0.35), 0.5, 0.0, 1.6)
		"bulb": m = flat(Color(1.0, 0.90, 0.72), 0.3, 0.0, 3.0)
		"tube": m = flat(Color(0.35, 0.38, 0.38), 0.25)
		"xray": m = flat(Color(0.66, 0.86, 1.0), 0.4, 0.0, 1.5)
		"glass", "bottle":
			m = flat(Color(0.55, 0.68, 0.66, 0.13) if n == "glass" else Color(0.16, 0.07, 0.02, 0.86), 0.05)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic_specular = 0.8
		_:
			push_warning("no material for " + n)
			m = flat(Color(1, 0, 1), 0.8)
	_mat[n] = m
	return m


static func dress(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, mat(src.resource_name if src else "steel"))
		out.append(mi)
	return out


static func snd(n: String) -> AudioStream:
	if not _snd.has(n):
		_snd[n] = load("res://assets/snd/%s.wav" % n)
	return _snd[n]


static func looped(n: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = snd(n).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s
