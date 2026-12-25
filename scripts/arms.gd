class_name Arms
extends Node3D
## Both guns and the two hands that work them. Sits under the camera; its origin is the trigger of the gun in hand.

# hip/aim: where the gun sits in view. wrist: the gun kicks around here, not around its middle. el: where the left forearm runs to
const G := {
	pistol = {hip = Vector3(.098, -.152, -.425), aim = Vector3(0, -.0700, -.375), tip = 0., wrist = Vector3(.004, -.040, .085), mouth = Vector3(0, .0475, -.165), el = Vector3(-.27, -.42, .02)},
	shotgun = {hip = Vector3(.104, -.166, -.360), aim = Vector3(0, -.0838, -.300), tip = .0118, wrist = Vector3(0, -.010, .330), mouth = Vector3(0, .0540, -.575), el = Vector3(-.20, -.50, -.10)},
}
const WELL := Vector3(0, -.9723, .2337) # the way the magazine slides out
const TRAVEL := .037
const PUMP := .062
const RELOAD := 1.62
const RACK := .92
const SHELL := .68 # seconds for one shell

var pl: Player
var hand_r := Hand.new()
var hand_l := Hand.new()
var mat: ShaderMaterial
var parts := {}
var flash_t := 0.0
var blood := 0.0
var bare := false ## the gun is on the floor for good
var joined := 0.0 ## how firmly you hold on to somebody
var _friend: Monster
var _seq := "" # what the hands are busy with
var _t := 0.0
var _empty := false
var _done := {}
var _len := 0.0
var _from := Transform3D() # where the left hand was when the sequence began
var _p := Vector3.ZERO # springs: recoil shove, recoil turn, sway, and the slow follow of the whole gun
var _pv := Vector3.ZERO
var _r := Vector3.ZERO
var _rv := Vector3.ZERO
var _s := Vector3.ZERO
var _sv := Vector3.ZERO
var _look := Vector2.ZERO
var _since := 9.0
var _pull := 0.0
var _locked := false
var _rack := 0.0
var _fore := 0.0 # how far back the pump is
var _wall := 0.0
var _run := 0.0
var _raise := 0.0
var _hold := 1.0
var _tilt := 0.0
var _next := ""
var _known := {}
var _stop := false
var _again := false
var _phase := ""
var _pt := 0.0
var _model := {}
var _flash: Node3D
var _light: OmniLight3D
var _key: OmniLight3D
var _rim: OmniLight3D
var _cam_l := Vector3(-.27, -.42, .02)
var _lift := 0.0
var _cam_r := Vector3(.25, -.40, .04)
var _er := Vector3(.25, -.40, .04)
var _belt := Transform3D(Basis(Vector3(0, .30, -.954), Vector3(-1, 0, 0), Vector3(0, .954, .30)), Vector3(-.13, -.47, -.20))
var _f := {}
var _g := {}
var _roll: Node3D
var _radio: Node3D
var _wrap: MeshInstance3D # the bandage on the left forearm, stays there once it is on
var _wrap_mat: ShaderMaterial
var _strip: MeshInstance3D
var _strip_mesh := ImmediateMesh.new()


func _init(p: Player) -> void:
	pl = p


func _ready() -> void:
	for n: String in G:
		var g: Node3D = load("res://assets/mesh/%s.glb" % n).instantiate()
		add_child(g)
		_view(g)
		_model[n] = g
		var pre := "" if n == "pistol" else "s_"
		for q in ["slide", "barrel", "frame", "trigger", "hammer", "mag", "pump", "bolt", "lift", "shell"]:
			var o := g.find_child(q, true, false)
			if o: parts[pre + q] = o
	_model.shotgun.visible = false
	parts.s_shell.visible = false
	mat = Lib.shader_mat("hands", {tex = Lib.tex("flesh"), tex_n = Lib.tex("flesh_n")})
	add_child(hand_r); add_child(hand_l)
	hand_r.setup(false, mat); hand_l.setup(true, mat)
	for n in ["grip", "pull", "release", "support", "mag", "rack", "pump", "shell", "radio", "roll", "open", "loose", "fist"]:
		_f[n] = Hand.fingers(n)
		if Hand.data().poses[n].has("pos"):
			_g[n] = Hand.grip(n)
	var off: PackedFloat32Array = _f.grip.duplicate() # finger off the trigger, straight along the frame
	off[0] = .06; off[1] = .20; off[2] = .22; off[3] = .10
	_f.safe = off
	_f.flat = PackedFloat32Array([.15, -.06, .08, .05, .03, -.10, .08, .05, -.09, -.06, .10, .06, -.20, .0, .12, .08, .30, -.15, .02, .0]) # a push with the whole palm
	_f.clasp = _f.flat.duplicate() # round another hand
	for i in 16: _f.clasp[i] = [.02, .42, .50, .28][i % 4]
	_f.clasp[16] = .10; _f.clasp[17] = .22; _f.clasp[18] = .18; _f.clasp[19] = .20
	_f.push = _f.shell.duplicate() # the thumb follows the shell in
	_f.push[17] = -.05; _f.push[18] = .05; _f.push[19] = .10
	# light that only the arms see, so they read in the dark without lighting the room
	_key = _lamp(Vector3(-.35, .42, .10), Color(1, .93, .84))
	_rim = _lamp(Vector3(.42, .16, -.75), Color(.62, .80, 1))
	_flash = Node3D.new()
	add_child(_flash)
	for i in 3:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(.24, .24) if i == 0 else Vector2(.34, .15)
		q.mesh = qm
		if i > 0:
			q.position.z = -.13
			q.rotation = Vector3(0, PI / 2, 0) if i == 1 else Vector3(-PI / 2, 0, PI / 2)
		var m := StandardMaterial3D.new()
		m.albedo_texture = Lib.tex("flash%d" % i); m.albedo_color = Color(9, 6.4, 4.0)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = i == 0
		q.material_override = m; q.layers = 4; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flash.add_child(q)
	_flash.visible = false
	_light = OmniLight3D.new()
	_light.light_color = Color(1, .74, .42); _light.omni_range = 12; _light.light_energy = 0; _light.shadow_enabled = true; _light.light_volumetric_fog_energy = 1.2
	add_child(_light)
	_extras()
	_show("pistol")


func _view(n: Node3D) -> void: # drawn with the hands: own lights, no shadows
	for m in Lib.dress(n):
		m.layers = 4
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _lamp(at: Vector3, c: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_cull_mask = 4; l.omni_range = 2.2; l.light_color = c; l.position = at; l.light_volumetric_fog_energy = 0; l.light_specular = 1.6; l.light_size = .10
	get_parent().add_child.call_deferred(l)
	return l


func _show(g: String) -> void:
	for n: String in _model: _model[n].visible = n == g and not bare
	_flash.position = G[pl.gun].mouth
	_light.position = _flash.position + Vector3(0, .003, -.155)


## the bandage: a strip wound round the forearm, cut to the shape of the arm itself, and the roll it comes from
func _extras() -> void:
	_wrap_mat = Lib.shader_mat("bandage", {tex = Lib.tex("fabric_a"), tex_n = Lib.tex("cloth_n"), progress = 0.})
	var a := Lib.mesh("hand_l").surface_get_arrays(0)
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	const N := 48; const Z0 := .055; const DZ := .010; const ROWS := 16
	var rad := PackedFloat32Array(); rad.resize(N * ROWS)
	for v in p:
		var r := int((v.z - Z0) / DZ + .5)
		if r < 0 or r >= ROWS: continue
		var k := posmod(int(atan2(v.x, v.y) / TAU * N + .5), N)
		rad[r * N + k] = maxf(rad[r * N + k], Vector2(v.x, v.y).length())
	for r in ROWS: # fill the gaps from the neighbours
		for _i in 3:
			for k in N:
				if rad[r * N + k] == 0.: rad[r * N + k] = maxf(rad[r * N + posmod(k - 1, N)], rad[r * N + (k + 1) % N])
	var at := func(turn: float, z: float, lift: float) -> Vector3:
		var k := turn * N; var i := floori(k); var y := clampf((z - Z0) / DZ, 0., ROWS - 1.01); var j := int(y)
		var q := lerpf(lerpf(rad[j * N + posmod(i, N)], rad[j * N + posmod(i + 1, N)], k - i), lerpf(rad[(j + 1) * N + posmod(i, N)], rad[(j + 1) * N + posmod(i + 1, N)], k - i), y - j) + lift
		return Vector3(sin(turn * TAU) * q, cos(turn * TAU) * q, z)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const TURNS := 5; const W := .046
	for i in TURNS * N + 1:
		var u := float(i) / N
		var z := .078 + .017 * u + sin(u * 9.) * .002
		for j in 5:
			var e := j / 4.
			st.set_uv(Vector2(u * .45, e * .11)); st.set_uv2(Vector2(u, e))
			st.add_vertex(at.call(u, z + (e - .5) * W, .0016 + u * .0011 + (.0008 if j > 0 and j < 4 else 0.)))
	for i in TURNS * N:
		for j in 4:
			var o := i * 5 + j
			for q in [o, o + 1, o + 5, o + 1, o + 6, o + 5]: st.add_index(q)
	st.generate_normals(); st.generate_tangents()
	_wrap = MeshInstance3D.new()
	_wrap.mesh = st.commit(); _wrap.material_override = _wrap_mat; _wrap.visible = false
	hand_l.add_child(_wrap)
	_roll = Node3D.new()
	var c := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = .0215; cm.bottom_radius = .0215; cm.height = .046; cm.rings = 1
	c.mesh = cm; c.rotation.z = PI / 2; c.material_override = Lib.flat(Color(.62, .60, .53), .95)
	_roll.add_child(c)
	add_child(_roll)
	_strip = MeshInstance3D.new(); _strip.mesh = _strip_mesh
	var sm := Lib.flat(Color(.62, .60, .53), .95); sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_strip.material_override = sm
	add_child(_strip)
	_radio = Level.prop_mesh("radio")
	add_child(_radio)
	for n: Node3D in [_wrap, _roll, _strip, _radio]:
		n.visible = false
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
			m.layers = 4; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


# ------------------------------------------------------------------ what the player asks for
func busy(hard := false) -> bool: ## hard: cannot be interrupted either
	return _seq != "" and not (hard and _seq == "load")


func steady() -> bool: ## may look down the sights
	return not bare and (_seq == "" or _seq == "pump")


func hurry() -> void:
	if _seq == "load": _stop = true
	elif _seq == "pump" and _t > .20: _again = true


func swap(g: String) -> void:
	_next = g
	_start("swap", 9.)


func shove() -> void:
	_start("shove", .52)


func bandage() -> void:
	_start("bandage", 3.25)
	_wrap_mat.set_shader_parameter("progress", 0.)
	_wrap_mat.set_shader_parameter("stain", 0.)


func lay_down() -> void:
	_start("lay", 4.4)


## the gun goes to the floor, and your hand into somebody else's
func take_hand(m: Monster) -> void:
	_friend = m
	_start("take", 9.)


func look_at_radio() -> void:
	_start("radio", 6.2)


func flash(on: bool) -> void:
	_flash.visible = on


## everything the hands can ever hold, on screen at once, so nothing has to be built in the middle of a fight
func show_all(on: bool) -> void:
	for o: Node3D in [_model.pistol, _model.shotgun, parts.s_shell, _wrap, _roll, _radio, _strip]: o.visible = on
	_wrap_mat.set_shader_parameter("progress", 9. if on else 0.)
	if on:
		transform = Transform3D(Basis(), Vector3(0, -.12, -.7))
		_strip_mesh.clear_surfaces(); _strip_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: Vector3 in [Vector3.ZERO, Vector3(.05, 0, 0), Vector3(0, .05, 0)]: _strip_mesh.surface_set_normal(Vector3.BACK); _strip_mesh.surface_add_vertex(q)
		_strip_mesh.surface_end()
	else: _show(pl.gun)


func muzzle() -> Vector3:
	return global_transform * (G[pl.gun].mouth + Vector3(0, 0, -.035))


func draw(g := "pistol") -> void:
	_show(g)
	_known[g] = true
	_raise = 0.
	_start("draw", 1.30) if g == "pistol" else _start("cock", 1.05)


func reload(empty: bool) -> void:
	_empty = empty
	if pl.gun == "pistol": _start("reload", RELOAD + (RACK - .22 if empty else 0.))
	else:
		_stop = false; _phase = "in"; _pt = 0.
		_start("load", 99.)


func _start(s: String, len_: float) -> void:
	_seq = s; _t = 0.; _len = len_; _done = {}
	_from = hand_l.palm
	_again = false


func fired(last: bool, k: float) -> void:
	_since = 0.
	flash_t = 1.
	_flash.rotation.z = randf() * TAU
	if pl.gun == "pistol":
		_locked = last
		_flash.scale = Vector3.ONE * randf_range(.85, 1.35)
		_pv += Vector3(randf_range(-.06, .06), .10, .95) * k
		_rv += Vector3(randf_range(4.2, 5.2), randf_range(-.9, .9), randf_range(-1.9, 1.3)) * k
	else:
		_flash.scale = Vector3.ONE * randf_range(1.4, 1.9)
		var soft := lerpf(1., .34, pl.ads) # against the cheek the whole head goes with it
		_pv += Vector3(randf_range(-.12, .12) * soft, .30 * soft, lerpf(2.2, 1.5, pl.ads)) * k
		_rv += Vector3(randf_range(4.6, 5.6), randf_range(-1.0, 1.0), randf_range(-1.8, 1.8)) * k * soft
		if pl.tube > 0: _start("pump", .60)


func nudge(p: Vector3, r: Vector3) -> void:
	_pv += p
	_rv += r


func turn(d: Vector2) -> void:
	_look = (_look + d * .0006).limit_length(.06)


# ------------------------------------------------------------------ helpers
static func ease5(k: float) -> float: # how a hand really starts and stops
	k = clampf(k, 0, 1)
	return k * k * k * (10. - 15. * k + 6. * k * k)


static func _go(a: Transform3D, b: Transform3D, k: float, arc := Vector3.ZERO) -> Transform3D:
	k = ease5(k)
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), k)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, k) + arc * 4. * k * (1. - k))


static func _keys(track: Array, t: float, which: int) -> Vector3: # smooth curve through [time, position, turn] keys
	var i := 0
	while i < track.size() - 2 and t > track[i + 1][0]:
		i += 1
	var a: Array = track[i]
	var b: Array = track[i + 1]
	var pre: Array = track[maxi(0, i - 1)]
	var post: Array = track[mini(track.size() - 1, i + 2)]
	return (a[which] as Vector3).cubic_interpolate_in_time(b[which], pre[which], post[which], clampf((t - a[0]) / (b[0] - a[0]), 0, 1), b[0] - a[0], pre[0] - a[0], post[0] - a[0])


static func _facing(fingers: Vector3, back: Vector3) -> Basis: # a hand whose fingers point there and whose back faces there
	var z := -fingers.normalized()
	var x := back.cross(z).normalized()
	return Basis(x, z.cross(x), z)


func _at(t: float, what: String) -> bool: # true once, when the sequence passes t
	if _t < t or _done.has(what):
		return false
	_done[what] = true
	return true


# ------------------------------------------------------------------ every frame
func update(dt: float) -> void:
	_since += dt
	flash_t = maxf(0., flash_t - dt * (15. if pl.gun == "pistol" else 11.))
	_flash.visible = flash_t > .2
	_light.light_energy = (9. if pl.gun == "pistol" else 19.) * flash_t * flash_t
	var bright := .30 + (.42 if pl.torch.visible else 0.) + .55 * smoothstep(3.2, .6, pl.global_position.distance_to(Vector3(1.75, 0, .45)))
	_key.light_energy = lerpf(_key.light_energy, 1.15 * bright, 1. - exp(-5. * dt)); _rim.light_energy = _key.light_energy * .8
	_key.light_specular = 1.6 if pl.gun == "pistol" else .45; _rim.light_specular = 1.6 if pl.gun == "pistol" else .7
	if _seq != "":
		_t += dt
		_pt += dt
	_look = _look.lerp(Vector2.ZERO, 1. - exp(-10. * dt))
	# springs in small steps so they behave the same at any frame rate
	var n := maxi(1, ceili(dt / .005))
	var h := dt / n
	var want := Vector3(-_look.y * 2.2, -_look.x * 2.8, -_look.x * 1.7)
	var slow := 1. if pl.gun == "pistol" else .62 # a long gun is heavy: it swings and settles more slowly
	for i in n:
		_pv += (-_p * 420. * slow - _pv * 21.) * h; _p += _pv * h
		_rv += (-_r * Vector3(300, 260, 240) * slow - _rv * Vector3(16, 15, 13)) * h; _r += _rv * h
		_sv += ((want - _s) * 170. * slow - _sv * 17. * sqrt(slow)) * h; _s += _sv * h
	var v := pl.velocity.length()
	_run = lerpf(_run, clampf((v - 3.2) / 1.1, 0, 1) if _seq == "" else 0., 1. - exp(-9. * dt))
	_hold = 0. if bare or _seq in ["bandage", "lay", "radio", "take"] and _t < _len - .45 or _seq == "swap" and _next != "" else 1.
	_raise = move_toward(_raise, _hold, dt / (.44 if _hold > _raise else .34 if _seq == "swap" else .27 if _seq not in ["lay", "take"] else 1.1 if _seq == "lay" else .75))
	if _seq == "swap" and _next != "" and _raise <= 0.:
		pl.gun = _next
		_next = ""
		_show(pl.gun)
		_fore = 0.; _rack = 0.; _locked = pl.gun == "pistol" and pl.ammo == 0
		if not _known.has(pl.gun):
			_known[pl.gun] = true
			_start("cock", 1.05)
		else: _len = _t + .40
	_tilt = lerpf(_tilt, 1. if _seq == "load" and _phase in ["in", "shell"] else 0., 1. - exp(-9. * dt))
	var fwd := -pl.cam.global_basis.z
	var reach := .70 if pl.gun == "pistol" else .98
	var hit := Game.ray(pl.cam.global_position, pl.cam.global_position + fwd * reach, 1)
	_wall = lerpf(_wall, 1. - pl.cam.global_position.distance_to(hit.position) / reach if hit else 0., 1. - exp(-12. * dt))
	_place(v)
	_hands(dt)


func _track() -> Array: # how the gun itself moves in the current sequence
	const O := Vector3.ZERO
	match _seq:
		"reload":
			var tr: Array = [[0., O, O], [.17, Vector3(-.020, .022, .022), Vector3(.10, .10, -.28)], [.31, Vector3(-.040, .050, .050), Vector3(.30, .26, -.66)], [.62, Vector3(-.043, .044, .050), Vector3(.27, .24, -.60)], [.98, Vector3(-.045, .052, .055), Vector3(.33, .27, -.66)], [1.14, Vector3(-.040, .050, .050), Vector3(.26, .23, -.56)]]
			if _empty: return tr + [[1.38, Vector3(-.045, .026, .035), Vector3(.09, .30, -.30)], [1.66, Vector3(-.045, .024, .022), Vector3(.05, .30, -.26)], [1.86, Vector3(-.026, .014, .018), Vector3(.04, .14, -.12)], [_len, O, O]]
			return tr + [[1.36, Vector3(-.018, .018, .020), Vector3(.10, .08, -.22)], [_len, O, O]]
		"draw": return [[0., O, O], [.34, Vector3(-.045, .030, .030), Vector3(.10, .32, -.32)], [.78, Vector3(-.045, .026, .020), Vector3(.05, .30, -.26)], [1.02, Vector3(-.015, .010, .010), Vector3(.03, .08, -.08)], [_len, O, O]]
		"pump", "cock":
			var o := _len - .60
			var k := lerpf(1., .45, pl.ads)
			return [[0., O, O], [o + .10, O, O], [o + .23, Vector3(-.012, -.014, .030) * k, Vector3(.085, .04, -.12) * k], [o + .30, Vector3(-.010, -.010, .024) * k, Vector3(.065, .03, -.09) * k], [o + .40, Vector3(.002, .005, -.016) * k, Vector3(-.035, .0, .03) * k], [_len, O, O]]
		"shove":
			if pl.gun == "pistol": return [[0., O, O], [.09, Vector3(.040, -.015, .070), Vector3(.18, -.10, .10)], [.17, Vector3(.055, -.030, .095), Vector3(.24, -.18, .16)], [.32, Vector3(.030, -.018, .050), Vector3(.12, -.08, .08)], [_len, O, O]]
			return [[0., O, O], [.07, Vector3(-.03, .02, .06), Vector3(.12, .42, .12)], [.15, Vector3(-.135, .075, -.150), Vector3(.10, 1.02, .30)], [.24, Vector3(-.125, .070, -.120), Vector3(.10, .96, .28)], [_len, O, O]]
	return []


func _place(v: float) -> void:
	var g: Dictionary = G[pl.gun]
	var ads := pl.ads
	var b := pl.bob
	var amp := clampf(v / 2.9, 0, 1.5) * lerpf(1., .14, ads)
	var calm := lerpf(1., .28, ads)
	var now := Game.now
	var pos: Vector3 = (g.hip as Vector3).lerp(g.aim, ads)
	var rot := Vector3(.010, .030, -.035) * (1. - ads) + Vector3(g.tip, 0, 0) * ads
	# walking: the gun falls and lags behind each step
	pos += Vector3(cos(b) * .0105, -absf(sin(b + .35)) * .0135 + .006, sin(b * 2.) * .0035) * amp
	rot += Vector3(sin(b * 2. + .5) * .011, cos(b + .4) * .013, cos(b + .2) * .020) * amp
	# breathing and the small shake of real arms
	pos += Vector3(sin(now * .83) * .0014, sin(now * 1.27) * .0026, 0) * calm
	rot += Vector3(sin(now * 1.27 + .8) * .0050 + sin(now * 6.1) * .0009, sin(now * .71) * .0045 + sin(now * 5.3) * .0008, sin(now * .57) * .006) * calm
	pos += Vector3(-_s.y * -.10, _s.x * .08, 0) * lerpf(1., .3, ads)
	rot += _s * lerpf(1., .28, ads)
	# running: pulled in, muzzle down and across
	if pl.gun == "pistol": pos += Vector3(-.055, -.030, .085) * _run; rot += Vector3(-.40, .52, .22) * _run
	else: pos += Vector3(-.050, -.010, .060) * _run; rot += Vector3(-.16, .74, .20) * _run
	pos += Vector3(cos(b) * .026, -absf(sin(b)) * .030, sin(b * 2.) * .012) * _run
	rot += Vector3(sin(b * 2.) * .06, cos(b) * .10, cos(b) * .09) * _run
	pos += Vector3(-.01, -.02, .20 if pl.gun == "pistol" else .12) * _wall
	rot += (Vector3(.75, .10, 0) if pl.gun == "pistol" else Vector3(.62, .42, .10)) * _wall
	var up := 1. - ease5(_raise)
	pos += Vector3(.04, -.34, .06) * up
	rot += Vector3(-.75, .30, .35) * up
	# loading the shotgun: rolled over so the port looks at you, muzzle a little up
	var tl := ease5(_tilt) if _tilt < .98 else 1.
	pos += Vector3(-.070, .052, -.005) * tl
	rot += Vector3(.13, .34, -1.50) * tl
	var tr := _track()
	if tr: pos += _keys(tr, _t, 1); rot += _keys(tr, _t, 2)
	pos += _p
	rot += _r
	var B := Basis.from_euler(rot)
	transform = Transform3D(B, pos + g.wrist - B * (g.wrist as Vector3))


## the left hand's part in racking the slide, starting at t0
func _rack_hand(t0: float, from: Transform3D) -> Array:
	var t := _t - t0
	var on: Transform3D = _g.rack
	var sup: Transform3D = _g.support
	_rack = 0.
	if t < .28:
		return [_go(from, on, t / .28, Vector3(-.02, .045, -.02)), _f.open if t < .15 else _f.rack, 34.]
	if t < .43:
		var k := ease5((t - .28) / .13)
		_rack = TRAVEL * k
		if _at(t0 + .29, "back"):
			Game.play("slide_back", null, -4.)
			nudge(Vector3(0, 0, .10), Vector3(.9, .5, .4))
		return [Transform3D(on.basis, on.origin + Vector3(0, 0, _rack)), _f.rack, 40.]
	if _at(t0 + .43, "forward"):
		_locked = false
		Game.play("slide_fwd", null, -1.)
		nudge(Vector3(0, .05, -.34), Vector3(-1.9, .3, .5))
	var away := Transform3D(on.basis * Basis(Vector3.RIGHT, .25), on.origin + Vector3(-.018, .020, .078))
	if t < .52:
		return [_go(Transform3D(on.basis, on.origin + Vector3(0, 0, TRAVEL)), away, (t - .43) / .09), _f.open, 40.]
	return [_go(away, sup, (t - .52) / .36, Vector3(-.055, -.030, .01)), _f.open if t < .72 else _f.support, 24.]


## working the pump, starting at t0
func _pump_hand(t0: float, spent: bool) -> void:
	var t := _t - t0
	_fore = PUMP * (ease5((t - .10) / .13) if t < .29 else 1. - ease5((t - .29) / .11))
	if t < .10: _fore = 0.
	if _at(t0 + .12, "pump0"): Game.play("pump0", null, -2.)
	if _at(t0 + .20, "eject") and spent:
		Game.fx.casing(global_transform * Vector3(.022, .055, -.060), global_basis * Vector3(randf_range(1.5, 2.2), randf_range(1.0, 1.6), randf_range(-.1, .5)) + pl.velocity, true)
	if _at(t0 + .36, "pump1"):
		Game.play("pump1", null, -1.)
		nudge(Vector3(0, .02, -.22), Vector3(-.7, .1, .2))


func _on_pump() -> Transform3D:
	var p: Transform3D = _g.pump
	return Transform3D(p.basis, p.origin + Vector3(0, 0, _fore))


## one shell after another, until the tube is full or you have had enough
func _load(belt: Transform3D) -> Array:
	var hold: Transform3D = _g.shell
	var low := belt * Transform3D(Basis(), Vector3(.03, .02, 0))
	var sh: Node3D = parts.s_shell
	match _phase:
		"in":
			if _pt >= .34: _phase = "shell"; _pt -= .34
			else: return [_go(_from, low, _pt / .34, Vector3(-.05, -.02, .02)), _f.open if _pt < .16 else _f.loose, 28.]
		"out":
			sh.visible = false
			if _pt >= .34:
				if _empty: _start("pump", .60); _empty = false
				else: _seq = ""
				return [_on_pump(), _f.pump, 26.]
			return [_go(low, _on_pump(), _pt / .34, Vector3(-.04, -.03, 0)), _f.open if _pt < .22 else _f.pump, 26.]
	if _phase != "shell": return [_on_pump(), _f.pump, 26.]
	if _pt >= SHELL:
		_pt -= SHELL
		_done = {}
		if _stop or pl.tube >= Player.TUBE or pl.shells <= 0:
			_phase = "out"
			return [low, _f.loose, 28.]
	var start := low * hold.affine_inverse()
	var ready := Transform3D(Basis.from_euler(Vector3(.46, .10, 0)), Vector3(-.006, -.052, -.030))
	var mouth := Transform3D(Basis.from_euler(Vector3(.26, 0, 0)), Vector3(0, .000, -.072))
	var home := Transform3D(Basis(), Vector3(0, .0262, -.160))
	var held := Transform3D(Basis.from_euler(Vector3(.20, 0, 0)), Vector3(0, -.016, -.080))
	var t := _pt
	sh.visible = t > .05 and t < .45
	parts.s_lift.position.y = .006 * smoothstep(.34, .42, t) * (1. - smoothstep(.46, .54, t))
	if t < .30:
		sh.transform = _go(start, ready, (t - .05) / .25, Vector3(-.03, 0, .02))
		return [sh.transform * hold, _f.shell, 34.]
	if t < .37:
		sh.transform = _go(ready, mouth, (t - .30) / .07)
		return [sh.transform * hold, _f.shell, 34.]
	if t < .455:
		sh.transform = _go(mouth, home, (t - .37) / .08)
		if not _done.has("in") and t > .41:
			_done["in"] = true
			Game.play("shell_in", null, -3., randf_range(.94, 1.06))
			nudge(Vector3(0, .10, -.06), Vector3(.7, .1, .5))
			pl.shell_in()
		return [_go(mouth, held, (t - .37) / .07) * hold, _f.push, 40.]
	return [_go(held * hold, low, (t - .455) / (SHELL - .455), Vector3(-.02, -.02, .0)), _f.open if t < .54 else _f.loose, 30.]


# the forearm across the view, and the other hand taking the roll round it
func _bandage(inv: Transform3D, belt_r: Transform3D) -> Array:
	var low_l := Transform3D(_facing(Vector3(.75, .35, -.45), Vector3(-.2, .9, .4)), Vector3(-.10, -.46, -.30))
	var d := Vector3(.80, .34, -.46).normalized() # from the elbow to the wrist
	var up_l := Transform3D(_facing(d, Vector3(-.10, .92, .38)), Vector3(.105, -.112 + sin(Game.now * 1.9) * .003, -.395))
	var a := smoothstep(.30, .72, _t) * (1. - smoothstep(2.62, 2.92, _t))
	var L := _go(low_l, up_l, a, Vector3(-.03, 0, .02))
	var prog := 4.6 * ease_mid((_t - .86) / 1.55)
	# the roll goes round the arm; the free end of the strip on the arm is always under it
	var arm := Transform3D(Basis(Vector3.RIGHT, 0.), Vector3.ZERO)
	var ab := hand_l.get_bone_pose(0) # in gun space: the forearm runs along +z from the wrist
	arm = Transform3D(Basis(ab.basis.get_rotation_quaternion()), ab.origin)
	var turn := prog * TAU
	var out := arm.basis * Vector3(sin(turn), cos(turn), 0)
	var z := .078 + .017 * prog
	var tang := arm.basis * Vector3(cos(turn), -sin(turn), 0)
	var at := arm * Vector3(0, 0, z) + out * .066 + tang * .030
	var ci := inv.basis.inverse() # gun space to view space
	var view_out := ci * out
	var tip := -.75 * (1. - view_out.y) * .5 # under the arm the palm turns up
	var rb := inv.basis * Basis(Vector3(-.40, .10, -.90).normalized(), tip) * _facing(Vector3(-.40, .10, -.90), Vector3(.15, .96, .2))
	var grab: Transform3D = _g.roll
	var on := Transform3D(rb, at) * grab
	on.origin = at + rb * (grab.origin)
	var R := belt_r
	if _t < .92: R = _go(belt_r, on, (_t - .40) / .46, Vector3(.03, .02, 0))
	elif _t < 2.46: R = on
	else: R = _go(on, belt_r, (_t - 2.52) / .36, Vector3(.05, .03, 0))
	_roll.visible = _t > .42 and _t < 2.86
	var RT := R * grab.affine_inverse()
	_roll.transform = RT
	_roll.scale = Vector3(1, lerpf(1., .72, prog / 4.6), lerpf(1., .72, prog / 4.6))
	_wrap.visible = _t > .86
	_wrap.transform = hand_l.get_bone_pose(0)
	_wrap_mat.set_shader_parameter("progress", prog)
	_wrap_mat.set_shader_parameter("stain", smoothstep(1.2, 2.9, _t))
	_strip.visible = _t > .88 and _t < 2.50
	if _strip.visible: # the strip between arm and roll
		_strip_mesh.clear_surfaces()
		_strip_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var side := arm.basis.z * .021
		var p0 := arm * Vector3(0, 0, z) + out * .033
		var p1 := at + out * .018
		for q: Vector3 in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
			_strip_mesh.surface_set_normal(out)
			_strip_mesh.surface_add_vertex(q)
		_strip_mesh.surface_end()
	if _at(.62, "rip"): Game.play("rip", null, -10.)
	for i in 4:
		if _at(.95 + i * .36, "wrap%d" % i): Game.play("wrap%d" % (i % 2), null, -11., randf_range(.9, 1.1))
	if _at(2.44, "tug"): nudge(Vector3.ZERO, Vector3(.2, 0, 0)); Game.play("wrap0", null, -8., .8); pl.healed()
	return [inv * L, _f.fist if _t > .5 else _f.loose, 18., R, _f.roll if _t < 2.6 else _f.open]


static func ease_mid(k: float) -> float: # soft start and stop, even in between
	k = clampf(k, 0., 1.)
	return k if k <= 0. or k >= 1. else lerpf(k, smoothstep(0., 1., k), .6)


func _hands(dt: float) -> void:
	var inv := transform.affine_inverse()
	var pistol := pl.gun == "pistol"
	var sup: Transform3D = _g.support if pistol else _on_pump()
	var sup_f: PackedFloat32Array = _f.support if pistol else _f.pump
	var belt := inv * _belt
	var belt_r := inv * Transform3D(_facing(Vector3(-.3, .5, -.8), Vector3(.3, .8, .4)), Vector3(.16, -.46, -.26))
	var mag := Transform3D()
	var mag_on := true
	var l: Array = [sup, sup_f, 26.]
	var r: PackedFloat32Array = _f.grip
	var rt: Transform3D = _g.grip
	match _seq:
		"reload":
			var hold: Transform3D = _g.mag
			if _t < 1.30 or _empty:
				r = _f.safe
			if _t > .06 and _t < .27: # thumb on the button
				r = r.duplicate()
				for i in range(16, 20): r[i] = _f.release[i]
			if _at(.20, "out"):
				Game.play("mag_out", null, -3.)
				pl.drop_mag(parts.mag)
				nudge(Vector3(0, .12, 0), Vector3(.8, 0, -1.6))
			var low := belt * hold.affine_inverse()
			var ready := Transform3D(Basis.from_euler(Vector3(-.10, .06, .05)), WELL * .150 + Vector3(-.012, 0, .012))
			var mouth := Transform3D(Basis(), WELL * .105)
			if _t < .46:
				l = [_go(sup, belt, (_t - .04) / .40, Vector3(-.05, .01, .03)), _f.open if _t < .30 else _f.loose, 30.]
				mag_on = _t < .20
			elif _t < .60:
				l = [belt, _f.mag, 30.]
				mag_on = false
			elif _t < 1.20:
				if _t < .94: mag = _go(low, ready, (_t - .60) / .34, Vector3(-.03, 0, .02))
				elif _t < 1.03: mag = _go(ready, mouth, (_t - .94) / .09)
				else: mag = Transform3D(Basis(), WELL * .105 * (1. - pow(clampf((_t - 1.03) / .085, 0, 1), 1.7)))
				l = [mag * hold, _f.mag, 34.]
				if _at(1.115, "in"):
					Game.play("mag_in", null, -1.)
					nudge(Vector3(0, .42, 0), Vector3(1.5, 0, 1.2))
					pl.loaded()
			elif _empty:
				l = _rack_hand(1.20, hold)
			else:
				l = [_go(hold, sup, (_t - 1.20) / .34, Vector3(-.030, -.02, -.01)), _f.open if _t < 1.38 else _f.support, 24.]
		"draw":
			r = _f.safe if _t < 1.0 else _f.grip
			l = [belt, _f.loose, 26.] if _t < .12 else _rack_hand(.20, belt)
		"pump": _pump_hand(0., true)
		"cock":
			r = _f.safe
			_pump_hand(_len - .60, false)
		"load":
			r = _f.safe
			l = _load(belt)
			sup = _on_pump()
		"shove":
			if pistol: # flat of the hand, from the shoulder
				var near := inv * Transform3D(_facing(Vector3(.05, .90, -.42), Vector3(-.1, .3, .95)), Vector3(-.12, -.17, -.24))
				var far := inv * Transform3D(_facing(Vector3(.12, .98, -.10), Vector3(-.05, .10, 1.)), Vector3(-.035, -.085, -.60))
				if _t < .07: l = [_go(_from, near, _t / .07), _f.flat, 40.]
				elif _t < .16: l = [_go(near, far, (_t - .07) / .09), _f.flat, 40.]
				elif _t < .21: l = [far, _f.flat, 40.]
				else: l = [_go(far, sup, (_t - .21) / (_len - .21), Vector3(-.05, -.03, .0)), _f.open if _t < .40 else sup_f, 26.]
			r = _f.safe
		"swap":
			if _t < .14 and _next != "": l = [_go(_from, sup, _t / .14), sup_f, 26.]
			r = _f.safe
		"bandage", "lay", "radio", "take":
			r = _f.safe
			if _raise > .02 and _t < 1.2: pass # still putting the gun away
			elif _t < _len - .42 or bare:
				if not bare: _show("")
				match _seq:
					"bandage":
						var q := _bandage(inv, belt_r)
						l = q; rt = q[3]; r = q[4]
					"radio":
						var q := _show_radio(inv, belt)
						l = q; rt = belt_r; r = _f.loose
					"take":
						if _at(0., "down") and not bare: bare = true; Game.story.gun_down(Vector3(.40, 0, -.42)); Game.play("clang0", null, -14., .8)
						joined = smoothstep(1.95, 2.35, _t)
						var away := pl.cam.global_transform.affine_inverse()
						var wrist: Vector3 = away * _friend.P[Monster.WR]
						var way := wrist - away * _friend.P[Monster.ER]
						way = Vector3(way.x * .4, way.y * .6, absf(way.z)).normalized() # the way their arm comes towards you
						var meet := inv * Transform3D(_facing(-way, Vector3(1., .25, .05)), wrist + way * .175 + Vector3(.026, .004, 0))
						l = [belt, _f.loose, 20.]; rt = _go(belt_r, meet, (_t - 1.0) / 1.1, Vector3(.02, .02, .0)); r = _f.loose if _t < 1.35 else _f.clasp if joined > .2 else _f.flat
					"lay":
						if _at(0., "down"): bare = true; Game.story.gun_down(); Game.play("clang0", null, -14., .8)
						var k := smoothstep(1.35, 2.0, _t) * (1. - smoothstep(3.7, 4.3, _t)) # both hands up, empty
						var wob := sin(Game.now * 7.) * .0016
						var hl := inv * Transform3D(_facing(Vector3(-.16, .97, -.10), Vector3(-.05, .12, 1.)), Vector3(-.150, -.095 + wob, -.400))
						var hr := inv * Transform3D(_facing(Vector3(.16, .97, -.10), Vector3(.05, .12, 1.)), Vector3(.150, -.100 - wob, -.400))
						l = [_go(belt, hl, k), _f.flat, 16.]; rt = _go(belt_r, hr, k); r = _f.flat
			elif _at(0., "back"): _show(pl.gun); _roll.visible = false; _strip.visible = false
	if _seq != "take": joined = 0.
	if bare and _seq == "": l = [belt, _f.loose, 20.]; rt = belt_r; r = _f.loose
	if _wrap.visible and _seq != "bandage": _wrap.transform = hand_l.get_bone_pose(0)
	if _seq != "" and _t >= _len:
		_seq = ""
		if _again: pl.fire.call_deferred()
	# trigger finger
	var press := 1. if _since < .07 else 0.
	_pull = move_toward(_pull, press, dt * 16.)
	if (_seq == "" or _seq == "pump") and not bare:
		r = r.duplicate()
		for i in 4: r[i] = lerpf(_f.grip[i], _f.pull[i], _pull)
	# hands squeeze on the shot and are never perfectly still
	var squeeze := exp(-_since * 13.) * .055
	var live := func(a: PackedFloat32Array, o: float) -> PackedFloat32Array:
		var q := a.duplicate()
		for i in 20:
			if i % 4 > 0: q[i] += squeeze + sin(Game.now * (1.1 + .13 * (i % 7)) + i * 1.7 + o) * .010
		return q
	var give := Transform3D(Basis.from_euler(Vector3(-_r.x * .16, _r.y * .1, 0)), Vector3(0, -_p.z * .06, -_p.z * .05)) # the support hand gives a little
	var wide := _seq in ["bandage", "lay", "radio", "take"] or bare
	_er = _er.lerp(Vector3(.34, -.42, -.02) if _seq == "bandage" else Vector3(.12, -.46, .06) if _seq == "load" and _phase != "out" else Vector3(.26, -.52, -.12) if wide else _cam_r, 1. - exp(-9. * dt))
	hand_r.drive(dt, rt, live.call(r, 0.), inv * (_er + Vector3(0, _p.y * .4, _p.z * .7)), 45. if _pull > 0. else 24.)
	var over := (_seq == "draw" and _t > .22 and _t < .72) or (_seq == "reload" and _empty and _t > 1.24 and _t < 1.74)
	_lift = lerpf(_lift, 1. if over else 0., 1. - exp(-11. * dt))
	var el: Vector3 = G[pl.gun].el
	if _seq == "load": el = Vector3(-.30, -.46, .02)
	elif _seq == "bandage": el = Vector3(-.27, -.272, -.18)
	elif _seq == "radio": el = Vector3(-.17, -.52, -.16)
	elif _seq == "shove" and pistol: el = Vector3(-.17, -.36, .02)
	elif wide: el = Vector3(-.26, -.52, -.12)
	_cam_l = _cam_l.lerp(el, 1. - exp(-11. * dt))
	hand_l.drive(dt, l[0] * give if not wide else l[0], live.call(l[1], 3.), inv * (_cam_l.lerp(Vector3(-.46, -.20, -.12), _lift) + Vector3(0, _p.y * .4, _p.z * .7)), l[2])
	# moving parts of the gun
	if not pistol:
		parts.s_pump.position.z = _fore
		parts.s_bolt.position.z = _fore * .95
		parts.s_trigger.rotation.x = -.26 * _pull
		if _seq != "load": parts.s_shell.visible = false; parts.s_lift.position.y = 0.
		if _seq == "": _fore = 0.
		return
	var s := _rack
	if _seq == "": _rack = 0.
	if _since < .10: s = TRAVEL * minf(_since / .016, 1.) * (1. - smoothstep(.040, .095, _since))
	if _locked: s = TRAVEL * .94 if _since > .016 else s
	parts.slide.position.z = s
	parts.barrel.rotation.x = .022 * smoothstep(.0, .012, s)
	parts.hammer.rotation.x = .85 * maxf(smoothstep(0., .02, s), 1. if pl.ammo > 0 and _pull < .5 else 0.)
	parts.trigger.rotation.x = -.26 * _pull
	parts.mag.transform = mag
	parts.mag.visible = mag_on


## it comes up edge on, then turns over: an open battery compartment with nothing in it
func _show_radio(inv: Transform3D, belt: Transform3D) -> Array:
	var up := smoothstep(.10, .85, _t) * (1. - smoothstep(5.4, 6.0, _t))
	var turned := smoothstep(1.15, 1.95, _t)
	var T := Transform3D(Basis.from_euler(Vector3(lerpf(-.35, -.22, turned), PI + lerpf(1.25, .10, turned) + sin(Game.now * 1.3) * .02, lerpf(.30, .14, turned))), Vector3(lerpf(-.03, -.012, turned), lerpf(-.42, -.135 + sin(Game.now * 1.27) * .002, ease5(up)), lerpf(-.30, -.315, up)))
	_radio.visible = true
	_radio.transform = inv * T
	if _t >= 6.0: _radio.visible = false
	return [inv * T * (_g.radio as Transform3D), _f.radio, 26.]


func set_blood(n: float) -> void:
	blood = n
	mat.set_shader_parameter("bloody", n)
	_wrap_mat.set_shader_parameter("bloody", n)
