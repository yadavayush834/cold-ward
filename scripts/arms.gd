class_name Arms
extends Node3D
## The pistol and the two hands that hold it. Sits under the camera; its origin is the gun's origin.

const HIP := Vector3(.098, -.152, -.425)
const AIM := Vector3(0, -.0700, -.375)
const WRIST := Vector3(.004, -.040, .085) # the gun kicks around here, not around its middle
const WELL := Vector3(0, -.9723, .2337) # the way the magazine slides out
const TRAVEL := .037
const RELOAD := 1.62
const RACK := .92

var pl: Player
var hand_r := Hand.new()
var hand_l := Hand.new()
var mat: ShaderMaterial
var parts := {}
var flash_t := 0.0
var blood := 0.0
var _seq := "" # what the hands are busy with: draw, reload
var _t := 0.0
var _empty := false
var _done := {}
var _len := 0.0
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
var _wall := 0.0
var _run := 0.0
var _raise := 0.0
var _flash: Node3D
var _light: OmniLight3D
var _key: OmniLight3D
var _rim: OmniLight3D
var _cam_l := Vector3(-.27, -.42, .02)
var _lift := 0.0
var _cam_r := Vector3(.25, -.40, .04)
var _belt := Transform3D(Basis(Vector3(0, .30, -.954), Vector3(-1, 0, 0), Vector3(0, .954, .30)), Vector3(-.13, -.47, -.20))
var _f := {}
var _g := {}


func _init(p: Player) -> void:
	pl = p


func _ready() -> void:
	var g: Node3D = load("res://assets/mesh/pistol.glb").instantiate()
	add_child(g)
	for m in Lib.dress(g):
		m.layers = 4
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n in ["slide", "barrel", "frame", "trigger", "hammer", "mag"]:
		parts[n] = g.find_child(n, true, false)
	mat = Lib.shader_mat("hands", {tex = Lib.tex("flesh"), tex_n = Lib.tex("flesh_n")})
	add_child(hand_r); add_child(hand_l)
	hand_r.setup(false, mat); hand_l.setup(true, mat)
	for n in ["grip", "pull", "release", "support", "mag", "rack", "open", "loose", "fist"]:
		_f[n] = Hand.fingers(n)
		if Hand.data().poses[n].has("pos"):
			_g[n] = Hand.grip(n)
	var off: PackedFloat32Array = _f.grip.duplicate() # finger off the trigger, straight along the frame
	off[0] = .06; off[1] = .20; off[2] = .22; off[3] = .10
	_f.safe = off
	# light that only the arms see, so they read in the dark without lighting the room
	_key = _lamp(Vector3(-.35, .42, .10), Color(1, .93, .84))
	_rim = _lamp(Vector3(.42, .16, -.75), Color(.62, .80, 1))
	_flash = Node3D.new()
	_flash.position = Vector3(0, .0475, -.165)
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
	_light.light_color = Color(1, .74, .42); _light.omni_range = 12; _light.light_energy = 0; _light.shadow_enabled = true; _light.position = Vector3(0, .05, -.32); _light.light_volumetric_fog_energy = 1.2
	add_child(_light)


func _lamp(at: Vector3, c: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_cull_mask = 4; l.omni_range = 2.2; l.light_color = c; l.position = at; l.light_volumetric_fog_energy = 0; l.light_specular = 1.6; l.light_size = .10
	get_parent().add_child.call_deferred(l)
	return l


# ------------------------------------------------------------------ what the player asks for
func busy() -> bool:
	return _seq != ""


func draw() -> void:
	_start("draw", 1.30)


func reload(empty: bool) -> void:
	_empty = empty
	_start("reload", RELOAD + (RACK - .22 if empty else 0.))


func _start(s: String, len_: float) -> void:
	_seq = s; _t = 0.; _len = len_; _done = {}


func fired(last: bool, k: float) -> void:
	_since = 0.
	_locked = last
	flash_t = 1.
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(.85, 1.35)
	_pv += Vector3(randf_range(-.06, .06), .10, .95) * k
	_rv += Vector3(randf_range(4.2, 5.2), randf_range(-.9, .9), randf_range(-1.9, 1.3)) * k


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


func _at(t: float, what: String) -> bool: # true once, when the sequence passes t
	if _t < t or _done.has(what):
		return false
	_done[what] = true
	return true


# ------------------------------------------------------------------ every frame
func update(dt: float) -> void:
	_since += dt
	flash_t = maxf(0., flash_t - dt * 15.)
	_flash.visible = flash_t > .2
	_light.light_energy = 9. * flash_t * flash_t
	var bright := .30 + (.42 if pl.torch.visible else 0.) + .55 * smoothstep(3.2, .6, pl.global_position.distance_to(Vector3(1.75, 0, .45)))
	_key.light_energy = lerpf(_key.light_energy, 1.15 * bright, 1. - exp(-5. * dt)); _rim.light_energy = _key.light_energy * .8
	if _seq != "":
		_t += dt
	_look = _look.lerp(Vector2.ZERO, 1. - exp(-10. * dt))
	# springs in small steps so they behave the same at any frame rate
	var n := maxi(1, ceili(dt / .005))
	var h := dt / n
	var want := Vector3(-_look.y * 2.2, -_look.x * 2.8, -_look.x * 1.7)
	for i in n:
		_pv += (-_p * 420. - _pv * 21.) * h; _p += _pv * h
		_rv += (-_r * Vector3(300, 260, 240) - _rv * Vector3(16, 15, 13)) * h; _r += _rv * h
		_sv += ((want - _s) * 170. - _sv * 17.) * h; _s += _sv * h
	var v := pl.velocity.length()
	_run = lerpf(_run, clampf((v - 3.2) / 1.1, 0, 1) if _seq == "" else 0., 1. - exp(-9. * dt))
	_raise = move_toward(_raise, 1., dt / .42)
	var fwd := -pl.cam.global_basis.z
	var hit := Game.ray(pl.cam.global_position, pl.cam.global_position + fwd * .70, 1)
	_wall = lerpf(_wall, 1. - pl.cam.global_position.distance_to(hit.position) / .70 if hit else 0., 1. - exp(-12. * dt))
	_place(v)
	_hands(dt)


func _place(v: float) -> void:
	var ads := pl.ads
	var b := pl.bob
	var amp := clampf(v / 2.9, 0, 1.5) * lerpf(1., .14, ads)
	var calm := lerpf(1., .28, ads)
	var now := Game.now
	var pos := HIP.lerp(AIM, ads)
	var rot := Vector3(.010, .030, -.035) * (1. - ads)
	# walking: the gun falls and lags behind each step
	pos += Vector3(cos(b) * .0105, -absf(sin(b + .35)) * .0135 + .006, sin(b * 2.) * .0035) * amp
	rot += Vector3(sin(b * 2. + .5) * .011, cos(b + .4) * .013, cos(b + .2) * .020) * amp
	# breathing and the small shake of real arms
	pos += Vector3(sin(now * .83) * .0014, sin(now * 1.27) * .0026, 0) * calm
	rot += Vector3(sin(now * 1.27 + .8) * .0050 + sin(now * 6.1) * .0009, sin(now * .71) * .0045 + sin(now * 5.3) * .0008, sin(now * .57) * .006) * calm
	pos += Vector3(-_s.y * -.10, _s.x * .08, 0) * lerpf(1., .3, ads)
	rot += _s * lerpf(1., .28, ads)
	# running: pulled in, muzzle down and across
	pos += (Vector3(-.055, -.030, .085) + Vector3(cos(b) * .026, -absf(sin(b)) * .030, sin(b * 2.) * .012)) * _run
	rot += (Vector3(-.40, .52, .22) + Vector3(sin(b * 2.) * .06, cos(b) * .10, cos(b) * .09)) * _run
	pos += Vector3(-.01, -.02, .20) * _wall
	rot += Vector3(.75, .10, 0) * _wall
	var up := 1. - ease5(_raise)
	pos += Vector3(.04, -.34, .06) * up
	rot += Vector3(-.75, .30, .35) * up
	if _seq == "reload":
		var o := Vector3.ZERO
		var tr: Array = [[0., o, o], [.17, Vector3(-.020, .022, .022), Vector3(.10, .10, -.28)], [.31, Vector3(-.040, .050, .050), Vector3(.30, .26, -.66)], [.62, Vector3(-.043, .044, .050), Vector3(.27, .24, -.60)], [.98, Vector3(-.045, .052, .055), Vector3(.33, .27, -.66)], [1.14, Vector3(-.040, .050, .050), Vector3(.26, .23, -.56)]]
		if _empty:
			tr += [[1.38, Vector3(-.045, .026, .035), Vector3(.09, .30, -.30)], [1.66, Vector3(-.045, .024, .022), Vector3(.05, .30, -.26)], [1.86, Vector3(-.026, .014, .018), Vector3(.04, .14, -.12)], [_len, o, o]]
		else:
			tr += [[1.36, Vector3(-.018, .018, .020), Vector3(.10, .08, -.22)], [_len, o, o]]
		pos += _keys(tr, _t, 1); rot += _keys(tr, _t, 2)
	elif _seq == "draw":
		var o := Vector3.ZERO
		var tr: Array = [[0., o, o], [.34, Vector3(-.045, .030, .030), Vector3(.10, .32, -.32)], [.78, Vector3(-.045, .026, .020), Vector3(.05, .30, -.26)], [1.02, Vector3(-.015, .010, .010), Vector3(.03, .08, -.08)], [_len, o, o]]
		pos += _keys(tr, _t, 1); rot += _keys(tr, _t, 2)
	pos += _p
	rot += _r
	var B := Basis.from_euler(rot)
	transform = Transform3D(B, pos + WRIST - B * WRIST)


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


func _hands(dt: float) -> void:
	var inv := transform.affine_inverse()
	var sup: Transform3D = _g.support
	var belt := inv * _belt
	var mag := Transform3D()
	var mag_on := true
	var l: Array = [sup, _f.support, 26.]
	var r: PackedFloat32Array = _f.grip
	if _seq == "reload":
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
	elif _seq == "draw":
		r = _f.safe if _t < 1.0 else _f.grip
		l = [belt, _f.loose, 26.] if _t < .12 else _rack_hand(.20, belt)
	if _seq != "" and _t >= _len:
		_seq = ""
	# trigger finger
	var press := 1. if _since < .07 else 0.
	_pull = move_toward(_pull, press, dt * 16.)
	if _seq == "":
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
	hand_r.drive(dt, _g.grip, live.call(r, 0.), inv * (_cam_r + Vector3(0, _p.y * .4, _p.z * .7)), 45. if _pull > 0. else 24.)
	var over := (_seq == "draw" and _t > .22 and _t < .72) or (_seq == "reload" and _empty and _t > 1.24 and _t < 1.74)
	_lift = lerpf(_lift, 1. if over else 0., 1. - exp(-11. * dt))
	hand_l.drive(dt, l[0] * give, live.call(l[1], 3.), inv * (_cam_l.lerp(Vector3(-.46, -.20, -.12), _lift) + Vector3(0, _p.y * .4, _p.z * .7)), l[2])
	# moving parts of the gun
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


func set_blood(n: float) -> void:
	blood = n
	mat.set_shader_parameter("bloody", n)
