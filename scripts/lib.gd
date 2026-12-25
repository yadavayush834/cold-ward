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
	var p := "res://assets/mesh/%s.res" % n
	if ResourceLoader.exists(p): # baked by tools/bake.gd, with simpler versions for far away
		_mesh[n] = load(p)
	else:
		var q := read(n)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q[0], [], {}, q[1])
		_mesh[n] = m
	return _mesh[n]


## the raw output of the sculpting tools: [arrays, format flags]
static func read(n: String) -> Array:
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
	return [a, flags]


const WAIST := 1.115
## same mesh, but nothing above the waist follows the bones below it and the other way round
static func split_mesh(n: String) -> ArrayMesh:
	var key := n + "/split"
	if not _mesh.has(key):
		var m: ArrayMesh = ResourceLoader.load("res://assets/mesh/%s.res" % n, "", ResourceLoader.CACHE_MODE_IGNORE)
		RenderingServer.mesh_surface_update_skin_region(m.get_rid(), 0, 0, m.get_meta("split"))
		_mesh[key] = m
	return _mesh[key]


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


static func tint(m: ORMMaterial3D, c: Color) -> ORMMaterial3D:
	m.albedo_color = c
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
		"wall", "floor", "ceiling", "concrete", "wardwall", "lino", "brick": m = pbr(n)
		"wallt": m = tint(pbr("wall"), Color(.80, 1.02, 1.08))
		"wood": m = pbr("wood", .9)
		"crate": m = tint(pbr("wood", .7), Color(1.25, 1.18, 1.0))
		"walnut": m = pbr("walnut")
		"linen": m = tint(pbr("cloth", .75), Color(1.25, 1.25, 1.2))
		"mattress": m = tint(pbr("cloth", .75), Color(.45, .62, .78))
		"scrub": m = tint(pbr("cloth", .9), Color(.22, .60, .55))
		"jacket": m = tint(pbr("cloth", .5, .5), Color(.92, .90, .84))
		"genset": m = tint(pbr("enamel", .9), Color(.36, .62, .46))
		"switch": m = tint(pbr("enamel", .55), Color(.80, .86, .88))
		"rust": m = tint(pbr("paint", 1.3), Color(.85, .45, .26))
		"drum": m = tint(pbr("paint", 1.1), Color(.20, .42, .85))
		"duct": m = tint(pbr("steel", .6), Color(.78, .82, .85))
		"vinyl": m = tint(pbr("polymer", 5., .5), Color(1.05, 1.62, 1.78))
		"red": m = flat(Color(.30, .016, .010), .34)
		"yellow": m = flat(Color(.52, .33, .015), .5)
		"green": m = flat(Color(.02, .15, .075), .36)
		"greenglass":
			m = flat(Color(.010, .16, .06), .08); m.emission_enabled = true; m.emission = Color(.01, .22, .07); m.emission_energy_multiplier = .5
		"cork": m = flat(Color(.20, .115, .06), .95)
		"folder": m = flat(Color(.13, .17, .20), .8)
		"folderblue": m = flat(Color(.08, .17, .30), .45)
		"terracotta": m = flat(Color(.25, .10, .055), .9)
		"bark": m = flat(Color(.09, .06, .04), .95)
		"leaf": m = flat(Color(.12, .09, .035), .9)
		"rubber": m = flat(Color(.010, .010, .010), .8)
		"signblue": m = flat(Color(.012, .055, .135), .35)
		"blood": m = flat(Color(.10, .003, .002), .08)
		"shell": m = flat(Color(.34, .014, .010), .42)
		"shellbox": m = flat(Color(.33, .045, .015), .72)
		"screenoff": m = flat(Color(.007, .009, .011), .07)
		"sky": m = flat(Color(.16, .25, .42), .9, 0., .10)
		"exit": m = flat(Color(.04, .85, .30), .5, 0., 1.6)
		"glowr": m = flat(Color(1., .06, .02), .5, 0., 2.6)
		"fire": m = flat(Color(1., .34, .05), .5, 0., 3.)
		"bulk": m = flat(Color(1., .20, .07), .3, 0., 1.4)
		"tv", "ecg": m = shader_mat("screen", {kind = 0 if n == "tv" else 1})
		"curtain": m = shader_mat("curtain", {tex = tex("fabric_a"), tex_n = tex("fabric_n")})
		"bag", "tubing":
			m = flat(Color(.75, .82, .80, .34), .12); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"steel": m = pbr("steel", 1.1)
		"paint": m = pbr("paint", 0.8)
		"door": m = pbr("door", 0.55)
		"cloth": m = pbr("cloth", 0.75)
		"gun": m = pbr("gun", 9.0, 0.6)
		"polymer": m = pbr("polymer", 7.0, 0.7)
		"grip": m = pbr("polymer", 16.0, 1.6)
		"paintw":
			m = pbr("enamel", .6)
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
		if not ResourceLoader.exists("res://assets/snd/%s.wav" % n):
			print("  no sound ", n)
			_snd[n] = load("res://assets/snd/torch.wav")
			return _snd[n]
		_snd[n] = load("res://assets/snd/%s.wav" % n)
	return _snd[n]


static func looped(n: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = snd(n).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s
