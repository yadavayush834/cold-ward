class_name Fx
extends Node3D
## Blood, gibs, bullet marks, casings, smoke. Blood drops are simulated and leave a decal where they land.

const MAX_DROPS := 700
const MAX_BIG := 300 # pools, sprays and smears; small drops have their own ring, so they never wipe out a pool
const MAX_SMALL := 420
const MAX_GIBS := 130

var _tex := {}
var _decals := [[], []]
var _next := [0, 0]
var glass: Bits
var chips: Bits
var _dust: Array[GPUParticles3D] = []
var _splash: Array[GPUParticles3D] = []
var _id := 0
var _ih := 0
var motes: GPUParticles3D
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _size := PackedFloat32Array()
var _life := PackedFloat32Array()
var _n := 0
var _mm: MultiMesh
var _gibs: Array[RigidBody3D] = []
var _cases: Array[RigidBody3D] = []
var _gore: ShaderMaterial
var _grow: Array[Dictionary] = []
var _mist: Array[GPUParticles3D] = []
var _smoke: Array[GPUParticles3D] = []
var _spark: Array[GPUParticles3D] = []
var _jet: Array[GPUParticles3D] = []
var _spat: Array[GPUParticles3D] = []
var _fog: Array[GPUParticles3D] = []
var _own: Array[GPUParticles3D] = [] # yours: thinner, it is right in front of the eyes
var _ib := 0
var _ij := 0
var _it := 0
var _im := 0
var _is := 0
var _ik := 0
var _case_mesh: Array = []
var _shell_mesh: Array = []


func _ready() -> void:
	for n in ["splat0", "splat1", "splat2", "splat3", "spray0", "spray1", "spray2", "drip0", "drip1", "drip2", "pool0", "pool1", "smear", "foot", "hole0", "hole1", "hole2", "dent"]:
		_tex[n] = [Lib.tex(n + "_a"), Lib.tex(n + "_n"), Lib.tex(n + "_orm")]
	_gore = Lib.shader_mat("gore", {tex = Lib.tex("flesh"), tex_n = Lib.tex("flesh_n")})
	_pos.resize(MAX_DROPS); _vel.resize(MAX_DROPS); _size.resize(MAX_DROPS); _life.resize(MAX_DROPS)
	var s := SphereMesh.new()
	s.radius = 1.0; s.height = 2.0; s.radial_segments = 7; s.rings = 4
	s.material = Lib.flat(Color(0.24, 0.006, 0.0045), 0.07)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = s
	_mm.instance_count = MAX_DROPS
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.custom_aabb = AABB(Vector3(-14, -2, -70), Vector3(28, 8, 78))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for i in 10:
		_mist.append(_puff("puff%d" % (i % 3), 12, 0.55, Color(0.20, 0.006, 0.005, 0.085), 0.16, 0.75, 2.2, -1.2))
	for i in 6:
		_smoke.append(_puff("puff%d" % (i % 3), 9, 1.5, Color(0.50, 0.49, 0.47, 0.014), 0.06, 0.55, 2.2, 0.35))
	for i in 6:
		_spark.append(_sparks())
	for i in 20:
		_jet.append(_jets(i % 4))
	for i in 10:
		_spat.append(_spatter())
	for i in 6:
		_dust.append(_puff("puff%d" % (i % 3), 10, 1.9, Color(.42, .40, .36, .050), .08, .80, 1.8, -.12))
	for i in 5:
		_splash.append(_water())
	for i in 2:
		_own.append(_puff("puff%d" % i, 6, 1.2, Color(.74, .79, .84, .0045), .04, .26, .95, .10))
	for i in 6:
		_fog.append(_puff("puff%d" % (i % 3), 7, 1.7, Color(.74, .79, .84, .013), .05, .40, .80, .10))
	var gm := Lib.flat(Color(.50, .66, .64, .42), .03)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.metallic_specular = .9; gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pr := PrismMesh.new(); pr.size = Vector3(1, 1, .09); pr.left_to_right = .3
	glass = Bits.new(); add_child(glass); glass.setup(420, pr, gm)
	var cm := Lib.flat(Color.WHITE, .9); cm.vertex_color_use_as_albedo = true
	var bx := PrismMesh.new(); bx.size = Vector3(1, .8, .45)
	chips = Bits.new(); add_child(chips); chips.setup(260, bx, cm, true)
	_motes()
	var c: Node = load("res://assets/mesh/casing.glb").instantiate()
	for m in Lib.dress(c):
		_case_mesh.append([m.mesh, m.get_surface_override_material(0)])
	c.free()
	c = load("res://assets/mesh/shotgun.glb").instantiate()
	for m in Lib.dress(c.find_child("shell", true, false)):
		_shell_mesh.append([m.mesh, m.get_surface_override_material(0)])
	c.free()


func _puff(t: String, amount: int, life: float, col: Color, s0: float, s1: float, speed: float, grav: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount; p.lifetime = life; p.one_shot = true; p.explosiveness = 0.96; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0, -1); m.spread = 26.0
	m.initial_velocity_min = speed * 0.25; m.initial_velocity_max = speed
	m.damping_min = speed * 1.3; m.damping_max = speed * 2.4
	m.gravity = Vector3(0, grav, 0)
	m.angle_min = -180; m.angle_max = 180
	m.scale_min = 0.6; m.scale_max = 1.3
	var sc := Curve.new(); sc.add_point(Vector2(0, s0 / s1)); sc.add_point(Vector2(1, 1))
	var sct := CurveTexture.new(); sct.curve = sc; m.scale_curve = sct
	var g := Gradient.new(); g.set_color(0, col); g.set_color(1, Color(col, 0.0)); g.add_point(0.25, Color(col, col.a * 0.8))
	var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new(); q.size = Vector2.ONE * s1
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = Lib.tex(t); sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.roughness = 1.0; sm.metallic_specular = 0.0; sm.proximity_fade_enabled = true; sm.proximity_fade_distance = 0.12
	q.material = sm; p.draw_pass_1 = q
	add_child(p)
	return p


func _sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 16; p.lifetime = 0.45; p.one_shot = true; p.explosiveness = 1.0; p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0, -1); m.spread = 48.0; m.initial_velocity_min = 1.5; m.initial_velocity_max = 6.5; m.gravity = Vector3(0, -9.8, 0)
	m.scale_min = 0.5; m.scale_max = 1.4
	var g := Gradient.new(); g.set_color(0, Color(1, 0.86, 0.55)); g.set_color(1, Color(1, 0.25, 0.05, 0))
	var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
	p.process_material = m
	var b := BoxMesh.new(); b.size = Vector3(0.0022, 0.035, 0.0022)
	var sm := StandardMaterial3D.new(); sm.vertex_color_use_as_albedo = true; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(5, 4, 3); sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	b.material = sm; p.draw_pass_1 = b
	add_child(p)
	return p


func _jets(t: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 3; p.lifetime = .62; p.one_shot = true; p.explosiveness = .90; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 0, -1); m.spread = 17.
	m.initial_velocity_min = 1.1; m.initial_velocity_max = 2.9; m.gravity = Vector3(0, -4.6, 0)
	m.damping_min = 1.5; m.damping_max = 3.
	m.scale_min = .55; m.scale_max = 1.15
	var sc := Curve.new(); sc.add_point(Vector2(0, .22), 0, 4.); sc.add_point(Vector2(.3, .80)); sc.add_point(Vector2(1, 1))
	var sct := CurveTexture.new(); sct.curve = sc; m.scale_curve = sct
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(.6, .6, .6, 0)); g.add_point(.25, Color(1, 1, 1, .85))
	var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new(); q.size = Vector2(.72, .92); q.center_offset = Vector3(0, .41, 0)
	q.material = Lib.shader_mat("jet", {a = Lib.tex("jet%d_a" % t), n = Lib.tex("jet%d_n" % t), noise = Lib.tex("flesh")})
	p.draw_pass_1 = q
	add_child(p)
	return p


func _spatter() -> GPUParticles3D: # a cloud of flying beads; the ones that leave marks are simulated separately
	var p := GPUParticles3D.new()
	p.amount = 130; p.lifetime = .75; p.one_shot = true; p.explosiveness = .97; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; m.emission_sphere_radius = .03
	m.direction = Vector3(0, 0, -1); m.spread = 42.
	m.initial_velocity_min = .8; m.initial_velocity_max = 6.8; m.gravity = Vector3(0, -9.8, 0); m.damping_min = .3; m.damping_max = 1.4
	m.scale_min = .18; m.scale_max = 1.
	var sc := Curve.new(); sc.add_point(Vector2(0, 1)); sc.add_point(Vector2(.7, .8)); sc.add_point(Vector2(1, 0))
	var sct := CurveTexture.new(); sct.curve = sc; m.scale_curve = sct
	p.process_material = m
	var b := SphereMesh.new(); b.radius = .0075; b.height = .040; b.radial_segments = 6; b.rings = 4
	var sm := Lib.flat(Color(.27, .007, .005), .07)
	sm.emission_enabled = true; sm.emission = Color(.016, .0004, .0003)
	b.material = sm; p.draw_pass_1 = b
	add_child(p)
	return p


func _water() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 46; p.lifetime = .6; p.one_shot = true; p.explosiveness = .95; p.emitting = false
	p.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4)); p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; m.emission_sphere_radius = .05
	m.direction = Vector3(0, 0, -1); m.spread = 34.; m.initial_velocity_min = .8; m.initial_velocity_max = 3.4; m.gravity = Vector3(0, -9.8, 0); m.scale_min = .2; m.scale_max = 1.
	p.process_material = m
	var b := SphereMesh.new(); b.radius = .006; b.height = .026; b.radial_segments = 6; b.rings = 3
	var sm := Lib.flat(Color(.50, .56, .55, .5), .04); sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.metallic_specular = .9
	b.material = sm; p.draw_pass_1 = b
	add_child(p)
	return p


func _motes() -> void: # dust that hangs in the torch beam
	motes = GPUParticles3D.new()
	motes.amount = 260; motes.lifetime = 9.; motes.preprocess = 9.; motes.local_coords = false; motes.randomness = 1.
	motes.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 8, 12)); motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(4., 1.5, 4.)
	m.direction = Vector3(.3, .2, .1); m.spread = 180.; m.initial_velocity_min = .008; m.initial_velocity_max = .05; m.gravity = Vector3(0, -.002, 0); m.scale_min = .5; m.scale_max = 1.6
	m.turbulence_enabled = true; m.turbulence_noise_strength = .08; m.turbulence_noise_scale = 3.; m.turbulence_influence_min = .02; m.turbulence_influence_max = .06
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(.2, Color(1, 1, 1, .8)); g.add_point(.8, Color(1, 1, 1, .8))
	var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
	motes.process_material = m
	var q := QuadMesh.new(); q.size = Vector2.ONE * .0042
	var sm := StandardMaterial3D.new(); sm.albedo_color = Color(.8, .78, .72); sm.vertex_color_use_as_albedo = true; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; sm.roughness = 1.; sm.metallic_specular = 0.; sm.backlight_enabled = true; sm.backlight = Color(.7, .7, .65)
	var soft := GradientTexture2D.new(); soft.fill = GradientTexture2D.FILL_RADIAL; soft.fill_from = Vector2(.5, .5); soft.fill_to = Vector2(.5, .0); soft.width = 32; soft.height = 32
	var sg := Gradient.new(); sg.set_color(0, Color.WHITE); sg.set_color(1, Color(1, 1, 1, 0)); soft.gradient = sg
	sm.albedo_texture = soft; sm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; sm.distance_fade_min_distance = .35; sm.distance_fade_max_distance = 1.1 # never a speck right on the eye
	q.material = sm; motes.draw_pass_1 = q
	add_child(motes)


## breath in cold air
func breath(at: Vector3, dir: Vector3, k := 1.) -> void:
	_ib += 1
	_fire(_fog if k > .6 else _own, _ib, at, dir.normalized(), 1.)


## steam, powder: a steady cloud from one point. Free it when it is done
func cloud_from(at: Vector3, dir: Vector3, col: Color, amount: int, life: float, speed: float, s1: float, rise := .5) -> GPUParticles3D:
	var p := _puff("puff%d" % (randi() % 3), amount, life, col, s1 * .12, s1, speed, rise)
	p.one_shot = false; p.explosiveness = 0.; p.randomness = .5
	(p.process_material as ParticleProcessMaterial).spread = 11.
	p.global_transform = Transform3D(_look(dir.normalized()), at)
	p.emitting = true
	return p


func sparks(at: Vector3, dir: Vector3, amount := 1.) -> void:
	_ik += 1
	_fire(_spark, _ik, at, dir.normalized() if dir.length() > .01 else Vector3.UP, amount)


func dust(at: Vector3, dir: Vector3, amount := 1.) -> void:
	_id += 1
	_fire(_dust, _id, at, dir.normalized(), amount)


func splash(at: Vector3, power := 1.) -> void:
	_ih += 1
	_fire(_splash, _ih, Vector3(at.x, .05, at.z), Vector3.UP, power)
	Game.level.ripple(at, .6 + power)


## w x h of glass comes down; xf's z looks out of the pane
func shards(xf: Transform3D, w: float, h: float, dir: Vector3, count: int) -> void:
	for i in count:
		var p := xf * Vector3(randf_range(-.5, .5) * w, randf_range(-.5, .5) * h, 0)
		var s := randf_range(.012, .05) * (1.9 if randf() < .22 and w > .2 else 1.)
		glass.throw(p, dir * randf_range(.3, 2.6) + Vector3(randfn(0, .5), randf_range(-.4, .9), randfn(0, .5)), Vector3(s, s * randf_range(.7, 2.2), .03))


func debris(at: Vector3, normal: Vector3, col: Color, count: int, size := .012) -> void:
	for i in count:
		var s := size * randf_range(.35, 1.4)
		chips.throw(at + normal * .01, (normal * randf_range(.6, 3.) + Vector3(randfn(0, .8), randf_range(-.2, 1.4), randfn(0, .8))), Vector3(s, s * randf_range(.6, 1.6), s), col.darkened(randf() * .5))


## is this spot of floor wet with blood
func blood_at(p: Vector3) -> bool:
	for d: Decal in _decals[0]:
		if d.global_basis.y.y > .9 and absf(d.global_position.x - p.x) < d.size.x * .33 and absf(d.global_position.z - p.z) < d.size.z * .33 and d.global_position.y < .1 and d.modulate.r > .5:
			return true
	return false


func footprint(p: Vector3, way: Vector3, left: bool, wet: float) -> void:
	var d := decal("foot", p, Vector3.UP, .29, way, .06)
	d.size.x = .29 * (1. if left else -1.)
	d.modulate = Color(1, 1, 1, clampf(wet, 0., 1.))


## strings of blood thrown from a point
func jet(at: Vector3, dir: Vector3, size := 1.) -> void:
	var p := _jet[_ij % _jet.size()]
	_ij += 1
	p.global_transform = Transform3D(_look(dir.normalized()) * Basis.from_scale(Vector3.ONE * size), at)
	p.restart()


func spatter(at: Vector3, dir: Vector3, amount := 1.) -> void:
	_it += 1
	_fire(_spat, _it, at, dir.normalized(), amount)


func _fire(list: Array[GPUParticles3D], i: int, at: Vector3, dir: Vector3, amount := 1.0) -> void:
	var p := list[i % list.size()]
	p.global_transform = Transform3D(_look(dir), at)
	p.amount_ratio = clampf(amount, 0.1, 1.0)
	p.restart()


static func _look(d: Vector3) -> Basis:
	return Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)


# ------------------------------------------------------------------ decals
## up: the direction on the surface that the top of the picture points to; zero = random
func decal(n: String, at: Vector3, normal: Vector3, size: float, up := Vector3.ZERO, depth := 0.22) -> Decal:
	var d: Decal
	var small := 1 if size < .30 else 0
	var ring: Array = _decals[small]
	if ring.size() < (MAX_SMALL if small else MAX_BIG):
		d = Decal.new()
		add_child(d)
		ring.append(d)
		d.cull_mask = 1
		d.distance_fade_enabled = true
		d.distance_fade_begin = 22.0 if small == 0 else 13.
	else:
		d = ring[_next[small]]
		if d.get_parent() != self: d.reparent(self, false)
		_next[small] = (_next[small] + 1) % ring.size()
		for i in range(_grow.size() - 1, -1, -1):
			if _grow[i].d == d:
				_grow.remove_at(i)
	var t: Array = _tex[n]
	d.texture_albedo = t[0]; d.texture_normal = t[1]; d.texture_orm = t[2]
	d.size = Vector3(size, depth, size)
	d.normal_fade = 0.45
	d.modulate = Color.WHITE.darkened(randf() * 0.25)
	if up == Vector3.ZERO:
		up = Vector3.FORWARD if absf(normal.y) > 0.7 else Vector3.UP
		up = up.rotated(normal, randf() * TAU)
	up = (up - normal * up.dot(normal))
	up = up.normalized() if up.length() > 0.01 else normal.cross(Vector3(0.3, 0.9, 0.2)).normalized()
	d.global_transform = Transform3D(Basis(normal.cross(-up), normal, -up).orthonormalized(), at + normal * 0.01)
	return d


## things that move take their blood and holes with them
static func moving(o: Object) -> Node3D:
	return o as Node3D if o and (o.has_meta("prop") or o.has_meta("door")) else null


func hole(at: Vector3, normal: Vector3, metal: bool) -> Decal:
	return decal("dent" if metal else "hole%d" % (randi() % 3), at, normal, randf_range(0.055, 0.075) if metal else randf_range(0.10, 0.17), Vector3.ZERO, 0.06)


## a wet hit on a wall or the floor, sized for the surface
func splat(at: Vector3, normal: Vector3, size: float, dir := Vector3.ZERO, on: Object = null) -> void:
	var mv := moving(on)
	if mv:
		decal("splat%d" % (randi() % 4), at, normal, minf(size, .6), dir).reparent(mv)
		return
	if absf(normal.y) < 0.4 and size > 0.28 and randf() < 0.75:
		var d := decal("drip%d" % (randi() % 3), at, normal, size * 1.5, Vector3.UP)
		var full := d.size.z
		d.size.z = full * 0.45
		_grow.append({d = d, t = 0.0, dur = randf_range(2.5, 6.0), a = full * 0.45, b = full, top = d.global_position + Vector3.UP * full * 0.225, drip = true})
	elif dir != Vector3.ZERO and absf(dir.normalized().dot(normal)) < 0.75 and size > 0.2:
		decal("spray%d" % (randi() % 3), at, normal, size * 1.7, dir)
	else:
		decal("splat%d" % (randi() % 4), at, normal, size)


func pool(at: Vector3, size: float) -> void:
	if Game.level.floor_at(at) == "water":
		Game.level.cloud(at, size)
		return
	var d := decal("pool%d" % (randi() % 2), Vector3(at.x, 0.0, at.z), Vector3.UP, 0.40, Vector3.ZERO, 0.14)
	d.size = Vector3(.12, .14, .12)
	_grow.append({d = d, t = 0.0, dur = 17.0, a = 0.12, b = size, drip = false})


# ------------------------------------------------------------------ drops
func drop(at: Vector3, v: Vector3, size: float) -> void:
	if _n >= MAX_DROPS:
		return
	_pos[_n] = at; _vel[_n] = v; _size[_n] = size; _life[_n] = 2.5
	_n += 1


func burst(at: Vector3, dir: Vector3, count: int, speed: float, spread: float, size := 0.008) -> void:
	for i in count:
		var r := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * spread
		drop(at + r * 0.02, (dir + r) * speed * randf_range(0.25, 1.15), size * (0.35 + 1.5 * pow(randf(), 2.5)))


func _physics_process(dt: float) -> void:
	var sp := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var i := 0
	while i < _n:
		var p := _pos[i]
		_vel[i].y -= 9.8 * dt
		_vel[i] *= 1.0 - 0.35 * dt
		var to := p + _vel[i] * dt
		_life[i] -= dt
		var gone := _life[i] <= 0.0
		if not gone and (i + Engine.get_physics_frames()) % 3 == 0: # each drop is traced every third tick, over all three steps
			q.from = p - _vel[i] * dt * 2.
			q.to = to
			var h := sp.intersect_ray(q)
			if h:
				gone = true
				var s := _size[i]
				if h.normal.y > .7 and h.position.y < .05 and Game.level.floor_at(h.position) == "water":
					if s > .008: Game.level.cloud(h.position, .25); Game.level.ripple(h.position, .25)
				elif s > 0.0035 or randf() < 0.35:
					var big := s * randf_range(13.0, 26.0)
					var d := decal("splat%d" % (randi() % 4) if randf() < 0.6 else "spray%d" % (randi() % 3), h.position, h.normal, big, _vel[i] if randf() < 0.7 else Vector3.ZERO, 0.08)
					var mv := moving(h.collider)
					if mv: d.reparent(mv)
				if s > 0.010 and randf() < 0.12:
					Game.play("drip%d" % (randi() % 4), h.position, -16.0, randf_range(0.8, 1.3))
		if gone:
			_n -= 1
			_pos[i] = _pos[_n]; _vel[i] = _vel[_n]; _size[i] = _size[_n]; _life[i] = _life[_n]
		else:
			_pos[i] = to
			i += 1


func _process(dt: float) -> void:
	_mm.visible_instance_count = _n
	for i in _n:
		var v := _vel[i]
		var l := v.length()
		var y := v / l if l > 0.01 else Vector3.UP
		var x := y.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var s := _size[i]
		_mm.set_instance_transform(i, Transform3D(Basis(x * s * 0.75, y * s * (1.0 + minf(l * 0.42, 4.5)), x.cross(y) * s * 0.75), _pos[i]))
	for i in range(_grow.size() - 1, -1, -1):
		var g := _grow[i]
		g.t += dt
		var k: float = 1.0 - pow(1.0 - clampf(g.t / g.dur, 0.0, 1.0), 2.4)
		var s: float = lerpf(g.a, g.b, k)
		if g.drip:
			g.d.size.z = s
			g.d.global_position = g.top - Vector3.UP * s * 0.5
		else:
			g.d.size.x = s
			g.d.size.z = s
		if g.t >= g.dur:
			_grow.remove_at(i)


# ------------------------------------------------------------------ combined effects
## a bullet through a body: jets out of both sides, and paint on whatever is behind
func wound(at: Vector3, dir: Vector3, out: Vector3, power: float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var up := Vector3.UP
	_im += 1
	_fire(_mist, _im, out, dir, .8 * power)
	_im += 1
	_fire(_mist, _im, at, (-dir + up * .4).normalized(), .5)
	# thrown sideways as well as back, so whoever fired sees all of it
	var s := 1. if randf() < .5 else -1.
	jet(out, dir * .55 + side * s * randf_range(.7, 1.2) + up * randf_range(.2, .8), 1.15 * power)
	jet(out, dir * .75 - side * s * randf_range(.4, 1.0) + up * randf_range(-.1, .6), .95 * power)
	jet(at, -dir * .45 + side * s * randf_range(-.8, .8) + up * randf_range(.4, 1.0), .75 * power)
	spatter(out, dir + up * .35, power)
	spatter(at, -dir * .7 + up * .5, .45)
	burst(out, dir + up * .1, int(20 * power), 5.6, .32, .011)
	burst(at, -dir + up * .3, int(9 * power), 2.4, .5, .008)
	for k in 2:
		var h := Game.ray(out, out + (dir + Vector3(randfn(0, .07 + k * .2), randfn(-.05, .07 + k * .1), randfn(0, .07 + k * .2))) * 4.6, 1)
		if h:
			var far: float = out.distance_to(h.position)
			splat(h.position, h.normal, clampf((.46 + far * .26) * power * randf_range(.8, 1.25), .3, 1.7), dir, h.collider)


## something came off
func gush(at: Vector3, dir: Vector3, power := 1.0) -> void:
	for k in 3:
		_im += 1
		_fire(_mist, _im, at + Vector3(randfn(0, .05), randfn(0, .05), randfn(0, .05)), (dir + Vector3.UP * .5 * k).normalized(), 1.)
	for k in int(5 * minf(power, 1.3)):
		var a := TAU * (k + randf()) / 5.
		var side := dir.cross(Vector3.UP).normalized()
		jet(at, dir * .35 + side * cos(a) + Vector3.UP * (sin(a) * .8 + .45), randf_range(.8, 1.35) * power)
	for k in 3:
		spatter(at, dir * .4 + Vector3(randfn(0, .7), randf_range(.2, 1.), randfn(0, .7)), 1.)
	burst(at, dir * .6 + Vector3.UP * .45, int(60 * power), 4.4, .60, .014)
	for k in 5:
		var d := (dir * .6 + Vector3(randfn(0, .6), randfn(-.1, .5), randfn(0, .6))).normalized()
		var h := Game.ray(at, at + d * 3.8, 1)
		if h:
			splat(h.position, h.normal, randf_range(.6, 1.5) * power, d, h.collider)


const CHIP := {stone = Color(.34, .32, .28), tile = Color(.46, .48, .44), wood = Color(.30, .17, .08), plastic = Color(.05, .05, .055), cloth = Color(.36, .36, .33), glass = Color(.5, .6, .6)}


## a bullet meets something that is not alive. surf comes from Level.surf
func impact(at: Vector3, normal: Vector3, dir: Vector3, surf: String, mark := true, on: Node3D = null, loud := true) -> void:
	if normal.y > .7 and at.y < .05 and Game.level.floor_at(at) == "water":
		splash(at, 1.)
		Game.play("splash%d" % (randi() % 3), at, -4., randf_range(.9, 1.2))
		return
	if mark:
		var d := hole(at, normal, surf == "metal" or surf == "plastic") if surf != "cloth" else decal("hole%d" % (randi() % 3), at, normal, .05, Vector3.ZERO, .05)
		if surf == "cloth": d.modulate = Color(.12, .11, .10)
		if moving(on): d.reparent(on)
	match surf:
		"metal":
			sparks(at, dir.bounce(normal), 1.)
			_is += 1; _fire(_smoke, _is, at + normal * .02, normal, .5)
		"glass":
			shards(Transform3D(_look(normal), at), .06, .06, normal, 12)
			sparks(at, dir.bounce(normal), .4)
		"cloth":
			_is += 1; _fire(_smoke, _is, at + normal * .02, normal, .7)
			debris(at, normal, CHIP.cloth, 3, .008)
		_:
			dust(at + normal * .02, normal, 1. if surf != "plastic" else .4)
			debris(at, normal, CHIP.get(surf, CHIP.stone), 7 if surf != "wood" else 9, .011 if surf != "wood" else .016)
	if not loud: return
	var pitch := {metal = 1.55, wood = .72, plastic = 1.2, cloth = .55, glass = 1.8}.get(surf, .98) as float
	Game.play("impact%d" % (randi() % 3), at, -6. if surf != "cloth" else -14., pitch * randf_range(.9, 1.1))
	if surf == "metal" and randf() < .45: Game.play("ricochet%d" % (randi() % 3), at, -10., randf_range(.9, 1.15))


func muzzle_smoke(at: Vector3, dir: Vector3) -> void:
	_is += 1
	_fire(_smoke, _is, at, dir, 0.8)


# ------------------------------------------------------------------ rigid bits
func _body(mesh: Mesh, mat: Material, at: Vector3, v: Vector3, scale3: Vector3, r: float, mass: float, len := 0.0) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass; b.collision_layer = 0; b.collision_mask = 1 | 2
	b.angular_damp = 1.5; b.contact_monitor = true; b.max_contacts_reported = 1; b.continuous_cd = true
	var pm := PhysicsMaterial.new(); pm.friction = 0.9; pm.bounce = 0.12; b.physics_material_override = pm
	var c := CollisionShape3D.new()
	if len > 0.0:
		var s := CylinderShape3D.new(); s.radius = r; s.height = len; c.shape = s; c.rotation.x = PI / 2
	else:
		var s := SphereShape3D.new(); s.radius = r; c.shape = s
	b.add_child(c)
	var m := MeshInstance3D.new(); m.mesh = mesh; m.material_override = mat; m.scale = scale3; m.layers = 2
	b.add_child(m)
	add_child(b)
	b.global_transform = Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), at)
	b.linear_velocity = v
	b.angular_velocity = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 14.0
	return b


func gibs(at: Vector3, dir: Vector3, count: int, bone := 0, speed := 3.6) -> void:
	for i in count + bone:
		var isb := i >= count
		var s := randf_range(0.75, 1.45) if isb else .55 + 1.5 * pow(randf(), 2.0)
		var v := (dir * randf_range(0.2, 1.2) + Vector3(randfn(0, 0.5), randf_range(0.0, 0.9), randfn(0, 0.5))) * speed * randf_range(0.5, 1.4)
		var b := _body(Lib.mesh("shard%d" % (randi() % 3) if isb else "gib%d" % (randi() % 4)), _gore, at + Vector3(randfn(0, 0.03), randfn(0, 0.04), randfn(0, 0.03)), v, Vector3(s, s, s) * Vector3(randf_range(0.7, 1.2), randf_range(0.7, 1.2), randf_range(0.7, 1.4)), 0.013 * s + 0.004, 0.05)
		var st := {hits = 0}
		b.body_entered.connect(func(_o: Node) -> void:
			st.hits += 1
			if st.hits <= 3 and b.linear_velocity.length() > 0.25:
				var h := Game.ray(b.global_position + Vector3.UP * 0.05, b.global_position - Vector3.UP * 0.25, 1)
				if h:
					decal("splat%d" % (randi() % 4), h.position, h.normal, randf_range(0.12, 0.34) * s, Vector3.ZERO, 0.08)
				if st.hits == 1:
					Game.play("drip%d" % (randi() % 4), b.global_position, -9.0, randf_range(0.6, 0.9)))
		_gibs.append(b)
	while _gibs.size() > MAX_GIBS:
		_gibs.pop_front().queue_free()


func casing(at: Vector3, v: Vector3, shell := false) -> void:
	var l := _shell_mesh if shell else _case_mesh
	var b := _body(l[0][0], l[0][1], at, v, Vector3.ONE, .0100 if shell else .0049, .03 if shell else .012, .060 if shell else .019)
	if shell:
		for i in range(1, l.size()):
			var m := MeshInstance3D.new(); m.mesh = l[i][0]; m.material_override = l[i][1]; m.layers = 2
			b.add_child(m)
	var st := {n = 0}
	b.body_entered.connect(func(_o: Node) -> void:
		st.n += 1
		if st.n == 1:
			if Game.level.floor_at(b.global_position) == "water": Game.play("drip%d" % (randi() % 4), b.global_position, -10., 1.4)
			else: Game.play(("shellfall%d" if shell else "casing%d") % (randi() % 3), b.global_position, -13.0, randf_range(0.93, 1.08)))
	_cases.append(b)
	if _cases.size() > 70:
		_cases.pop_front().queue_free()


## a rope of gut that spills from a body: capsule links on pin joints
func guts(anchor: RigidBody3D, at: Vector3, dir: Vector3, links := 11, tail: RigidBody3D = null) -> void:
	var prev: RigidBody3D = anchor
	var p := at
	for i in links:
		var b := RigidBody3D.new()
		b.mass = 0.09; b.collision_layer = 0; b.collision_mask = 1 | 2; b.angular_damp = 6.0; b.linear_damp = 0.8
		var c := CollisionShape3D.new(); var s := CapsuleShape3D.new(); s.radius = 0.0125; s.height = 0.058; c.shape = s; b.add_child(c)
		var m := MeshInstance3D.new(); m.mesh = Lib.mesh("gut"); m.material_override = _gore; m.layers = 2; m.scale = Vector3(1.1, 1.08, 1.1); b.add_child(m)
		add_child(b)
		var d := (dir + Vector3(sin(i * 1.7), -0.35, cos(i * 1.3)) * 0.8).normalized()
		b.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d)), p + d * 0.022)
		b.linear_velocity = dir * randf_range(0.8, 2.2)
		var j := PinJoint3D.new(); add_child(j); j.global_position = p; j.node_a = prev.get_path(); j.node_b = b.get_path()
		p += d * 0.044
		prev = b
		_gibs.append(b)
	if tail:
		var j := PinJoint3D.new(); add_child(j); j.global_position = p; j.node_a = prev.get_path(); j.node_b = tail.get_path()


func clear() -> void: # after the warm-up
	_n = 0
	_grow.clear()
	for ring: Array in _decals:
		for d: Decal in ring: d.queue_free()
		ring.clear()
	_next = [0, 0]
	glass.clear(); chips.clear()
	for g in _gibs + _cases: g.queue_free()
	_gibs.clear()
	_cases.clear()


func gore_mat() -> ShaderMaterial:
	return _gore
