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

## health, slowest and fastest walk, what a blow does, size, voice pitch, how much a limb takes
const KINDS := {
	crew = {hp = 130., v0 = 1.35, v1 = 2.2, dmg = 16., size = 1., pitch = 1., tough = 1.}, nurse = {hp = 95., v0 = 1.9, v1 = 2.6, dmg = 10., size = .97, pitch = 1.22, tough = .85},
	patient = {hp = 70., v0 = 2.7, v1 = 3.5, dmg = 9., size = 1., pitch = 1.34, tough = .75}, brute = {hp = 640., v0 = 1.05, v1 = 1.3, dmg = 34., size = 1.19, pitch = .66, tough = 3.2}}

## what the shader needs to dress each of them: number, colour of the coat, word on its back
const LOOK := {crew = [0, Vector3(.62, .135, .010), 0.], nurse = [1, Vector3.ZERO, 3.], patient = [2, Vector3.ZERO, 3.], brute = [3, Vector3(.30, .195, .080), 2.]}
const TONES: Array[Vector3] = [Vector3(.47, .285, .200), Vector3(.42, .240, .155), Vector3(.31, .165, .098), Vector3(.18, .088, .052), Vector3(.110, .054, .033)]
## where the skull bursts: centre, radius, stump height and size
const SKULL := {crew = [Vector3(0, 1.700, .006), .098, 1.588, .84], nurse = [Vector3(0, 1.706, -.018), .120, 1.584, .86], patient = [Vector3(0, 1.715, -.005), .152, 1.556, 1.10], brute = [Vector3(0, 1.740, -.050), .235, 1.520, 1.40]}

var kind := "crew"
var girth := 1. ## thickness of limbs against the crew
var S := 1. ## size against the rest pose
var known := false ## drawn as the person it always was
var guise := "" ## somebody in particular
var friend := false ## comes right up to you with a hand held out
var who := "" ## the name on the end screen
var begged := false ## had its hands up when it was shot
var home := Vector3.ZERO
var walk_to := Vector3.INF ## only for the last one
var hp := 130.0
var limb := {head = 44., uaL = 50., faL = 30., uaR = 50., faR = 30., thL = 62., shL = 40., thR = 62., shR = 40., torso = 150.}
var cut := {}
var dead := false
var halved := false
var _mesh: MeshInstance3D
var _shade: MeshInstance3D # simple copy that only casts the shadow
var _style := randi() % 3
var crawl := false
var speed := 1.8
var dmg := 16.
var yaw := 0.0
var state := "idle"
var _mist_t := randf() * 3.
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
var _popped := 0 # which cut is the burst skull
var _smear := 0.0
var _shape: CollisionShape3D
var _mouth: AudioStreamPlayer3D
var _verts: PackedVector3Array
var _norms: PackedVector3Array
var _script: Array = [] # getting up: keys over time
var _st := 0.
var _kneel := 0.
var _hands_up := 0.
var _seen := 0.
var _calm := 0.
var _doze := randf_range(.2, .9)
var _asleep := false # settled ragdoll, nothing left to work out
var _hold := 0. # someone it is speaking to
var stand := false ## on its feet again, with your hand in its own
var on_floor := false
static var _pins := {} # mesh name -> thinned skin, to pin wounds to the surface


func _ready() -> void:
	home = position
	var k: Dictionary = KINDS[kind]
	S = k.size; hp = k.hp; speed = randf_range(k.v0, k.v1); dmg = k.dmg
	for l: String in limb: limb[l] *= k.tough
	girth = 1.34 if kind == "brute" else 1.
	collision_layer = 4
	collision_mask = 2 | 4 | 8
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new(); c.radius = 0.26 * S; c.height = 1.7 * S
	_shape.shape = c; _shape.position.y = 0.88 * S
	add_child(_shape)
	_pin()
	skel = Skeleton3D.new()
	skel.top_level = true
	add_child(skel)
	for b in BONE.size():
		skel.add_bone("b%d" % b)
		skel.set_bone_rest(b, Transform3D(Basis(), JAW if b == 4 else REST[BONE[b][0]]))
		_q.append(Basis()); _w.append(Transform3D())
		_rest_dir.append((REST[BONE[b][1]] - REST[BONE[b][0]]).normalized())
	mat = Lib.shader_mat("flesh", {tex = Lib.tex("flesh"), tex_n = Lib.tex("flesh_n"), seed = randf() * 7.0, bloody = _bloody, weave = Lib.tex("cloth_n"), words = Lib.tex("words"), kind = LOOK[kind][0], coat = LOOK[kind][1], word = LOOK[kind][2], tone = TONES.pick_random()})
	_mesh = _skin(Lib.mesh(mesh_name()))
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shade = _skin(Lib.mesh(mesh_name() + "_lo"))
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


func mesh_name() -> String:
	return (guise if guise != "" else "man_" + kind) if known else ("monster" if kind == "crew" else kind)


func _pin() -> void:
	var n := mesh_name()
	if not _pins.has(n): _pins[n] = Lib.mesh(n).get_meta("pins")
	_verts = _pins[n][0]; _norms = _pins[n][1]


## what it always was. Same pose, same wounds
func reveal(on := true) -> void:
	if known == on: return
	known = on
	_mesh.mesh = Lib.split_mesh(mesh_name()) if halved else Lib.mesh(mesh_name())
	_shade.mesh = Lib.split_mesh(mesh_name() + "_lo") if halved else Lib.mesh(mesh_name() + "_lo")
	mat.set_shader_parameter("human", 1. if on else 0.)
	if cut.has("pop"): # helmets and hoods are wider than what is under them
		var c: Array = SKULL[kind]
		_cl[_popped] = Vector4(0, 1.725, -.012, .168) if on else Vector4(c[0].x, c[0].y, c[0].z, c[1])
		_send_cuts()
	_pin()


func _skin(m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m; mi.material_override = mat; mi.layers = 2
	mi.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	return mi


func say(n: String, db := 0.0) -> void:
	_mouth.stream = Lib.snd(n); _mouth.pitch_scale = randf_range(0.90, 1.08) * float(KINDS[kind].pitch)
	Game.dull(_mouth, P[HD], db)
	_mouth.play()


# ------------------------------------------------------------------ poses that are not walking
## getting up. time, hips, turn, lean of pelvis / chest / head, hands (left, right) and feet around the hips (height is real), how far up
const RISE := [
	[0., Vector3(0, .115, -.30), 0., -1.52, -1.50, -1.42, Vector3(.40, .05, -.22), Vector3(-.33, .05, .06), Vector3(.15, .07, .84), Vector3(-.13, .07, .85), 0.],
	[.55, Vector3(0, .115, -.30), 0., -1.36, -1.02, -.50, Vector3(.38, .05, -.36), Vector3(-.37, .05, -.34), Vector3(.15, .07, .74), Vector3(-.13, .07, .82), 0.],
	[1.05, Vector3(0, .125, -.28), 0., -.55, -.02, .10, Vector3(.24, .40, .46), Vector3(-.36, .05, -.25), Vector3(.16, .08, .50), Vector3(-.14, .08, .60), .1],
	[1.55, Vector3(0, .26, -.22), 0., .20, .80, -.35, Vector3(.24, .30, .56), Vector3(-.33, .05, .02), Vector3(.15, .09, .33), Vector3(-.15, .09, .25), .35],
	[2.0, Vector3(0, .60, -.10), 0., .42, .95, -.30, Vector3(.27, .30, .46), Vector3(-.27, .28, .40), Vector3(.13, .09, .20), Vector3(-.14, .09, .06), .7],
	[2.6, Vector3(0, .90, 0), 0., .06, .42, -.10, Vector3(.33, .90, .14), Vector3(-.33, .88, .16), Vector3(.13, .09, .04), Vector3(-.13, .09, -.08), 1.]]
const RISE_BED := [
	[0., Vector3(0, .74, -.62), 1., -1.52, -1.48, -1.30, Vector3(.36, .68, -.10), Vector3(-.33, .68, .02), Vector3(.12, .70, .84), Vector3(-.11, .70, .85), 0.],
	[.50, Vector3(0, .74, -.62), 1., -1.36, -.95, -.35, Vector3(.36, .67, -.34), Vector3(-.36, .67, -.34), Vector3(.12, .70, .80), Vector3(-.11, .70, .84), 0.],
	[1.0, Vector3(0, .75, -.58), .92, -.45, .10, .15, Vector3(.30, .92, .36), Vector3(-.36, .67, -.22), Vector3(.13, .71, .58), Vector3(-.12, .70, .72), .1],
	[1.55, Vector3(0, .74, -.42), .15, -.12, .30, -.05, Vector3(.33, .66, .02), Vector3(-.34, .66, .02), Vector3(.13, .34, .42), Vector3(-.13, .30, .40), .3],
	[1.95, Vector3(0, .73, -.34), 0., .22, .78, -.35, Vector3(.33, .66, .03), Vector3(-.34, .66, .03), Vector3(.13, .10, .38), Vector3(-.13, .10, .34), .5],
	[2.6, Vector3(0, .90, 0), 0., .06, .42, -.10, Vector3(.33, .90, .14), Vector3(-.33, .88, .16), Vector3(.13, .09, .04), Vector3(-.13, .09, -.08), 1.]]


## lie down: on the floor, or on a bed whose foot end points to the left (1) or right (-1) of where it will stand
func lie(bed := 0.) -> void:
	state = "lying"
	_script = RISE_BED if bed != 0. else RISE
	_side = bed if bed != 0. else 1.
	_st = 0.
	on_floor = bed == 0.
	if _shape: _shape.disabled = true
	if not P.is_empty(): _settle()


func _settle() -> void: # straight into the pose, without swinging there
	_pose(0.)
	for i in 18: _loc[i] = _tgt[i]
	_place(0.)
	_calc()


func rise() -> void:
	if state != "lying": return
	state = "rising"
	_rate = 14.
	say("growl%d" % (randi() % 4), -1.)


func _pose_rise() -> void:
	var t := _st
	var i := 0
	while i < _script.size() - 2 and t > float(_script[i + 1][0]): i += 1
	var a: Array = _script[i]
	var b: Array = _script[i + 1]
	var k := clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0., 1.)
	k = k * k * (3. - 2. * k)
	var h: Vector3 = (a[1] as Vector3).lerp(b[1], k)
	var f := func(n: int) -> float: return lerpf(a[n], b[n], k)
	var up: float = f.call(10)
	var br := sin(_t * 1.6) * .012 * (1. - up)
	_torso(Vector3(0, h.y, 0), Basis.from_euler(Vector3(f.call(3), 0, 0)), Basis.from_euler(Vector3(float(f.call(4)) + br, 0, _arms * .18 * (1. - absf(up - .5) * 2.))), Basis.from_euler(Vector3(float(f.call(5)) + br, _twitch * .8, _arms * .4)))
	for s: float in [1., -1.]:
		var o := 0 if s > 0 else 3
		var q := 0 if s > 0 else 4
		var hand: Vector3 = (a[6 if s > 0 else 7] as Vector3).lerp(b[6 if s > 0 else 7], k)
		var foot: Vector3 = (a[8 if s > 0 else 9] as Vector3).lerp(b[8 if s > 0 else 9], k)
		var r := _ik(_tgt[HL + q], foot, LEN.z, LEN.w, Vector3(s * .16, 1. - up, .25 + up))
		_tgt[KL + q] = r[0]; _tgt[AL + q] = r[1]
		_tgt[TL + q] = r[1] + (Vector3(s * .05, .13, .05).lerp(Vector3(s * .02, -.05, .15), smoothstep(0., .4, up)))
		r = _ik(_tgt[SL + o], hand, LEN.x, LEN.y, Vector3(s * .7, .25 - up, -.6))
		_tgt[EL + o] = r[0]; _tgt[WL + o] = r[1]
	var turn := Basis(Vector3.UP, float(f.call(2)) * _side * PI / 2)
	for j in 18: _tgt[j] = turn * _tgt[j] + Vector3(h.x, 0, h.z)


## hands in the air, down on their knees when a gun is close
func _pose_plead() -> void:
	var y := lerpf(.90, .49, _kneel)
	var br := sin(_t * 2.6) * .010
	_torso(Vector3(sin(_t * .9) * .012, y, 0), Basis.from_euler(Vector3(.02, 0, 0)), Basis.from_euler(Vector3(.10 + br + .16 * _kneel, 0, 0)), Basis.from_euler(Vector3(.06 + .20 * _kneel, sin(_t * .7) * .12 + _twitch * .3, 0)))
	for s: float in [1., -1.]:
		var o := 0 if s > 0 else 3
		var q := 0 if s > 0 else 4
		var k := smoothstep(0., 1., clampf(_kneel * 1.6 - (0. if s > 0 else .6), 0., 1.)) # one knee, then the other
		var mv := smoothstep(.08, .4, _sp)
		var ph := _ph + (0. if s > 0 else PI)
		var r := _ik(_tgt[HL + q], Vector3(s * .12, .09 + maxf(0., -sin(ph)) * .07 * mv, lerpf(s * .06, .20 * cos(ph), mv)).lerp(Vector3(s * .12, .08, -.34), k), LEN.z, LEN.w, Vector3(s * .16, -.7 * k, 1))
		_tgt[KL + q] = r[0]; _tgt[AL + q] = r[1]
		_tgt[TL + q] = r[1] + Vector3(s * .02, -.05, .15).lerp(Vector3(0, -.06, -.08), k)
		var shake := Vector3(sin(_t * 17. + s) * .005, sin(_t * 21. + s * 2.) * .005, 0)
		var up := Vector3(s * .16, .27, .19) + shake
		if _hold > 0.: up = up.lerp(Vector3(.15, -.10, .47) if s < 0 else Vector3(.14, -.20, .20), _hold) # a hand held out
		r = _ik(_tgt[SL + o], _tgt[SL + o] + up, LEN.x, LEN.y, Vector3(s * .9, -.8, -.15))
		_tgt[EL + o] = r[0]; _tgt[WL + o] = r[1]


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
	if state == "lying" or state == "rising":
		_pose_rise()
		return
	if _hands_up > .5:
		_ph += dt * PI * _sp / .42
		_pose_plead()
		return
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
	var G: Dictionary = GAIT[kind]
	var run := clampf((v - 1.3) / 2.2, 0, 1)
	var mv := smoothstep(.05, .5, v)
	var stride := clampf(G.s0 + G.s1 * v, .2, 1.2)
	var f := _ph
	_ph += dt * PI * v / stride
	var hurtlean := -.38 * minf(1., stun * 3.) if stun > 0 else 0.
	var pc: float = G.lean + G.run * run + sin(_t * 2.1) * .022 + absf(sin(f)) * .05 * mv + hurtlean
	var a := 0.0
	var k := 1.0 - _atk / _atk_t
	if _atk > 0:
		a = smoothstep(0, .42, k) if k < .42 else 1.0
		pc += -.24 * a if k < .42 else (.55 if kind != "brute" else .80) * smoothstep(.42, .58, k) * (1. - smoothstep(.7, 1., k))
	var yc := sin(f) * (.30 if kind != "nurse" else .12) * mv
	var hip := Vector3(sin(f) * float(G.sway) * mv + sin(_t * .9) * .02 * (1. - mv), G.hip - .05 * run + .022 * cos(f * 2) * mv - .035 * mv * maxf(0., sin(f) * (1. if _drag else -1.)) * G.lame, 0)
	var face: Basis = eu.call(-.10 + .10 * sin(_t * 1.1) - .02 * run, _twitch, _arms * .5 + _twitch * .8)
	match kind:
		"nurse": face = eu.call(.02, _twitch * .5, .42 * signf(sin(_t * 1.9 + _arms * 8.)) + _twitch * .5) # the head jerks from one shoulder to the other
		"patient": face = eu.call(.10 + .16 * absf(sin(f)) * mv, .22 * sin(f) * mv + _twitch * .3, .30 * sin(f - .7) * (.25 + mv)) # too heavy for the neck
		"brute": face = eu.call(.12, sin(_t * .7) * .12 + _twitch * .15, .05 * sin(f))
	_torso(hip, eu.call(.06 + .22 * run, -yc * .4, 0), eu.call(pc, yc, _arms * .25 + sin(f - .5) * float(G.roll) * mv + (.35 * _arms if stun > 0 else 0.)), face)
	for s: float in [1., -1.]:
		var o := 0 if s > 0 else 3
		var q := 0 if s > 0 else 4
		var p := f + (0. if s > 0 else PI)
		var lame: bool = _drag == (s > 0) and G.lame > 0.
		var lift := maxf(0, -sin(p)) * (float(G.lift) + .24 * run) * (.22 if lame else 1.) * mv
		if dt > 0. and mv > .3:
			if _up[q / 4] and sin(p) >= 0.: _footfall(q)
			_up[q / 4] = sin(p) < 0.
		var ank := Vector3(s * (float(G.wide) + .03 * (1. - mv)) + hip.x * .3, .09 + lift, stride * .5 * cos(p) * mv - .03 - .06 * run + (1. - mv) * s * .07)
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
		match kind:
			"nurse": # the needle is always ready
				if s < 0: c = Vector3(s * .10, .10 + .03 * sin(_t * 3.1), .19 + .02 * sin(_t * 7.)).lerp(Vector3(-s * .03, .14, .30), _reach)
				else: c = hang.lerp(Vector3(-s * .02, .02 + .08 * sin(w1), .44), _reach * .8) + Vector3(0, .05 * absf(_twitch), .05 * absf(_twitch))
			"patient": # feels its way, both hands out and scrabbling
				c = hang.lerp(Vector3(s * .02 + .09 * sin(w1 * .7), -.14 + .15 * sin(p + .6), .40 + .16 * cos(p + .6)), .25 + .75 * maxf(mv, _reach))
			"brute": # arms held off the body by their own bulk
				c = Vector3(s * (.24 + .03 * sin(_t * .8 + s)), -.40 + .04 * absf(sin(f)) * mv, .10 - sw * .8).lerp(Vector3(s * .20, -.16, .40), _reach * .55)
		c += Vector3(sin(_t * 9.7 + s * 2.) * .008, sin(_t * 8.3 + s) * .010, 0) # shaking
		if stun > 0: c = c.lerp(Vector3(s * .40, -.06, -.02), minf(1., stun * 2.4)) # thrown open by the hit
		if _atk > 0:
			var lead := _side * s > 0
			var wind := Vector3(s * .30, .36, -.02) if lead else Vector3(s * .22, .10, .18)
			var rake := Vector3(-s * .20, -.26, .55) if lead else Vector3(-s * .05, -.12, .44)
			var from := .38 if lead else .46
			var till := .56 if lead else .68
			match kind:
				"nurse":
					wind = Vector3(s * .17, .33, .04) if s < 0 else Vector3(s * .05, .02, .34)
					rake = Vector3(-s * .12, -.02, .58) if s < 0 else Vector3(s * .02, .0, .50)
					from = .40; till = .52
				"patient":
					wind = Vector3(s * .32, .14, .12); rake = Vector3(-s * .02, -.06, .58); from = .36; till = .52
				"brute":
					wind = Vector3(s * .09, .54, .02); rake = Vector3(s * .06, -.38, .50); from = .42; till = .56
			c = c.lerp(wind.lerp(rake, smoothstep(from, till, k)), a * (1. - smoothstep(.80, 1., k)))
		r = _ik(T[SL + o], T[SL + o] + c, LEN.x, LEN.y, Vector3(s * .55, -.60, -.55))
		T[EL + o] = r[0]; T[WL + o] = r[1]


## how each of them walks: lean, extra lean at speed, feet apart, lift of the foot, step length (standing, per m/s), side sway, roll of the chest, height of the hips, lag of the drawn up foot
const GAIT := {
	crew = {lean = .40, run = .20, wide = .11, lift = .07, s0 = .32, s1 = .25, sway = .046, roll = .15, hip = .900, lame = 1.}, nurse = {lean = .12, run = .08, wide = .060, lift = .040, s0 = .24, s1 = .13, sway = .022, roll = .04, hip = .915, lame = 0.},
	patient = {lean = .72, run = .16, wide = .10, lift = .10, s0 = .36, s1 = .24, sway = .040, roll = .20, hip = .850, lame = 0.}, brute = {lean = .22, run = .05, wide = .170, lift = .13, s0 = .44, s1 = .24, sway = .080, roll = .13, hip = .890, lame = 0.}}
var _up := [false, false]


## a foot comes down
func _footfall(i: int) -> void:
	var at := P[AL + i]
	at.y = .03
	if at.distance_squared_to(Game.player.global_position) > 420.: return
	match kind:
		"crew": Game.play("stepl%d" % (randi() % 4), at, -9., randf_range(.80, .92))
		"nurse": Game.play("bare%d" % (randi() % 4), at, -11., randf_range(1.05, 1.2))
		"patient": Game.play("bare%d" % (randi() % 4), at, -7., randf_range(.88, 1.05))
		"brute":
			Game.play("stomp%d" % (randi() % 3), at, 1., randf_range(.92, 1.08))
			Game.player.jolt(clampf(1.4 - at.distance_to(Game.player.global_position) / 6., 0., 1.) * .5)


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
		P[i] = global_position + b * _loc[i] * S + _fo[i]
	# bones keep their length however hard the joints are thrown about
	for c: Array in [[NK, HD, .191], [SL, EL, LEN.x], [EL, WL, LEN.y], [SR, ER, LEN.x], [ER, WR, LEN.y], [HL, KL, LEN.z], [KL, AL, LEN.w], [HR, KR, LEN.z], [KR, AR, LEN.w]]:
		var d := P[c[1]] - P[c[0]]
		if d.length() > .01:
			P[c[1]] = P[c[0]] + d.normalized() * float(c[2]) * S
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
			_w[4] = Transform3D(_q[4] * S, P[NK] + _q[3] * (JAW - REST[NK]) * S)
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
		_w[b] = Transform3D(_q[b] * S, P[d[0]])
	for b: int in _loose:
		_from_body(b)
	_push()


func _from_body(b: int) -> void:
	var r: RigidBody3D = body[b]
	var x := r.global_transform
	_q[b] = x.basis
	x.basis *= S
	_w[b] = x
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
		if S != 1.: skel.set_bone_pose_scale(b, Vector3.ONE * S)
	# a tight box, torn off parts included, so far ones can be drawn simpler and hidden ones not at all
	var lo := P[0]
	var hi := P[0]
	for i in range(1, 18):
		lo = lo.min(P[i]); hi = hi.max(P[i])
	var m := Vector3.ONE * .42 * S
	_mesh.custom_aabb = AABB(lo - o - m, hi - lo + m * 2.)
	_shade.custom_aabb = _mesh.custom_aabb


# ------------------------------------------------------------------ ragdoll
func _make_body(b: int) -> RigidBody3D:
	var spec: Array = RB[b]
	var pivot := REST[BONE[b][0]]
	var r := RigidBody3D.new()
	r.mass = float(spec[0]) * S * S * S
	r.collision_layer = 32; r.collision_mask = 2 | 32 | 64
	r.angular_damp = 2.6; r.linear_damp = 0.12
	r.continuous_cd = true
	var pm := PhysicsMaterial.new(); pm.friction = 1.0; pm.bounce = 0.0; r.physics_material_override = pm
	for s: Array in spec[1]:
		var c := CollisionShape3D.new()
		var d: Vector3 = s[1] - s[0]
		var rr: float = float(s[2]) * (1.35 if b == 3 and kind != "crew" and d.length() < .001 else girth)
		if d.length() < .001:
			var q := SphereShape3D.new(); q.radius = rr * S; c.shape = q
		else:
			var q := CapsuleShape3D.new(); q.radius = rr * S; q.height = (d.length() + rr * 2.) * S; c.shape = q
			c.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		c.position = ((s[0] + s[1]) * .5 - pivot) * S
		r.add_child(c)
	r.top_level = true
	add_child(r)
	# joints are measured from the rest pose, so bodies start there and are moved afterwards
	r.global_transform = Transform3D(Basis(), pivot * S + Vector3(0, -40, 0))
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
	j.global_transform = Transform3D(B, at * S + Vector3(0, -40, 0))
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
	begged = state == "still" or state == "calm"
	if has_meta("dana"): Game.story.dana_shot()
	if known and not Game.story.truth: reveal(false)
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
			_q[b] = x.basis
			x.basis *= S
			_w[b] = x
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
	if al < -1.9 or al > far + 1.9 or mid.length_squared() - al * al > 3.6:
		return {}
	var best := {}
	for b in 17:
		var r: float = BONE[b][3]
		if r <= 0. or (b == 3 and cut.has("pop")):
			continue
		r *= S * (1.32 if b == 3 and (kind == "patient" or kind == "brute") else girth)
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


## parts of a body on the floor, for doors to bump into
func floor_points() -> Array[Vector3]:
	var o: Array[Vector3] = []
	for b in RAG:
		if body.has(b): o.append((body[b] as RigidBody3D).global_position)
	return o


func _doze_off() -> void:
	_asleep = true
	for b: int in body:
		var r: RigidBody3D = body[b]
		r.contact_monitor = false
		r.freeze = true


func _stir() -> void:
	if not dead: return
	_still = 0.
	if _asleep:
		_asleep = false
		for b: int in body: (body[b] as RigidBody3D).freeze = false


func hit(h: Dictionary, at: Vector3, dir: Vector3, dmg: float, force: float) -> void:
	_stir()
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
				if was or randf() < .55: pop(dir)
				else: sever(part, dir, force)
			else:
				sever(part, dir, force)
	if part == "torso":
		limb.torso -= dmg
	if was:
		if limb.torso <= 0: halve(dir, force * .5)
		return
	hp -= dmg * (3.7 if head else 1. if part == "torso" else .55)
	stun = maxf(stun, clampf(force * .045, .1, .5) * (.3 if kind == "brute" else 1.))
	if force > (5. if kind != "brute" else 14.):
		_atk = 0.
	wake()
	if hp <= 0:
		if head and not cut.has("pop") and not cut.has("head"):
			if randf() < .55: pop(dir)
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
	_mesh.mesh = Lib.split_mesh(mesh_name())
	_shade.mesh = Lib.split_mesh(mesh_name() + "_lo")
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
	_send_cuts()


func _send_cuts() -> void:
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
	var wide := (1.75 if part == "head" else 1.38) if kind == "brute" else 1.
	_cut_at(centre, c[4] * wide)
	_stump(up, centre - axis * float(c[4]) * wide * .80, axis, c[5] * wide)
	_stump(first, centre + axis * float(c[4]) * wide * .80, -axis, c[5] * wide)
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


func pop(dir: Vector3) -> void: # the skull bursts; jaw and neck stay on
	if cut.has("pop") or _cl.size() >= 10:
		return
	cut.pop = true
	Game.slow(.34)
	var sk: Array = SKULL[kind]
	_popped = _cl.size()
	if known: _cut_at(Vector3(0, 1.725, -.012), .168)
	else: _cut_at(sk[0], sk[1])
	_stump(3, Vector3(0, sk[2], -.010), Vector3.UP, sk[3])
	_spurts.append({b = 3, p = Vector3(0, 1.61, 0) - REST[NK], d = Vector3.UP, t = 7.5, a = 1.8, n = 0.})
	var at := _w[3] * (Vector3(0, 1.69, 0) - REST[NK])
	Game.fx.gush(at, dir, 1.6)
	Game.fx.gibs(at, dir, 20, 13, 4.4)
	Game.play("gib%d" % (randi() % 3), at, 6., randf_range(.8, .95))
	hp = minf(hp, 0.)


# ------------------------------------------------------------------ thinking
func wake() -> void:
	if state == "lying":
		rise()
		return
	if state != "idle" and state != "calm":
		return
	state = "hunt"
	_calm = 0.; _hands_up = 0.; _hold = 0.
	stun = maxf(stun, .2)
	say("attack%d" % (randi() % 3), 0.)


## a noise nearby: whoever lies down gets up a little later, whoever stands comes
func hear(_at: Vector3) -> void:
	if state == "idle" or (state == "lying" and randf() < .7):
		await get_tree().create_timer(randf_range(.25, 1.6), false).timeout
		if not dead: wake()


func _notice(dt: float, dist: float) -> void:
	var pl: Player = Game.player
	if pl.dead or not pl.control: return
	var reach := (8.5 if pl.torch.visible else 5.) * (1. - .45 * pl.crouch)
	if state == "lying": reach = _doze * 3.2
	if dist > reach: return
	if dist > 1.2 and Game.ray(P[HD] + Vector3.UP * .1, pl.cam.global_position, 1 | 64): return
	_seen += dt * (2.2 - dist / reach)
	if _seen > .55: wake()


## pushed off with both hands
func shoved(dir: Vector3) -> void:
	velocity = dir * 4.2 / (S * S)
	stun = maxf(stun, .95 if S < 1.1 else .35); _atk = 0.; _cool = .6
	for i in [NK, HD, SL, SR]: _fv[i] += dir * 3.2 + Vector3.UP * .4
	for i in [WL, WR, EL, ER]: _fv[i] -= dir * 1.5
	say("pain%d" % (randi() % 3), -3.)


## a load of shot: every ball that landed, all at once
func blasted(l: Array, fwd: Vector3) -> void:
	_stir()
	var was := dead
	var near: float = clampf(1.25 - float(l[0].far) / 13., .25, 1.)
	var sum := {}
	var mid := Vector3.ZERO
	for h: Dictionary in l:
		var part := PART[h.bone]
		sum[part] = float(sum.get(part, 0.)) + 27. * near
		mid += h.at
	mid /= l.size()
	var force := 1.9 * l.size() * lerpf(.6, 1., near)
	for i in l.size():
		var h: Dictionary = l[i]
		if i < 6:
			_wound(h.at, h.bone, randf_range(.017, .030))
			if i % 2 == 0: _wound(h.at + h.dir * float(h.thick), h.bone, randf_range(.028, .050))
		if i < 3: Game.fx.wound(h.at, h.dir, h.at + h.dir * float(h.thick), 1.)
		if dead:
			var r: RigidBody3D = body[_rb_of(h.bone)]
			r.apply_impulse(h.dir * minf(r.mass, 6.) * .8 * near, h.at - r.global_position)
	Game.fx.gush(mid, fwd, .45 + .10 * l.size() * near)
	Game.fx.gibs(mid + fwd * .15, fwd, int(1.6 * l.size() * near), 2, 4.6)
	Game.play("flesh%d" % (randi() % 5), mid, 4., randf_range(.7, .85))
	Game.play("gib%d" % (randi() % 3), mid, 1., randf_range(.95, 1.15))
	_bloody = minf(.62, _bloody + .025 * l.size())
	mat.set_shader_parameter("bloody", _bloody)
	if not dead:
		for i in [NK, HD, SL, SR, HC]: _fv[i] += fwd * force * .45
		for i in [WL, WR, EL, ER]: _fv[i] -= fwd * force * .30 + Vector3(randfn(0, 1.4), 0, randfn(0, 1.4))
		velocity += fwd * force * .30 / (S * S)
		_atk = 0.
	for part: String in sum:
		var d: float = sum[part]
		if part == "torso":
			limb.torso -= d
			hp -= d
		else:
			hp -= d * (3. if part == "head" else .6)
			if cut.has(part) or part == "head" and cut.has("pop"): continue
			limb[part] -= d
			if limb[part] <= 0.:
				if part == "head": pop(fwd)
				else: sever(part, fwd, force * .7)
	if was:
		if limb.torso <= 0.: halve(fwd, force * .35)
		return
	stun = maxf(stun, .7 if kind != "brute" else .34)
	wake()
	if state == "rising": hp -= 20.
	if hp <= 0.:
		die(fwd, minf(force, 13.), int(l[0].bone))
		if limb.torso <= 0. and near > .55: halve(fwd, minf(force, 9.) * .7)
		elif float(sum.get("torso", 0.)) > 60.: spill(fwd)
	else: say("pain%d" % (randi() % 3), 1.)


## hands up. These never attack
func plead() -> void:
	state = "still"
	_hands_up = 1.
	speed = 0.
	if not P.is_empty(): _settle()


## the next step on the way to the player
func _way(dt: float, to: Vector3) -> Vector3:
	_path_t -= dt
	if _path_t <= 0:
		_path_t = randf_range(.18, .3)
		_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, Game.player.global_position, true)
	for p in _path:
		var e := p - global_position
		e.y = 0
		if e.length() > .30: return e.normalized()
	return to.normalized()


func _physics_process(dt: float) -> void:
	_t += dt
	if dead:
		if _asleep: return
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
		if _still > 4. and not _asleep and _spurts.all(func(q: Dictionary) -> bool: return q.t <= 0.): _doze_off()
		return
	stun = maxf(0., stun - dt)
	var pl: Player = Game.player
	var to := pl.global_position - global_position
	to.y = 0
	var dist := to.length()
	var want := Vector3.ZERO
	match state:
		"idle", "lying":
			_notice(dt, dist)
			if state == "idle": yaw += sin(_t * .37 + _arms * 9.) * dt * .25
		"rising":
			_st += dt * (1.35 if kind == "patient" else 1.) * (.15 if stun > 0. else 1.)
			if _st >= float(_script[-1][0]):
				state = "hunt"; _rate = 9.
				_shape.disabled = false
				say("attack%d" % (randi() % 3), 0.)
		"still", "calm":
			var near := 1.10 if friend else 1.9
			var close := dist < (3.4 if state == "still" else near)
			_kneel = move_toward(_kneel, 1. if (close or _kneel > .3) and not stand else 0., dt * (.75 if not stand else .62))
			if dist < 7.: yaw += clampf(angle_difference(yaw, atan2(to.x, to.z)), -1., 1.) * minf(1., dt * 3.)
			if state == "calm" and dist < 1.9: _hands_up = 1.
			if walk_to != Vector3.INF:
				var w := walk_to - global_position; w.y = 0.
				_kneel = 0.
				if w.length() > .15: want = w.normalized() * .55
				else: walk_to = Vector3.INF
			if state == "calm": _hold = move_toward(_hold, 1. if _kneel > .9 and dist < 1.5 or stand and dist < 1.7 else 0., dt * .8)
			_voice -= dt
			if _voice < 0. and dist < 6.:
				_voice = randf_range(3., 6.); Game.story.pleads(self)
	_mist_t -= dt
	if _mist_t < 0.: # warm breath in the cold
		_mist_t = randf_range(2.4, 3.6) * (.45 if state == "hunt" else 1.)
		if dist < 8. and not cut.has("head") and not cut.has("pop") and global_position.z > -53.:
			var out := (P[HD] - P[NK]).normalized() * .02 + Vector3(sin(yaw), -.22, cos(yaw))
			Game.fx.breath(P[HD] + out * .13, out, .9)
			if kind in ["crew", "brute"] and dist < 5. and not _mouth.playing: say("mask%d" % (randi() % 2), -12.) # listen: the dead do not breathe through a filter
	if state == "hunt" and not pl.dead:
		if pl.quiet > 3.2 and dist < 9. and stun <= 0.: # whoever sits down and does nothing is left alone
			_calm += dt
			if _calm > randf_range(.8, 2.6):
				state = "calm"; _hands_up = 0.; _atk = 0.; _reach = 0.
				Game.story.calmed(self)
		else: _calm = 0.
		if not crawl:
			_rate = move_toward(_rate, 20., dt * 14.)
		var dir := _way(dt, to)
		var aim := atan2(to.x, to.z) if dist < 1.7 else atan2(dir.x, dir.z)
		var turn := angle_difference(yaw, aim)
		yaw += clampf(turn, -1, 1) * minf(1., dt * 6.5)
		var arm := 1.12 if crawl else 1.28 * S
		var v := .8 if crawl else speed
		if stun > 0: v *= .08
		match kind:
			"nurse": v *= 1.55 if fposmod(_t * .85 + _arms * 3., 1.) < .66 or dist < 2.2 else .03 # goes, stops dead, goes
			"patient": v *= .85 + .3 * absf(sin(_ph))
			_: v *= .70 + .55 * absf(sin(_ph)) # lurches from step to step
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
				pl.hurt(dmg * (1. if not (cut.has("uaL") or cut.has("uaR") or cut.has("faL") or cut.has("faR")) else .55), global_position, 5.5 if kind == "brute" else 1.2)
				if kind == "nurse": Game.story.dose()
		elif dist < arm and stun <= 0 and _cool <= 0 and absf(turn) < .7:
			_atk_t = randf_range(.72, .9) * float({nurse = .80, patient = .84, brute = 1.45}.get(kind, 1.))
			_atk = _atk_t
			_cool = _atk_t + randf_range(.25, .7)
			_side = -1. if cut.has("uaL") or cut.has("faL") else 1. if cut.has("uaR") or cut.has("faR") else signf(randf() - .5)
			if kind == "patient": velocity += to.normalized() * 1.9 # throws itself at you
			say("attack%d" % (randi() % 3), 0.)
		_voice -= dt
		if _voice < 0:
			_voice = randf_range(2.4, 5.5)
			if not _mouth.playing:
				say("growl%d" % (randi() % 4), -2.)
	if state == "calm" and _kneel < .1 and dist > (1.05 if friend else 1.75) and (friend or not stand): want = _way(dt, to) * .85 # comes over slowly, hands low
	velocity = velocity.lerp(want, 1. - exp(-7. * dt))
	velocity.y = 0
	var was := global_position
	if state != "lying" and state != "rising":
		move_and_slide()
		if dist < 14.:
			for p in Game.level.props:
				var out := p.leaned_on(global_position, .27 * S, velocity, dt)
				if out != Vector3.ZERO: move_and_collide(out)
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
