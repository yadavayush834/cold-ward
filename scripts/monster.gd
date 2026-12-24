class_name Monster
extends CharacterBody3D
## One of them. Alive: procedural walk, reach, lunge, crawl. Dead: Jolt ragdoll. Limbs come off either way.

enum { HC, BE, NK, HD, SL, EL, WL, SR, ER, WR, HL, KL, AL, TL, HR, KR, AR, TR }
const REST: Array[Vector3] = [Vector3(0, .95, 0), Vector3(0, 1.15, 0), Vector3(0, 1.46, -.01), Vector3(0, 1.65, .01), Vector3(.185, 1.41, 0), Vector3(.371, 1.188, 0), Vector3(.538, .989, 0), Vector3(-.185, 1.41, 0), Vector3(-.371, 1.188, 0), Vector3(-.538, .989, 0), Vector3(.095, .93, 0), Vector3(.105, .5, .01), Vector3(.11, .09, -.01), Vector3(.115, .04, .15), Vector3(-.095, .93, 0), Vector3(-.105, .5, .01), Vector3(-.11, .09, -.01), Vector3(-.115, .04, .15)]
const JAW := Vector3(0, 1.605, 0)
## bone: from point, to point, parent bone, hit radius
const BONE := [[HC, BE, -1, .125], [BE, NK, 0, .135], [NK, NK, 1, 0.], [NK, HD, 2, .10], [HD, HD, 3, 0.], [SL, EL, 2, .055], [EL, WL, 5, .048], [WL, WL, 6, .055], [SR, ER, 2, .055], [ER, WR, 8, .048], [WR, WR, 9, .055], [HL, KL, 0, .082], [KL, AL, 11, .058], [AL, TL, 12, .05], [HR, KR, 0, .082], [KR, AR, 14, .058], [AR, TR, 15, .05]]
const PART: Array[String] = ["torso", "torso", "torso", "head", "head", "uaL", "faL", "faL", "uaR", "faR", "faR", "thL", "shL", "shL", "thR", "shR", "shR"]
## where a limb parts: joint point, first bone, bone it hangs from, cut centre and radius in bind pose, stump scale
const CUT := {
	head = [NK, 3, 2, Vector3(0, 1.525, -.008), .052, .98], uaL = [SL, 5, 2, Vector3(.212, 1.378, 0), .070, .95], faL = [EL, 6, 5, Vector3(.371, 1.188, 0), .046, .62],
	uaR = [SR, 8, 2, Vector3(-.212, 1.378, 0), .070, .95], faR = [ER, 9, 8, Vector3(-.371, 1.188, 0), .046, .62], thL = [HL, 11, 0, Vector3(.108, .80, .002), .100, 1.42],
	shL = [KL, 12, 11, Vector3(.106, .50, .01), .062, .80], thR = [HR, 14, 0, Vector3(-.108, .80, .002), .100, 1.42], shR = [KR, 15, 14, Vector3(-.106, .50, .01), .062, .80]}
const KIDS := {head = [HD], uaL = [EL, WL], faL = [WL], uaR = [ER, WR], faR = [WR], thL = [KL, AL, TL], shL = [AL, TL], thR = [KR, AR, TR], shR = [AR, TR]}
## ragdoll body per bone: mass, then capsules / spheres in bind space [a, b, radius]
const RB := {
	0: [13., [[Vector3(-.06, .94, 0), Vector3(.06, .94, 0), .098]]], 2: [22., [[Vector3(-.075, 1.37, 0), Vector3(.075, 1.37, 0), .088], [Vector3(-.045, 1.23, 0), Vector3(.045, 1.23, 0), .092]]],
	3: [5., [[Vector3(0, 1.69, -.012), Vector3(0, 1.69, -.012), .086], [Vector3(0, 1.565, .035), Vector3(0, 1.565, .035), .048]]],
	5: [2.4, [[Vector3(.21, 1.38, 0), Vector3(.36, 1.20, 0), .038]]], 6: [1.9, [[Vector3(.385, 1.172, 0), Vector3(.60, .915, 0), .030]]], 8: [2.4, [[Vector3(-.21, 1.38, 0), Vector3(-.36, 1.20, 0), .038]]], 9: [1.9, [[Vector3(-.385, 1.172, 0), Vector3(-.60, .915, 0), .030]]],
	11: [8., [[Vector3(.10, .84, 0), Vector3(.105, .55, .01), .058]]], 12: [4.6, [[Vector3(.105, .46, .01), Vector3(.11, .10, -.008), .038], [Vector3(.11, .045, -.02), Vector3(.116, .03, .12), .030]]],
	14: [8., [[Vector3(-.10, .84, 0), Vector3(-.105, .55, .01), .058]]], 15: [4.6, [[Vector3(-.105, .46, .01), Vector3(-.11, .10, -.008), .038], [Vector3(-.11, .045, -.02), Vector3(-.116, .03, .12), .030]]]}
const RAG := [0, 2, 3, 5, 6, 8, 9, 11, 12, 14, 15]
const PARENT_RB := {2: 0, 3: 2, 5: 2, 6: 5, 8: 2, 9: 8, 11: 0, 12: 11, 14: 0, 15: 14}
const LEN := Vector4(.29, .26, .43, .41)

var hp := 130.0
var limb := {head = 44., uaL = 50., faL = 30., uaR = 50., faR = 30., thL = 62., shL = 40., thR = 62., shR = 40., torso = 150.}
var cut := {}
var dead := false
var halved := false
var _mesh: MeshInstance3D
var _shade: MeshInstance3D # simple copy that only casts the shadow
var _style := randi() % 3
var crawl := false
var speed := randf_range(1.35, 2.3)
var yaw := 0.0
var state := "idle"
var stun := 0.0
var wounds := 0
var P: Array[Vector3] = []
var skel: Skeleton3D
var mat: ShaderMaterial
var body := {} # bone -> RigidBody3D
var joint := {}
var _loc: Array[Vector3] = []
var _tgt: Array[Vector3] = []
var _fo: Array[Vector3] = []
var _fv: Array[Vector3] = []
var _q: Array[Basis] = []
var _w: Array[Transform3D] = [] # world transform of each bone
var _rest_dir: Array[Vector3] = []
var _loose := {} # bones handed to physics while still alive
var _spurts: Array[Dictionary] = []
var _wl: Array[Vector4] = []
var _cl: Array[Vector4] = []
var _bloody := 0.10
var _t := randf() * 9.0
var _ph := randf() * TAU
var _rate := 20.0
var _reach := 0.0
var _atk := 0.0
var _atk_t := 0.8
var _side := 1.0
var _cool := 0.0
var _arms := randf_range(-.4, .4)
var _drag := randf() < 0.5
var _twitch := 0.0
var _jaw := 0.15
var _path: PackedVector3Array = []
var _path_t := 0.0
var _voice := randf_range(1.0, 3.0)
var _sp := 0.0
var _still := 0.0
var _pooled := false
var _smear := 0.0
var _shape: CollisionShape3D
var _mouth: AudioStreamPlayer3D
static var _verts := PackedVector3Array()
static var _norms := PackedVector3Array()


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2 | 4 | 8
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new(); c.radius = 0.26; c.height = 1.7
	_shape.shape = c; _shape.position.y = 0.88
	add_child(_shape)
	var m := Lib.mesh("monster")
	if _verts.is_empty(): # thinned copy of the skin, to pin wounds to the surface
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 37):
			_verts.append(v[i]); _norms.append(n[i])
	skel = Skeleton3D.new()
	skel.top_level = true
	add_child(skel)
	for b in BONE.size():
		skel.add_bone("b%d" % b)
		skel.set_bone_rest(b, Transform3D(Basis(), JAW if b == 4 else REST[BONE[b][0]]))
		_q.append(Basis()); _w.append(Transform3D())
		_rest_dir.append((REST[BONE[b][1]] - REST[BONE[b][0]]).normalized())
	mat = Lib.shader_mat("flesh", {tex = Lib.tex("flesh"), tex_n = Lib.tex("flesh_n"), seed = randf() * 7.0, bloody = _bloody})
	_mesh = _skin(m)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shade = _skin(Lib.mesh("monster_lo"))
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_mouth = AudioStreamPlayer3D.new(); _mouth.unit_size = 5.0; _mouth.bus = "Room"; _mouth.max_db = 4.0
	add_child(_mouth)
	for i in 18:
		P.append(REST[i]); _loc.append(REST[i]); _tgt.append(REST[i]); _fo.append(Vector3.ZERO); _fv.append(Vector3.ZERO)
	_pose(0.0)
	for i in 18:
		_loc[i] = _tgt[i]
	_place(0.0)
	_calc()


func _skin(m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m; mi.material_override = mat; mi.layers = 2
	mi.custom_aabb = AABB(Vector3(-7, -3, -7), Vector3(14, 6, 14)) # torn off parts travel
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	return mi


func say(n: String, db := 0.0) -> void:
	_mouth.stream = Lib.snd(n); _mouth.volume_db = db; _mouth.pitch_scale = randf_range(0.88, 1.1); _mouth.play()


# ------------------------------------------------------------------ animation
## two bone reach. returns [middle, end]
func _ik(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Array[Vector3]:
	var d := t - a
	var l := clampf(d.length(), absf(l1 - l2) + .02, (l1 + l2) * .998)
	var u := d.normalized() if d.length() > 1e-4 else Vector3.DOWN
	var k := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var h := sqrt(maxf(0.0, l1 * l1 - k * k))
	var p := pole - u * pole.dot(u)
	p = p.normalized() if p.length() > 1e-3 else Vector3.RIGHT
	return [a + u * k + p * h, a + u * l]


func _torso(h: Vector3, qp: Basis, qc: Basis, qh: Basis) -> void:
	var T := _tgt
	T[HC] = h
	T[BE] = h + qp * Vector3(0, .2, 0)
	T[NK] = T[BE] + qc * Vector3(0, .31, -.01)
	T[HD] = T[NK] + qh * Vector3(0, .19, .02)
	T[SL] = T[NK] + qc * Vector3(.185, -.05, .01)
	T[SR] = T[NK] + qc * Vector3(-.185, -.05, .01)
	T[HL] = h + qp * Vector3(.095, -.02, 0)
	T[HR] = h + qp * Vector3(-.095, -.02, 0)


## writes _tgt in local space, facing +z
func _pose(dt: float) -> void:
	var T := _tgt
	var eu := func(x: float, y: float, z: float) -> Basis: return Basis.from_euler(Vector3(x, y, z))
	if crawl:
		var f := _ph
		_torso(Vector3(sin(f) * .04, .15, -.5), eu.call(1.44, 0, 0), eu.call(1.12, sin(f) * .24, 0), eu.call(.12 + .1 * sin(_t * 3), .2 * sin(_t * 1.3), _arms * .5))
		for s: float in [1., -1.]:
			var o := 0 if s > 0 else 3
			var q := 0 if s > 0 else 4
			var p := f + (0. if s > 0 else PI)
			var r := _ik(T[SL + o], Vector3(s * .27, .05 + .14 * maxf(0, -sin(p)), T[NK].z + .16 + .27 * cos(p)), LEN.x, LEN.y, Vector3(s, .8, -.3))
			T[EL + o] = r[0]; T[WL + o] = r[1]
			r = _ik(T[HL + q], Vector3(s * .16 + sin(f + s) * .05, .08, T[HL + q].z - .8), LEN.z, LEN.w, Vector3(s * .6, -.3, 0))
			T[KL + q] = r[0]; T[AL + q] = r[1]; T[TL + q] = r[1] + Vector3(s * .04, -.04, -.12)
		return
	var v := _sp
	var run := clampf((v - 1.3) / 2.2, 0, 1)
	var mv := smoothstep(.05, .5, v)
	var stride := clampf(.32 + .25 * v, .3, 1.2)
	var f := _ph
	_ph += dt * PI * v / stride
	var hurtlean := -.38 * minf(1., stun * 3.) if stun > 0 else 0.
	var pc := .40 + .20 * run + sin(_t * 2.1) * .022 + absf(sin(f)) * .05 * mv + hurtlean
	var a := 0.0
	var k := 1.0 - _atk / _atk_t
	if _atk > 0:
		a = smoothstep(0, .42, k) if k < .42 else 1.0
		pc += -.24 * a if k < .42 else .55 * smoothstep(.42, .58, k) * (1. - smoothstep(.7, 1., k))
	var yc := sin(f) * .30 * mv
	var hip := Vector3(sin(f) * .046 * mv + sin(_t * .9) * .02 * (1. - mv), .900 - .05 * run + .022 * cos(f * 2) * mv - .035 * mv * maxf(0., sin(f) * (1. if _drag else -1.)), 0)
	_torso(hip, eu.call(.06 + .22 * run, -yc * .4, 0), eu.call(pc, yc, _arms * .25 + sin(f - .5) * .15 * mv + (.35 * _arms if stun > 0 else 0.)), eu.call(-.10 + .10 * sin(_t * 1.1) - .02 * run, _twitch, _arms * .5 + _twitch * .8))
	for s: float in [1., -1.]:
		var o := 0 if s > 0 else 3
		var q := 0 if s > 0 else 4
		var p := f + (0. if s > 0 else PI)
		var lame := _drag == (s > 0)
		var lift := maxf(0, -sin(p)) * (.07 + .24 * run) * (.22 if lame else 1.) * mv
		var ank := Vector3(s * (.11 + .03 * (1. - mv)) + hip.x * .3, .09 + lift, stride * .5 * cos(p) * mv - .03 - .06 * run + (1. - mv) * s * .07)
		var r := _ik(T[HL + q], ank, LEN.z, LEN.w, Vector3(s * (.35 if lame else .12), 0, 1))
		T[KL + q] = r[0]; T[AL + q] = r[1]
		T[TL + q] = r[1] + Vector3(s * (.05 if lame else .015), maxf(.035 - r[1].y, -.05 - lift * .5), .15)
		# arms: dead weight from the shoulder, or clawing the air in front, each arm on its own clock
		var sw := cos(p - .7) * (.17 + .22 * run) * mv
		var hang := Vector3(s * (.15 + .03 * sin(_t * 1.3 + s)), -.43 + .03 * absf(sin(f)) * mv, .15 - sw)
		var w1 := _t * 2.3 + s * 1.9 + _arms * 5.
		var claw := Vector3(-s * .04 + .10 * sin(w1 * .83), .05 + .17 * sin(w1), .49 + .09 * sin(w1 * 1.31 + 1.))
		var up := _reach * (1. if _style == 0 else .30 + .70 * smoothstep(-.3, .5, sin(_t * .9 + s * 1.5)) if _style == 1 else 1. if (s > 0) == _drag else .12)
		var c := hang.lerp(claw, up)
		c += Vector3(sin(_t * 9.7 + s * 2.) * .008, sin(_t * 8.3 + s) * .010, 0) # shaking
		if stun > 0: c = c.lerp(Vector3(s * .40, -.06, -.02), minf(1., stun * 2.4)) # thrown open by the hit
		if _atk > 0:
			var lead := _side * s > 0
			var wind := Vector3(s * .30, .36, -.02) if lead else Vector3(s * .22, .10, .18)
			var rake := Vector3(-s * .20, -.26, .55) if lead else Vector3(-s * .05, -.12, .44)
			c = c.lerp(wind.lerp(rake, smoothstep(.38 if lead else .46, .56 if lead else .68, k)), a * (1. - smoothstep(.80, 1., k)))
		r = _ik(T[SL + o], T[SL + o] + c, LEN.x, LEN.y, Vector3(s * .55, -.60, -.55))
		T[EL + o] = r[0]; T[WL + o] = r[1]


const LAG := {HD: [15., .50], SL: [19., .70], SR: [19., .70], EL: [15., .52], ER: [15., .52], WL: [11.5, .40], WR: [11.5, .40], NK: [18., .75]} # how fast each joint follows, and how much it overshoots
var _lv: Array[Vector3] = []


func _place(dt: float) -> void:
	var k := 1.0 - exp(-_rate * dt) if dt > 0 else 1.0
	var b := Basis(Vector3.UP, yaw)
	if _lv.is_empty():
		_lv.resize(18); _lv.fill(Vector3.ZERO)
	for i in 18:
		if dt > 0:
			if LAG.has(i) and not crawl:
				var w: float = LAG[i][0]
				_lv[i] += ((_tgt[i] - _loc[i]) * w * w - _lv[i] * 2. * w * LAG[i][1]) * dt
				_loc[i] += _lv[i] * dt
			else:
				_loc[i] = _loc[i].lerp(_tgt[i], k)
			_fv[i] = (_fv[i] - _fo[i] * 150. * dt) * exp(-10. * dt)
			_fo[i] = (_fo[i] + _fv[i] * dt).limit_length(.32)
		P[i] = global_position + b * _loc[i] + _fo[i]
	# bones keep their length however hard the joints are thrown about
	for c: Array in [[NK, HD, .191], [SL, EL, LEN.x], [EL, WL, LEN.y], [SR, ER, LEN.x], [ER, WR, LEN.y], [HL, KL, LEN.z], [KL, AL, LEN.w], [HR, KR, LEN.z], [KR, AR, LEN.w]]:
		var d := P[c[1]] - P[c[0]]
		if d.length() > .01:
			P[c[1]] = P[c[0]] + d.normalized() * float(c[2])
	for i in 18:
		P[i].y = maxf(P[i].y, .02)


func _frame(l: int, r: int, lo: int, hi: int) -> Basis:
	var x := (P[l] - P[r]).normalized()
	var z := x.cross(P[hi] - P[lo]).normalized()
	return Basis(x, z.cross(x), z)


## points to bone transforms
func _calc() -> void:
	_q[0] = _frame(HL, HR, HC, BE)
	_q[2] = _frame(SL, SR, BE, NK)
	_q[1] = Basis(Quaternion(_q[0].orthonormalized()).slerp(Quaternion(_q[2].orthonormalized()), .5))
	for b in 17:
		var d: Array = BONE[b]
		if b == 4:
			_q[4] = _q[3] * Basis(Vector3.RIGHT, _jaw)
			_w[4] = Transform3D(_q[4], P[NK] + _q[3] * (JAW - REST[NK]))
			continue
		if b > 2:
			if d[0] == d[1]: # hands flop on the wrist
				var s := 1. if b == 7 else -1.
				var i: int = WL if b == 7 else WR
				var flick := clampf((Basis(Vector3.UP, yaw) * _lv[i]).dot(_q[d[2]].x) * .35, -.7, .7) if _lv.size() == 18 else 0.
				_q[b] = _q[d[2]] * Basis.from_euler(Vector3(.30 * sin(_t * 2.7 + s), .25 * sin(_t * 1.9 + s * 2.), s * (-.35 + .30 * sin(_t * 3.3 + s * 1.4)) + flick))
			else:
				var ref: Basis = _q[d[2]]
				var from := ref * _rest_dir[b]
				var to: Vector3 = P[d[1]] - P[d[0]]
				if to.length() > 1e-4:
					_q[b] = (Basis(Quaternion(from.normalized(), to.normalized())) * ref).orthonormalized()
		_w[b] = Transform3D(_q[b], P[d[0]])
	for b: int in _loose:
		_from_body(b)
	_push()


func _from_body(b: int) -> void:
	var r: RigidBody3D = body[b]
	var x := r.global_transform
	_w[b] = x; _q[b] = x.basis
	var pivot := REST[BONE[b][0]]
	P[BONE[b][1]] = x * (REST[BONE[b][1]] - pivot)
	if b == 6 or b == 9:
		_w[b + 1] = Transform3D(x.basis, x * (REST[BONE[b][1]] - pivot))
	elif b == 12 or b == 15:
		_w[b + 1] = Transform3D(x.basis, x * (REST[BONE[b][1]] - pivot))
		P[BONE[b + 1][1]] = x * (REST[BONE[b + 1][1]] - pivot)
	elif b == 3:
		_w[4] = Transform3D(x.basis * Basis(Vector3.RIGHT, _jaw), x * (JAW - pivot))


func _push() -> void:
	var o := _w[0].origin
	skel.global_transform = Transform3D(Basis(), o)
	for b in 17:
		skel.set_bone_pose_position(b, _w[b].origin - o)
		skel.set_bone_pose_rotation(b, _w[b].basis.get_rotation_quaternion())


# ------------------------------------------------------------------ ragdoll
func _make_body(b: int) -> RigidBody3D:
	var spec: Array = RB[b]
	var pivot := REST[BONE[b][0]]
	var r := RigidBody3D.new()
	r.mass = spec[0]
	r.collision_layer = 32; r.collision_mask = 2 | 32
	r.angular_damp = 2.6; r.linear_damp = 0.12
	r.continuous_cd = true
	var pm := PhysicsMaterial.new(); pm.friction = 1.0; pm.bounce = 0.0; r.physics_material_override = pm
	for s: Array in spec[1]:
		var c := CollisionShape3D.new()
		var d: Vector3 = s[1] - s[0]
		if d.length() < .001:
			var q := SphereShape3D.new(); q.radius = s[2]; c.shape = q
		else:
			var q := CapsuleShape3D.new(); q.radius = s[2]; q.height = d.length() + s[2] * 2.; c.shape = q
			c.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		c.position = (s[0] + s[1]) * .5 - pivot
		r.add_child(c)
	r.top_level = true
	add_child(r)
	# joints are measured from the rest pose, so bodies start there and are moved afterwards
	r.global_transform = Transform3D(Basis(), pivot + Vector3(0, -40, 0))
	body[b] = r
	return r


func _make_joint(b: int) -> void:
	var par: int = PARENT_RB[b]
	if not body.has(par):
		return
	var j: Joint3D
	var at: Vector3 = Vector3(0, 1.13, 0) if b == 2 else REST[BONE[b][0]]
	var B := Basis()
	if b in [6, 9, 12, 15]: # elbows and knees: hinge about local z
		var d := _rest_dir[b]
		var z := d.cross(Vector3.BACK if b < 11 else Vector3.FORWARD).normalized()
		B = Basis(d, z.cross(d), z)
		var h := HingeJoint3D.new()
		h.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-3.)); h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(135.))
		j = h
	else:
		var c := ConeTwistJoint3D.new()
		var d := Vector3.UP if b == 2 else _rest_dir[b]
		var z := d.cross(Vector3(.12, .1, 1)).normalized()
		B = Basis(d, z.cross(d), z) # x is the twist axis
		var lim: Array = {2: [26., 22.], 3: [42., 45.], 5: [88., 50.], 8: [88., 50.], 11: [62., 25.], 14: [62., 25.]}[b]
		c.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(lim[0])); c.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(lim[1]))
		j = c
	j.top_level = true
	add_child(j)
	j.global_transform = Transform3D(B, at + Vector3(0, -40, 0))
	j.node_a = body[par].get_path(); j.node_b = body[b].get_path()
	joint[b] = j


func _launch(bones: Array, v: Vector3, jitter := .4) -> void:
	for b: int in bones:
		var r: RigidBody3D = body[b]
		r.global_transform = Transform3D(_w[b].basis.orthonormalized(), _w[b].origin)
		r.linear_velocity = v + Vector3(randfn(0, jitter), randfn(0, jitter * .5), randfn(0, jitter))
		r.angular_velocity = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * jitter * 2.


func die(dir: Vector3, force: float, bone: int) -> void:
	if dead:
		return
	Game.slow(.16)
	dead = true
	state = "dead"
	_shape.set_deferred("disabled", true)
	collision_layer = 0
	var fresh := RAG.filter(func(b: int) -> bool: return not body.has(b))
	for b: int in fresh:
		_make_body(b)
	for b: int in fresh:
		if b == 0:
			continue
		var part := PART[b]
		if CUT.has(part) and cut.has(part) and CUT[part][1] == b:
			continue
		_make_joint(b)
	_launch(fresh, velocity * .8)
	body[2].apply_impulse(dir * force * 11. + Vector3.UP * 12., Vector3(0, .05, 0))
	var main := _rb_of(bone)
	if body.has(main):
		body[main].apply_impulse(dir * force * body[main].mass * .30)
	for b in [12, 15]: # the knees go first
		body[b].apply_impulse(Vector3(randfn(0, 2), 0, randfn(0, 2)) - dir * 3.)
	for b: int in fresh:
		var r: RigidBody3D = body[b]
		r.contact_monitor = b in [0, 2, 3]; r.max_contacts_reported = 1 if r.contact_monitor else 0
		if r.contact_monitor:
			r.body_entered.connect(func(_o: Node) -> void:
				if not _o is RigidBody3D and r.linear_velocity.length() > .9 and Game.now - float(get_meta("thud", 0.)) > .3:
					set_meta("thud", Game.now)
					Game.play("fall%d" % (randi() % 3), r.global_position, -2., randf_range(.85, 1.1))
					if wounds > 1:
						Game.fx.burst(r.global_position, Vector3.UP * .4, 8, 1.6, .8, .007))
	if randf() < .75 and not cut.has("pop") and not cut.has("head"):
		say("death%d" % (randi() % 3), 1.)
	else:
		_mouth.stop()
	Game.killed(self)


func _rb_of(b: int) -> int:
	return {1: 2, 4: 3, 7: 6, 10: 9, 13: 12, 16: 15}.get(b, b)


func _follow() -> void: # dead: bones copy the ragdoll
	for b: int in RAG:
		if b == 0 or b == 2:
			var x: Transform3D = body[b].global_transform
			_w[b] = x; _q[b] = x.basis
			var pv := REST[BONE[b][0]]
			for i: int in ([HC, HL, HR] if b == 0 else [NK, SL, SR]):
				P[i] = x * (REST[i] - pv)
		else:
			_from_body(b)
	var a := _w[0] * (REST[BE] - REST[HC])
	var c := _w[2] * (REST[BE] - REST[NK])
	P[BE] = a.lerp(c, .5)
	if halved:
		P[BE] = a
		_w[1] = Transform3D(_w[2].basis, c)
	else: _w[1] = Transform3D(Basis(_w[0].basis.get_rotation_quaternion().slerp(_w[2].basis.get_rotation_quaternion(), .5)), P[BE])
	_push()


# ------------------------------------------------------------------ being shot
func hit_test(o: Vector3, d: Vector3, far: float) -> Dictionary:
	var mid := P[HC] - o
	var al := mid.dot(d)
	if al < -1.6 or al > far + 1.6 or mid.length_squared() - al * al > 2.6:
		return {}
	var best := {}
	for b in 17:
		var r: float = BONE[b][3]
		if r <= 0. or (b == 3 and cut.has("pop")):
			continue
		var from := _w[b].origin
		var to: Vector3 = _w[b] * (REST[BONE[b][1]] - REST[BONE[b][0]])
		if b == 3:
			from = _w[3] * (Vector3(0, 1.60, .02) - REST[NK]); to = _w[3] * (Vector3(0, 1.70, -.005) - REST[NK])
		elif b == 7 or b == 10:
			to = _w[b] * (_rest_dir[b - 1] * .13)
		var u := to - from
		var w := o - from
		var uu := maxf(u.dot(u), 1e-6)
		var ud := u.dot(d)
		var den := uu - ud * ud
		var s := clampf((w.dot(u) - ud * w.dot(d)) / den, 0, 1) if den > 1e-6 else 0.
		var t := s * ud - w.dot(d)
		if t < 0:
			continue
		var gap := (w + d * t - u * s).length()
		if gap > r:
			continue
		var th := sqrt(r * r - gap * gap)
		if t - th < far and (best.is_empty() or t - th < best.t):
			best = {t = maxf(t - th, 0.), bone = b, thick = th * 2., who = self}
	return best


func _wound(at: Vector3, bone: int, r: float) -> void:
	if (bone == 3 or bone == 4) and cut.has("pop"):
		return
	var pivot: Vector3 = JAW if bone == 4 else REST[BONE[bone][0]]
	var p := _w[bone].affine_inverse() * at + pivot
	var bd := 9.0
	var bi := 0
	for i in _verts.size():
		var e := _verts[i].distance_squared_to(p)
		if e < bd:
			bd = e; bi = i
	p -= _norms[bi] * (p - _verts[bi]).dot(_norms[bi])
	if p.distance_to(_verts[bi]) > .05:
		p = _verts[bi]
	var v := Vector4(p.x, p.y, p.z, r)
	if _wl.size() < 20:
		_wl.append(v)
	else:
		_wl[wounds % 20] = v
	wounds += 1
	var full := _wl.duplicate()
	full.resize(20)
	mat.set_shader_parameter("wounds", full)
	mat.set_shader_parameter("n_wounds", _wl.size())


func hit(h: Dictionary, at: Vector3, dir: Vector3, dmg: float, force: float) -> void:
	var b: int = h.bone
	var part := PART[b]
	var head := part == "head"
	var was := dead
	var out: Vector3 = at + dir * float(h.thick)
	_wound(at, b, randf_range(.021, .029))
	_wound(out, b, randf_range(.040, .062) if part == "torso" else randf_range(.030, .042))
	_bloody = minf(.50, _bloody + .045)
	mat.set_shader_parameter("bloody", _bloody)
	Game.fx.wound(at, dir, out, 1.35 if head else 1.)
	Game.fx.gibs(out, dir, 2, 1 if randf() < .3 else 0, 3.)
	Game.play("flesh%d" % (randi() % 5), at, 1., randf_range(.85, 1.15))
	if dead:
		var r: RigidBody3D = body[_rb_of(b)]
		r.apply_impulse(dir * force * minf(r.mass, 5.) * .45, at - r.global_position)
	else:
		for i: int in [BONE[b][0], BONE[b][1]]:
			_fv[i] += dir * force * 1.2
		if part == "torso":
			for i in [SL, SR, NK, HD]:
				_fv[i] += dir * force * .6
			for i in [WL, WR, EL, ER]: # the arms get left behind
				_fv[i] -= dir * force * .5 + Vector3(randfn(0, 1.4), randfn(.8, 1.), randfn(0, 1.4))
		velocity += dir * force * .22
	if part != "torso" and not cut.has(part) and not (head and cut.has("pop")):
		limb[part] -= dmg * (1.5 if was else 1.)
		if limb[part] <= 0:
			if head:
				if was or randf() < .55: _pop(dir)
				else: sever(part, dir, force)
			else:
				sever(part, dir, force)
	if part == "torso":
		limb.torso -= dmg
	if was:
		if limb.torso <= 0: halve(dir, force * .5)
		return
	hp -= dmg * (3.7 if head else 1. if part == "torso" else .55)
	stun = maxf(stun, clampf(force * .045, .1, .5))
	if force > 5.:
		_atk = 0.
	wake()
	if hp <= 0:
		if head and not cut.has("pop") and not cut.has("head"):
			if randf() < .55: _pop(dir)
			else: sever("head", dir, force)
		die(dir, force, b)
		if part == "torso":
			if limb.torso <= 0 or randf() < .40: halve(dir, force)
			elif randf() < .5: spill(dir)
	elif randf() < .6:
		say("pain%d" % (randi() % 3), 0.)


func spill(dir: Vector3) -> void:
	var a: RigidBody3D = body[0]
	var at := a.global_transform * Vector3(0, .10, .07)
	Game.fx.guts(a, at, (a.global_transform.basis.z + dir * .3).normalized())
	Game.fx.gush(at, a.global_transform.basis.z, .5)
	_cut_at(Vector3(.012, 1.075, .075), .034)


## torn in two at the waist
func halve(dir: Vector3, force: float) -> void:
	if halved or not dead or not body.has(2):
		return
	halved = true
	cut.waist = true
	Game.slow(.42)
	if joint.has(2):
		joint[2].queue_free()
		joint.erase(2)
	_mesh.mesh = Lib.split_mesh("monster", 1.115)
	_shade.mesh = Lib.split_mesh("monster_lo", 1.115)
	mat.set_shader_parameter("waist", 1.115)
	for b: int in [0, 2]:
		var up := b == 0
		var at := BoneAttachment3D.new()
		skel.add_child(at)
		at.bone_name = "b%d" % b
		var m := MeshInstance3D.new()
		m.mesh = Lib.mesh("waist"); m.material_override = Game.fx.gore_mat(); m.layers = 2
		m.transform = Transform3D(Basis() if up else Basis(Vector3.BACK, PI), Vector3(0, 1.082 if up else 1.150, -.004) - REST[BONE[b][0]]).scaled_local(Vector3(.90, 1., .92))
		at.add_child(m)
	var lo: RigidBody3D = body[0]
	var hi: RigidBody3D = body[2]
	var x := lo.global_transform
	var mid := x * Vector3(0, .165, 0)
	hi.apply_impulse((dir * .10 + Vector3.UP * .55) * force * 9. + Vector3(randfn(0, 10), 0, randfn(0, 10)), Vector3(0, .12, 0))
	lo.apply_impulse(dir * force * -1.2)
	_spurts.append({b = 0, p = Vector3(0, .14, 0), d = Vector3.UP, t = 7., a = 1.6, n = 0.})
	_spurts.append({b = 2, p = Vector3(0, -.32, 0), d = Vector3.DOWN, t = 6., a = 1.4, n = 0.})
	Game.fx.gush(mid, dir, 1.5)
	Game.fx.gibs(mid, dir, 16, 5, 3.6)
	Game.fx.guts.call_deferred(lo, x * Vector3(.03, .15, .05), x.basis.y, 15, hi)
	Game.fx.guts.call_deferred(lo, x * Vector3(-.05, .15, .04), (x.basis.y + x.basis.z).normalized(), 12)
	Game.play("gib%d" % (randi() % 3), mid, 7., randf_range(.72, .85))
	Game.play("flesh%d" % (randi() % 5), mid, 5., .7)
	_pooled = false
	_still = 0.


func _cut_at(p: Vector3, r: float) -> void:
	if _cl.size() >= 10:
		return
	_cl.append(Vector4(p.x, p.y, p.z, r))
	var full := _cl.duplicate()
	full.resize(10)
	mat.set_shader_parameter("cuts", full)
	mat.set_shader_parameter("n_cuts", _cl.size())


func _stump(bone: int, bind: Vector3, dir: Vector3, s: float, what := "stump") -> void:
	var at := BoneAttachment3D.new()
	skel.add_child(at)
	at.bone_name = "b%d" % bone
	var m := MeshInstance3D.new()
	m.mesh = Lib.mesh(what); m.material_override = Game.fx.gore_mat(); m.layers = 2
	m.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(s, s, s)), bind - (JAW if bone == 4 else REST[BONE[bone][0]]))
	at.add_child(m)


func sever(part: String, dir: Vector3, force: float) -> void:
	if cut.has(part) or _cl.size() >= 10:
		return
	cut[part] = true
	var c: Array = CUT[part]
	var centre: Vector3 = c[3]
	var first: int = c[1]
	var up: int = c[2]
	var axis := (REST[KIDS[part][0]] - REST[c[0]]).normalized()
	_cut_at(centre, c[4])
	_stump(up, centre - axis * float(c[4]) * .80, axis, c[5])
	_stump(first, centre + axis * float(c[4]) * .80, -axis, c[5])
	var at := _w[up] * (centre - REST[BONE[up][0]])
	_spurts.append({b = up, p = centre - axis * float(c[4]) * .4 - REST[BONE[up][0]], d = axis, t = 7., a = 1.5, n = 0.})
	_spurts.append({b = first, p = centre + axis * float(c[4]) * .4 - REST[BONE[first][0]], d = -axis, t = 3.0, a = .9, n = 0.})
	if part == "head": # the spine comes with it
		_stump(3, Vector3(0, 1.530, -.018), Vector3.UP, 1.05, "spine")
	Game.slow(.30)
	Game.fx.gush(at, dir, 1.15)
	Game.fx.gibs(at, dir, 9, 3)
	Game.play("gib%d" % (randi() % 3), at, 3., randf_range(.95, 1.15))
	if dead:
		if joint.has(first):
			joint[first].queue_free()
			joint.erase(first)
		body[first].apply_impulse((dir + Vector3.UP * .8) * force * body[first].mass * .45)
		return
	# still standing: the piece falls away on its own while the rest keeps coming
	var chain: Array = {uaL = [5, 6], faL = [6], uaR = [8, 9], faR = [9], thL = [11, 12], shL = [12], thR = [14, 15], shR = [15], head = [3]}[part]
	chain = chain.filter(func(b: int) -> bool: return not body.has(b))
	for b: int in chain:
		_make_body(b)
	if chain.size() == 2:
		_make_joint(chain[1])
	_launch(chain, velocity + dir * force * .38 + dir.cross(Vector3.UP) * randf_range(-1.6, 1.6) + Vector3.UP * randf_range(1.6, 2.8), 1.1)
	for b: int in chain: body[b].angular_velocity = Vector3(randfn(0, 7), randfn(0, 7), randfn(0, 7))
	for b: int in chain:
		_loose[b] = true
	hp -= 26.
	if part[0] == "t" or part[0] == "s":
		hp -= 14.
		if not crawl:
			crawl = true
			_rate = 8.
			stun = .6
			var s: CapsuleShape3D = _shape.shape
			s.height = .62
			_shape.position.y = .33


func _pop(dir: Vector3) -> void: # the skull bursts; jaw and neck stay on
	if cut.has("pop") or _cl.size() >= 10:
		return
	cut.pop = true
	Game.slow(.34)
	_cut_at(Vector3(0, 1.700, .006), .098)
	_stump(3, Vector3(0, 1.588, -.010), Vector3.UP, .84)
	_spurts.append({b = 3, p = Vector3(0, 1.61, 0) - REST[NK], d = Vector3.UP, t = 7.5, a = 1.8, n = 0.})
	var at := _w[3] * (Vector3(0, 1.69, 0) - REST[NK])
	Game.fx.gush(at, dir, 1.6)
	Game.fx.gibs(at, dir, 20, 13, 4.4)
	Game.play("gib%d" % (randi() % 3), at, 6., randf_range(.8, .95))
	hp = minf(hp, 0.)


# ------------------------------------------------------------------ thinking
func wake() -> void:
	if state != "idle":
		return
	state = "hunt"
	stun = maxf(stun, .2)
	say("attack%d" % (randi() % 3), 0.)


func _physics_process(dt: float) -> void:
	_t += dt
	if dead:
		var v := 0.
		for b: int in RAG:
			v = maxf(v, body[b].linear_velocity.length())
		_still = _still + dt if v < .12 else 0.
		if _still > .7 and not _pooled:
			_pooled = true
			var at: Vector3 = P[HD] if cut.has("pop") or cut.has("head") else P[BE]
			for part: String in cut:
				if CUT.has(part):
					at = P[CUT[part][0]]
			if at.y < .55:
				Game.fx.pool(at + Vector3(randfn(0, .06), 0, randfn(0, .06)), randf_range(1.0, 1.7))
		_bleed(dt)
		return
	stun = maxf(0., stun - dt)
	var pl: Player = Game.player
	var to := pl.global_position - global_position
	to.y = 0
	var dist := to.length()
	var want := Vector3.ZERO
	if state == "hunt" and not pl.dead:
		if not crawl:
			_rate = move_toward(_rate, 20., dt * 14.)
		_path_t -= dt
		if _path_t <= 0:
			_path_t = randf_range(.18, .3)
			_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, pl.global_position, true)
		var dir := to.normalized()
		for p in _path:
			var e := p - global_position
			e.y = 0
			if e.length() > .30:
				dir = e.normalized()
				break
		var aim := atan2(to.x, to.z) if dist < 1.7 else atan2(dir.x, dir.z)
		var turn := angle_difference(yaw, aim)
		yaw += clampf(turn, -1, 1) * minf(1., dt * 6.5)
		var arm := 1.12 if crawl else 1.28
		var v := .8 if crawl else speed
		if stun > 0: v *= .08
		v *= .70 + .55 * absf(sin(_ph)) # lurches from step to step
		if dist < arm * .85: v = 0
		if absf(turn) > 1.2: v *= .35
		if _atk > 0: v *= .3
		want = dir * v
		_reach = lerpf(_reach, 1. if dist < 5.5 else .25, 1. - exp(-3. * dt))
		_cool -= dt
		if _atk > 0:
			var k0 := 1. - _atk / _atk_t
			_atk -= dt
			var k1 := 1. - _atk / _atk_t
			if k0 < .52 and k1 >= .52 and dist < arm + .4 and absf(angle_difference(yaw, atan2(to.x, to.z))) < 1.:
				pl.hurt(16. if not (cut.has("uaL") or cut.has("uaR") or cut.has("faL") or cut.has("faR")) else 9., global_position)
		elif dist < arm and stun <= 0 and _cool <= 0 and absf(turn) < .7:
			_atk_t = randf_range(.72, .9)
			_atk = _atk_t
			_cool = _atk_t + randf_range(.25, .7)
			_side = -1. if cut.has("uaL") or cut.has("faL") else 1. if cut.has("uaR") or cut.has("faR") else signf(randf() - .5)
			say("attack%d" % (randi() % 3), 0.)
		_voice -= dt
		if _voice < 0:
			_voice = randf_range(2.4, 5.5)
			if not _mouth.playing:
				say("growl%d" % (randi() % 4), -2.)
	velocity = velocity.lerp(want, 1. - exp(-7. * dt))
	velocity.y = 0
	var was := global_position
	move_and_slide()
	global_position.y = 0
	_sp = lerpf(_sp, global_position.distance_to(was) / dt, 1. - exp(-10. * dt))
	if crawl:
		_ph += dt * 5. * (.2 if stun > 0 else 1.)
		_smear -= dt * _sp
		if _smear < 0:
			_smear = .22
			Game.fx.decal("smear", Vector3(P[HC].x, 0, P[HC].z), Vector3.UP, .55, Basis(Vector3.UP, yaw).z, .1)
	if randf() < dt * 1.3:
		_twitch = randf_range(-.7, .7)
	_twitch = lerpf(_twitch, 0, 1. - exp(-5. * dt))
	_jaw = lerpf(_jaw, .62 if _atk > 0 or _mouth.playing else .20 + .12 * sin(_t * 5), 1. - exp(-9. * dt))
	_pose(dt)
	_place(dt)
	_bleed(dt)


func _process(_dt: float) -> void:
	if dead:
		if _still < 1.5:
			_follow()
	else:
		_calc()


func _bleed(dt: float) -> void:
	for s in _spurts:
		if s.t <= 0:
			continue
		s.t -= dt
		var pulse: float = pow(maxf(0., sin(s.t * 7.5)), 2.) * minf(1., s.t / 3.) * s.a
		s.n += dt * 210. * pulse
		if pulse > .55 and Game.now - float(s.get("j", 0.)) > .16:
			s.j = Game.now
			Game.fx.jet(_w[s.b] * s.p, _w[s.b].basis * s.d + Vector3(randfn(0, .2), .15, randfn(0, .2)), .38 + .22 * s.a)
		while s.n >= 1:
			s.n -= 1.
			var x: Transform3D = _w[s.b]
			var d: Vector3 = x.basis * s.d
			Game.fx.drop(x * s.p, d * randf_range(1., 3.4) + Vector3(randfn(0, .30), randf_range(0, .7), randfn(0, .30)), randf_range(.005, .014))
	if not dead and wounds > 1 and randf() < dt * minf(wounds, 9) * .9:
		Game.fx.drop(P[BE] + Vector3(randfn(0, .08), 0, randfn(0, .08)), Vector3(randfn(0, .3), 0, randfn(0, .3)), .008)
