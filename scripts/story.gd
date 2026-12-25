class_name Story
extends Node3D
## What happens: the way through the hospital, who is waiting where, what is said, what was true, and how it ends.

const NAMES := {
	crew = ["Tomas Reyes|rescue", "Ola Brandt|paramedic", "Sam Adeyemi|rescue", "Kit Moreau|paramedic", "Jun Sato|rescue", "Rosa Lind|rescue", "Milo Hart|paramedic", "Anya Petrov|rescue", "Dev Rao|rescue", "Lena Voss|paramedic", "Cal Whitby|rescue", "Noor Haddad|rescue"],
	nurse = ["Ines Calder|nurse, Ward 3", "Peter Vance|nurse, nights", "Grace Obi|nurse, theatre", "Hanna Lunt|nurse, Ward 3", "Theo Marsh|porter"],
	patient = ["Walter Hume|bed 9", "Elsie Crane|bed 2", "Omar Faris|bed 4", "June Tallis|bed 7", "Viktor Hale|bed 10", "Agnes Boyle|bed 5", "Leo Strand|bed 1"],
	brute = ["Marcus Bell|fire service", "Gus Tanner|fire service"]}
const NOTES := {
	mortuary = "Patient 14\n\nNo pulse, 03:05. No name, no family.\nPut in the cold room with the others.\n\nBut the skin was still warm.\nI don't like it. When the crew gets here I'm going down to check again.\n\n                                  Dana",
	hall = "FRONT DESK, night log\n\n02:10  gas alarm, basement\n02:25  porter says the walls are breathing\n02:40  porter hit Dr Amsel with a chair. He was crying. He said she had no face\n02:55  phones dead. Radios dead too, nothing works down here\n03:00  I can hear teeth",
	ward = "Bed 3 screamed when I came in.\n\nShe said my face had split open.\nI was wearing my mask.\n\nSo I took it off to show her. I only took it off for a minute.\n\nNow bed 3 has no face.",
	theatre = "CREW BRIEFING, read it twice\n\nThey will not see you. They will see something else.\nSome of them have guns from the desk.\n\n- orange jackets on\n- hands where they can see them\n- talk slowly, never run\n- if they sit down, it is safe to go to them",
	plant = "Power off = fans off = the gas stays down here with us.\n\nSomebody has to throw the breaker. Once the air clears they will see straight again.\n\nGod help whoever has been shooting."}

var mode := "" ## menu, story, survival, end
var over := false
var sick := 0. ## how badly the picture swims
var truth := false ## the lights are on
var items: Array[Dictionary] = []
var names: Array[String] = []
var begged := 0
var wave := 0
var lines: Dictionary = {}
var _base := .18
var _flags := {}
var _cp := {at = Vector3(-.62, 0, 1.0), face = -.95, name = "bed"}
var _q: Array = []
var _talking := false
var _began := 0.
var _aim: Dictionary = {}
var _pool := {}
var _skip := false
var _dana: Monster
var _choice := 0.
var _helper: Monster
var _near: Monster
var _spawns: Array = []
var _left := 0
var _wave_t := 0.
var _menu_cam := 0.
var _guest: Monster
var _late := 0.


func _ready() -> void:
	lines = JSON.parse_string(FileAccess.get_file_as_string("res://assets/lines.json"))
	for k: String in NAMES:
		_pool[k] = NAMES[k].duplicate()
		_pool[k].shuffle()


func _once(id: String, when := true) -> bool:
	if not when or _flags.has(id): return false
	_flags[id] = Game.now
	return true


func since(id: String) -> float:
	return Game.now - float(_flags[id]) if _flags.has(id) else -1.


func _wait(s: float) -> void:
	await get_tree().create_timer(s, false).timeout


# ------------------------------------------------------------------ voices
## Mara, in the ear. Lines wait for each other; urgent ones throw away what was waiting
func tell(ids: Variant, urgent := false) -> void:
	if truth and not over and str(ids) not in ["m22", "m23", "m27", "m26"]: return
	if urgent: _q.clear()
	for id: String in (ids if ids is Array else [ids]): _q.append(id)
	if not _talking: _talk()


func _talk() -> void:
	_talking = true
	while not _q.is_empty() and not over:
		var id: String = _q.pop_front()
		Game.play("radio", null, -17., randf_range(.9, 1.1))
		await speak(id)
		if not _skip: await _wait(.45)
	_talking = false


func speak(id: String, at: Variant = null, db := -3.) -> void:
	if _skip: return
	var l: Array = lines[id]
	var n := "v_" + id
	var len_ := 0.
	if ResourceLoader.exists("res://assets/snd/%s.wav" % n):
		len_ = Lib.snd(n).get_length() + .25
		Game.play(n, at, db)
	await Game.ui.say(l[0], l[1], len_)


## words out of somebody's mouth, without subtitles
func voice(id: String, at: Vector3, db := 0., pitch := 1.) -> void:
	if ResourceLoader.exists("res://assets/snd/%s.wav" % id): Game.play(id, at, db, pitch)


func hush_all() -> void:
	_q.clear()
	Game.ui.hush()


func pa(id: String) -> void:
	Game.play("chime", null, -20.)
	await _wait(1.1)
	speak(id, null, -11.)


# ------------------------------------------------------------------ things to pick up and use
func put(id: String, model: Node3D, at: Vector3, turn: Vector3, text: String, act: Callable, reach := 1.95) -> Dictionary:
	if model:
		add_child(model)
		model.global_transform = Transform3D(Basis.from_euler(turn), at)
		for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false): m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if model and (id.begins_with("mags") or id.begins_with("shells") or id.begins_with("medkit") or (id.begins_with("note") and turn.x == 0.)): # down onto whatever is there
		var h := Game.ray(at + Vector3.UP * .10, at + Vector3.DOWN * .45, 1)
		if h: at = h.position + Vector3.UP * .002; model.global_position = at
	if model and id.begins_with("note") and turn.x != 0.: # stuck to whatever it hangs in front of
		var h := Game.ray(at + Vector3(0, 0, .6), at - Vector3(0, 0, .4), 1)
		if h: at = h.position + h.normal * .004; model.global_position = at
	var d := {id = id, node = model, at = at, text = text, act = act, reach = reach}
	items.append(d)
	return d


func drop_item(id: String) -> void:
	for i in range(items.size() - 1, -1, -1):
		if items[i].id == id:
			if items[i].node: items[i].node.queue_free()
			items.remove_at(i)


## the gun is laid on the floor, and stays there
func gun_down(off := Vector3(.14, 0, -.95)) -> void:
	var pl := Game.player
	var f := Basis(Vector3.UP, pl.yaw)
	put("laid", _gun(pl.gun), pl.global_position + f * off + Vector3.UP * .022, Vector3(0, pl.yaw + .9, PI / 2), "", func() -> void: pass, 0.)


func _gun(n: String) -> Node3D:
	var g: Node3D = load("res://assets/mesh/%s.glb" % n).instantiate()
	Lib.dress(g)
	for q in ["shell"]:
		var s := g.find_child(q, true, false)
		if s: s.queue_free()
	return g


func _note(n: String, at: Vector3, turn: Vector3) -> void:
	put("note_" + n, Level.prop_mesh("note"), at, turn, "E   read", func() -> void:
		Game.play("paper", null, -8.)
		Game.ui.note(NOTES[n]))


func _supply(kind: String, at: Vector3, ry := 0.) -> void:
	var id := "%s%d" % [kind, items.size() * 7 + randi() % 7]
	match kind:
		"mags": put(id, Level.prop_mesh("mags"), at, Vector3(0, ry, 0), "E   take the magazines", func() -> void:
			Game.player.spare += 30; Game.play("mag_in", null, -9.); drop_item(id))
		"shells": put(id, Level.prop_mesh("shells"), at, Vector3(0, ry, 0), "E   take the shells", func() -> void:
			Game.player.shells += 8; Game.play("shell_in", null, -6.); drop_item(id))
		"medkit": put(id, Level.prop_mesh("medkit"), at, Vector3(0, ry, 0), "E   take the bandages", func() -> void:
			Game.player.bandages += 1; Game.play("paper", null, -7., .8); drop_item(id)
			if _once("bandage"): Game.ui.hint("H   bandage yourself"))


func _looking_at() -> Dictionary:
	var c := Game.player.cam
	var best := {}
	var top := .86
	for d in items:
		var v: Vector3 = d.at - c.global_position
		if v.length() > d.reach: continue
		var k := v.normalized().dot(-c.global_basis.z)
		if k > top:
			top = k; best = d
	return best


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("skip") and mode == "story" and not Game.player.control and not _flags.has("up"):
		_skip = true
		Game.ui.skip = true
	if e.is_action_pressed("use"): use()


func use() -> void:
	if Game.ui.reading():
		Game.ui.note("")
		Game.play("paper", null, -12., 1.2)
		return
	if not Game.player.control or Game.player.dead: return
	if _helper and _helper._hold > .8:
		_take_hand()
		return
	if _aim: (_aim.act as Callable).call()


# ------------------------------------------------------------------ the beginning
func menu() -> void:
	mode = "menu"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.player.control = false
	Game.player.torch.visible = false
	Game.player.global_position = Vector3(.55, 0, -5.4)
	_guest = Game.I.spawn(Vector3(.15, 0, -11.1), "crew", "scenery", 2.6)
	Game.I.black_to = 0.
	Game.ui.menu()


func _clear_guest() -> void:
	if _guest:
		Game.monsters.erase(_guest)
		_guest.queue_free()
		_guest = null


func begin() -> void:
	mode = "story"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.I.black_to = 1.; Game.I.black = 1.
	_clear_guest()
	_set_table()
	await _opening()


func _set_table() -> void:
	var g := _gun("pistol")
	put("pistol", g, Vector3(1.62, .892, .30), Vector3(0, .9, PI / 2), "E   take the pistol", _take_pistol)
	put("radio", Level.prop_mesh("radio"), Vector3(1.86, .885, .62), Vector3(0, 2.3, 0), "", func() -> void: pass, 0.)
	_note("mortuary", Vector3(4.58, .95, 1.90), Vector3(0, 1.75, 0))
	Game.level.lever = Game.level.nodes.get("lever")
	# hall
	_note("hall", Vector3(4.40, .78, -17.60), Vector3(0, 1.75, 0))
	put("shotgun", _gun("shotgun"), Vector3(6.86, .98, -18.7), Vector3(PI / 2 - .06, PI / 2, 0), "E   take the shotgun", _take_shotgun, 2.)
	_supply("shells", Vector3(6.92, .30, -18.86), PI / 2)
	_supply("mags", Vector3(4.42, .78, -18.86), 1.1)
	_supply("medkit", Vector3(4.6, .78, -16.95), .4)
	put("call", null, Vector3(-6.85, 1.2, -18.), Vector3.ZERO, "E   call the lift", _call_lift, 1.6)
	# ward
	_note("ward", Vector3(-2.44, .78, -31.36), Vector3(0, .5, 0))
	_supply("mags", Vector3(-2.62, .78, -31.62), .3)
	_supply("medkit", Vector3(-7.22, .86, -32.72), 1.4)
	_supply("shells", Vector3(2.24, .86, -29.08), 2.)
	# theatre
	put("key", Level.prop_mesh("key"), Vector3(7.2, 1.10, -33.95), Vector3(0, .6, 0), "E   take the key", _take_key)
	_note("theatre", Vector3(4.60, .93, -32.2), Vector3(0, 1.9, 0))
	_supply("shells", Vector3(5.4, .93, -36.7), .9)
	_supply("medkit", Vector3(4.9, .93, -32.15), .2)
	put("d6", null, Vector3(-2.5, 1.15, -53.0), Vector3.ZERO, "E   open", _plant_door, 1.9)
	# plant room
	_supply("shells", Vector3(1.66, 1.35, -57.55), .4)
	_supply("mags", Vector3(1.70, 1.35, -57.05), 1.)
	_supply("medkit", Vector3(-3.9, .02, -64.9), .8)
	_note("plant", Vector3(-1.25, 1.18, -66.4), Vector3(PI / 2, 0, 0))


func _opening() -> void:
	var pl := Game.player
	var c := pl.cam
	var bed := Vector3(-1.55, 1.02, 1.28)
	pl.control = false
	c.global_transform = Transform3D(Basis.from_euler(Vector3(1.25, 0, .10)), bed)
	Game.ui.hint("Space   skip", 6.)
	sick = .9
	await _wait(1.2)
	await speak("m01")
	Game.I.black_to = 0.
	await _wait(.4)
	await speak("m02")
	var up := Vector3(-1.45, 1.36, .95)
	var stand := Vector3(-.62, 1.62, 1.0)
	if not _skip:
		var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_method(func(k: float) -> void: c.global_transform = Transform3D(Basis(Quaternion.from_euler(Vector3(1.25, 0, .10)).slerp(Quaternion.from_euler(Vector3(-.12, -.35, .05)), k)), bed.lerp(up, k)), 0., 1., 1.9)
		t.tween_interval(.3)
		t.tween_method(func(k: float) -> void: c.global_transform = Transform3D(Basis(Quaternion.from_euler(Vector3(-.12, -.35, .05)).slerp(Quaternion.from_euler(Vector3(-.10, -.95, 0)), k)), up.lerp(stand, k) + Vector3(0, -sin(k * PI) * .10, 0)), 0., 1., 1.5)
		await t.finished
		Game.play("step2", null, -14.)
	Game.I.black_to = 0.
	_flags.up = Game.now
	_skip = false; Game.ui.skip = false
	pl.global_position = Vector3(-.62, 0, 1.0)
	pl.yaw = -.95; pl.pitch = -.10
	pl.control = true
	pl.torch.visible = true
	Game.play("torch", null, -8.)
	_began = Game.now
	Game.ui.hint("W A S D   move          E   pick up, read, use          F   torch", 9.)
	tell(["m03"] + (["m04"] if not pl.armed else []))


func _take_pistol() -> void:
	drop_item("pistol"); drop_item("radio")
	Game.player.spare = 30
	Game.player.give("pistol")
	Game.ui.hint("Left click   shoot          Right click   aim          R   reload          V   shove", 9.)
	tell("m05", true)
	await _wait(3.6)
	var d: SwingDoor = Game.level.doors.d1
	for i in 3:
		d.rattle()
		await _wait(randf_range(.55, .9))
	d.unlock()
	d.slam(Vector3.BACK, 11.)
	var m := Game.I.spawn(Vector3(0, 0, -5.5))
	m.wake()
	tell("m06", true)
	_flags.first = Game.now


# ------------------------------------------------------------------ on the way
func _call_lift() -> void:
	Game.play("torch", Game.level.nodes.liftcall.global_position if Game.level.nodes.has("liftcall") else Vector3(-6.85, 1.2, -18.), 0., .6)
	if _once("lift"):
		tell(["m10", "m11"])
		Game.ui.goal("The lift has no power.  Get to the plant room behind Ward 3 and throw the breaker.")
		_later(9., func() -> void: pa("p2"))


func _later(s: float, f: Callable) -> void:
	await _wait(s)
	if not over and not truth: f.call()


func _take_shotgun() -> void:
	drop_item("shotgun")
	Game.player.tube = 4
	Game.player.shells += 6
	Game.player.give("shotgun")
	Game.ui.hint("1  2  or wheel   change gun", 8.)
	tell("m12")
	Game.ui.goal("Go through Ward 3 to the plant room.")
	await _wait(3.2)
	(Game.level.doors.d3 as SwingDoor).slam(Vector3.BACK, 10.)
	for a: Array in [[Vector3(-2.7, 0, -24.4), "crew"], [Vector3(-2.2, 0, -25.4), "nurse"], [Vector3(-2.8, 0, -26.6), "crew"]]:
		Game.I.spawn(a[0], a[1]).wake()
		await _wait(randf_range(.5, 1.1))


func _plant_door() -> void:
	if Game.level.doors.d6.locked:
		if _flags.has("key"):
			Game.play("unlock", Vector3(-2.5, 1.1, -53.), 0.)
			await _wait(.7)
			Game.level.doors.d6.unlock()
			drop_item("d6")
			_check("plant", Vector3(-2.5, 0, -51.5), 0.)
			Game.ui.goal("Throw the breaker on the far wall.")
		else:
			Game.level.doors.d6.rattle()
			if _once("d6"):
				tell("m14")
				Game.ui.goal("The plant room is locked.  Find the key in the operating theatre, off Ward 3.")


func _take_key() -> void:
	drop_item("key")
	_flags.key = Game.now
	Game.play("keys", null, -5.)
	tell("m18")
	Game.ui.goal("Take the key to the plant room door, past the flooded tunnel.")
	_check("theatre", Vector3(4.0, 0, -34.), PI / 2)
	for m in Game.monsters:
		if m.state == "lying" and m.global_position.z < -34.: _later(randf_range(3., 7.), m.wake)
	await _wait(5.)
	for a: Array in [[Vector3(-3.2, 0, -39.8), "crew"], [Vector3(-1.9, 0, -39.9), "nurse"]]:
		Game.I.spawn(a[0], a[1]).wake()
		await _wait(1.)


func _check(n: String, at: Vector3, face: float) -> void:
	_cp = {at = at, face = face, name = n}


func _ward_beds() -> void: # they lie where they were put to bed
	for a: Array in [[-6.55, -28.6, 1.], [-6.55, -35.0, -1.], [1.55, -25.2, -1.], [1.55, -28.2, 1.], [1.55, -39.7, 1.]]:
		var west: bool = a[0] < 0.
		var m := Game.I.spawn(Vector3(a[0], 0, a[1]), "patient")
		_bed(m, west, a[2])


## put m on the bed at its place. It will stand up on the side z + way
func _bed(m: Monster, west: bool, way: float) -> void:
	# standing it faces away from the bed; lying, its feet point to the middle of the ward
	m.global_position += Vector3(0, 0, way * .62)
	m.yaw = 0. if way > 0. else PI
	var feet := 1. if west else -1.
	m.lie(feet * way)


func _physics_process(_dt: float) -> void:
	var pl := Game.player
	if mode != "story" or over or not pl.control or pl.dead: return
	var p := pl.global_position
	if truth:
		_walk_back(p)
		return
	if _flags.has("first") and _once("clear", since("first") > 1. and _alive() == 0 and Game.I.kills >= 1):
		tell(["m07"])
		_later(3.4, func() -> void:
			Game.I.spawn(Vector3(-.4, 0, -12.2)).wake()
			_flags.second = Game.now)
	if _flags.has("second") and _once("go", since("second") > 1. and _alive() == 0):
		tell(["m08"])
		Game.ui.goal("Get to the lift in the main hall.")
		_check("corridor", Vector3(0, 0, -2.6), 0.)
		var m := Game.I.spawn(Vector3(-.75, 0, -9.6), "crew", "idle", 0.); m.lie(); m._doze = .55
		(Game.level.doors.d2 as SwingDoor).unlock()
	if _once("hall", p.z < -13.6):
		_check("hall", Vector3(0, 0, -14.1), 0.)
		tell(["m09"])
		Game.I.spawn(Vector3(-4.6, 0, -20.6), "crew", "idle", 1.2)
		Game.I.spawn(Vector3(5.4, 0, -19.9), "nurse", "idle", .4)
		var q := Game.I.spawn(Vector3(2.9, 0, -20.9), "patient", "idle", .3); q.lie(); q._doze = .7
	if _once("ward", p.z < -23.7 and p.x < 2.4):
		_check("ward", Vector3(-2.5, 0, -24.2), 0.)
		_ward_beds()
		tell(["m13"])
		Game.I.spawn(Vector3(-3.6, 0, -33.4), "nurse", "idle", 2.8)
		_later(16., func() -> void: pa("p3"))
	if _flags.has("ward"):
		for a: Array in [[-26.6, -28.2, 1.], [-29.6, -28.6, -1.], [-33.2, -25.2, 1.], [-34.2, -35., -1.], [-37.6, -39.7, 1.]]: # some wake as you pass
			if _once("bed%.1f%.0f" % [a[1], a[2]], p.z < a[0] and p.x < 2.5):
				for m in Game.monsters:
					if m.state == "lying" and absf(m.global_position.z - a[1]) < .9 and signf(m.global_position.x + 2.5) == a[2]: m.wake()
	if _once("theatre", p.x > 2.9 and p.z < -31. and p.z > -39.):
		for a: Array in [[Vector3(8.6, 0, -36.9), "crew"], [Vector3(9.3, 0, -35.6), "nurse"]]:
			Game.I.spawn(a[0], a[1], "idle").plead()
		tell(["m15"])
	if _once("link", p.z < -41.6 and p.x < -.9):
		_check("link", Vector3(-2.5, 0, -40.2), 0.)
		Game.I.spawn(Vector3(-5.05, 0, -47.6), "crew", "idle", PI / 2).plead()
		tell(["m19"])
		if _flags.has("key"): _later(4., func() -> void: Game.I.spawn(Vector3(-2.4, 0, -52.0), "crew").wake())
	if _once("plant", p.z < -54.2):
		tell(["m20"])
		Game.I.spawn(Vector3(-8.7, 0, -63.6), "crew", "idle", .9).plead()
		var b := Game.I.spawn(Vector3(3.6, 0, -64.6), "brute", "idle", -2.4)
		_flags.brute = b
		_later(5., b.wake)
		_later(8., func() -> void: Game.I.spawn(Vector3(-8.4, 0, -55.4), "crew").wake())
	if _flags.has("brute") and _flags.brute is Monster:
		var b: Monster = _flags.brute
		if _once("half", b.hp < 330.):
			for a: Vector3 in [Vector3(-2.6, 0, -52.2), Vector3(-2.2, 0, -51.)]: Game.I.spawn(a, "nurse" if a.z > -52. else "crew").wake()
		if _once("lever", b.dead):
			_later(1.4, func() -> void: tell("m21", true))
			put("lever", null, Vector3(-2.24, 1.30, -66.25), Vector3.ZERO, "E   throw the breaker", _throw, 1.9)
			Game.ui.goal("Throw the breaker.")


func _alive() -> int:
	return Game.monsters.filter(func(m: Monster) -> bool: return not m.dead and m.state != "still").size()


func killed(m: Monster) -> void:
	var l: Array = _pool[m.kind]
	if l.is_empty():
		l.append_array(NAMES[m.kind]); l.shuffle()
	m.who = l.pop_back()
	if mode == "survival":
		_left -= 1
		return
	names.append(m.who + ("|h" if m.begged else ""))
	if m.begged:
		begged += 1
		if _once("beg"): tell("m16")
	elif m.kind == "patient" and _once("sickone"): tell("m28")


# ------------------------------------------------------------------ being pulled down, being held
func died() -> void:
	Game.I.black_to = 1.
	Game.play("death1", null, -8.)
	Game.ui.hush()
	if mode == "survival":
		_lost()
		return
	await _wait(1.9)
	Game.ui.say("", "They held you down.", 2.4)
	await _wait(2.6)
	for m in Game.monsters:
		if m.dead or m.state in ["still", "lying"]: continue
		m.global_position = m.home
		m.velocity = Vector3.ZERO; m._atk = 0.; m.state = "idle"; m._seen = -2.
		if m.home.distance_to(_cp.at) < 5.: m.global_position = Game.level.away_from(_cp.at)
		m._settle()
	var pl := Game.player
	pl.revive(_cp.at, _cp.face)
	pl.spare = maxi(pl.spare, 15); pl.ammo = maxi(pl.ammo, 10)
	if pl.has.shotgun: pl.shells = maxi(pl.shells, 4)
	Game.I.black_to = 0.
	tell("m25", true)
	if _once("sit"): _later(5., func() -> void: pa("p3"))


func dose() -> void: # the needle
	sick = 1.3


func pleads(m: Monster) -> void:
	if truth: return
	voice("g%d" % [2, 6, 7][randi() % 3], m.P[Monster.HD], -2., randf_range(.94, 1.04))


## somebody has understood that you are not going to shoot
func calmed(m: Monster) -> void:
	if mode != "story" or truth: return
	if _helper == null:
		_helper = m; m.friend = true
		tell("m24", true)
	for o in Game.monsters:
		if o != m and o.state == "hunt" and o.global_position.distance_to(m.global_position) < 9.:
			o.state = "calm"


func _comfort(dt: float) -> void: # the picture comes apart: for an instant you see who it is
	var m := _helper
	if m.dead or m.state != "calm":
		if not m.dead: m.reveal(false)
		_helper = null
		return
	_late -= dt
	if m._hold > .3 and _late < 0.:
		_late = randf_range(.8, 2.2) if m.known else randf_range(.06, .16)
		m.reveal(not m.known)
		if m.known: voice("v_c%d" % [0, 1, 3, 7][randi() % 4], m.P[Monster.HD], -2.)
		elif _late < 0.: _late = .5
	if m._hold > .8: Game.ui.prompt("E   take the hand")


func _take_hand() -> void:
	var m := _helper
	_helper = null
	over = true
	Game.player.control = false
	for o in Game.monsters: o.reveal(true)
	sick = 0.; _base = 0.
	truth = true
	Game.ui.prompt("")
	Game.play("breath3", null, -6.)
	await _joined(m, func() -> void: voice("v_c7", m.P[Monster.HD], 0.), func() -> void: _shout(m))
	Game.I.black_to = 1.
	await _wait(2.4)
	_finish("NOBODY DIED" if Game.I.kills == 0 else "YOU STOPPED",
		["You sat down. You kept your hands empty. You waited.", "They carried you out at 04:12."] if Game.I.kills == 0 else ["You put your gun on the floor and took the hand.", "They carried you out at 04:12."])


func _shout(m: Monster) -> void:
	voice("v_c5", m.P[Monster.HD], 3.)
	Game.ui.say(m.who.get_slice("|", 0).to_upper() if m.who != "" else "RESCUE", lines.c5[1], 3.4)


## your hand in theirs, seen through your own eyes: first the hands, then the face, then up on your feet
func _joined(m: Monster, first: Callable, then: Callable) -> void:
	var pl := Game.player
	var c := pl.cam
	var low := pl._eye
	pl.arms.visible = true
	pl.arms.take_hand(m)
	var t := 0.
	var said := 0
	while t < 6.4:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		if said == 0 and t > .35: said = 1; first.call()
		if said == 1 and t > 3.9: said = 2; then.call()
		if t > 2.7: m.stand = true
		var up := smoothstep(2.8, 4.7, t)
		var to: Vector3 = (m.P[Monster.WR] + Vector3(0, .05, 0)).lerp(m.P[Monster.HD] + Vector3(0, .02, 0), smoothstep(2.6, 4.0, t))
		var eye := pl.global_position + Vector3.UP * (lerpf(low, 1.58, up) + sin(up * PI) * .03)
		var want := Basis.looking_at(to - eye, Vector3.UP) * Basis(Vector3.BACK, sin(up * PI) * .05)
		c.global_basis = Basis(c.global_basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), 1. - exp(-4.2 * dt)))
		c.global_position = c.global_position.lerp(eye, 1. - exp(-10. * dt))


# ------------------------------------------------------------------ the lights
func _throw() -> void:
	drop_item("lever")
	Game.ui.goal("")
	_flags.thrown = Game.now
	Game.play("lever", Vector3(-2.24, 1.3, -66.2), 4.)
	Game.level.thrown = true # the handle comes down first
	await _wait(.9)
	Game.level.power_on()
	Game.play("powerup", null, 0.)
	Game.tension = 0.
	truth = true
	sick = 1.6
	await _wait(.7)
	_reveal_all()
	_base = 0.
	Game.I.env.ambient_light_energy = .07
	await _wait(3.)
	Game.play("chime", null, -16.)
	await _wait(1.2)
	speak("p1", null, -9.)
	await _wait(9.)
	if not over:
		tell("m22")
		Game.ui.goal("Go back to the lift.")


func _reveal_all() -> void:
	for m in Game.monsters:
		m.reveal(true)
		if not m.dead and m.state != "still": m.plead()
	for i in range(items.size() - 1, -1, -1):
		if items[i].id.begins_with("mags") or items[i].id.begins_with("shells"): drop_item(items[i].id)


func _walk_back(p: Vector3) -> void:
	if _once("back1", p.z > -52.): tell("m23")
	if _once("back2", p.z > -30. and p.z < -23. and p.x < 2.5): tell("m27")
	if _once("open", p.z > -21.5 and p.z < -13.2):
		Game.play("chime", Vector3(-7, 2, -17), -2., .8)
		Game.level.lift_to = 1.
		Game.play("liftdoor", Vector3(-7, 1.2, -17), 0.)
		_dana = Game.I.spawn(Vector3(-8.2, 0, -17.), "crew", "idle", PI / 2)
		_dana.who = "Dana Whitlock|paramedic"; _dana.guise = "man_dana"
		_dana.known = false
		_dana.reveal(true); _dana.plead()
		_dana.set_meta("dana", true)
		_dana.mat.set_shader_parameter("coat", Vector3(.012, .096, .044)); _dana.mat.set_shader_parameter("word", 1.); _dana.mat.set_shader_parameter("tone", Monster.TONES[1] * .82)
		_talk_dana()


func _talk_dana() -> void:
	var pl := Game.player
	while pl.global_position.distance_to(_dana.global_position) > 6.5 and not over: await get_tree().process_frame
	_dana.walk_to = Vector3(-5.6, 0, -17.)
	for id in ["d1", "d2", "d3"]:
		if over or _dana.dead: return
		await speak(id, _dana.P[Monster.HD], 2.)
		await _wait(.5)
		if id == "d2": tell("m26")
	_flags.choose = Game.now


func dana_shot() -> void:
	if over: return
	over = true
	Game.ui.hush()
	Game.ui.prompt("")
	names.append(_dana.who + "|h")
	begged += 1
	await _wait(3.2)
	Game.player.control = false
	Game.I.black_to = 1.
	await _wait(2.8)
	_finish("NOBODY IS LEFT", ["The lift came up empty.", "The radio in your pocket never had a battery."])


func _put_down() -> void:
	over = true
	var pl := Game.player
	Game.ui.prompt("")
	pl.arms.lay_down()
	await speak("d4", _dana.P[Monster.HD], 2.)
	await _wait(.4)
	pl.arms.look_at_radio()
	_dana.walk_to = Vector3.INF; _dana.friend = true; _dana.stand = true; _dana.state = "calm" # her hands come down, and she comes over
	await _wait(1.6)
	Game.ui.say("", "There is no battery in the radio. There never was.", 4.)
	await _wait(4.4)
	pl.control = false
	await _joined(_dana, func() -> void: speak("d5", _dana.P[Monster.HD], 2.), func() -> void: pass)
	Game.I.black_to = 1.
	await _wait(2.4)
	_finish("YOU PUT IT DOWN", ["Dana Whitlock walked you out at 04:12.", "It was her voice you heard. It was always her voice."])


func _finish(title: String, first: Array) -> void:
	mode = "end"
	over = true
	Game.ui.goal("")
	var out: Array = first.duplicate()
	out.append("")
	if not names.is_empty():
		out.append("You killed %d %s:" % [names.size(), "person" if names.size() == 1 else "people"])
		for n in names:
			var s := n.split("|")
			out.append("%s,  %s%s" % [s[0], s[1], "     hands up" if s.size() > 2 else ""])
		out.append("")
		if begged > 0: out.append("%d of them had their hands up." % begged)
	var t := int(Game.now - _began)
	out.append("%d shots,  %d hits,  %d min %02d s" % [Game.player.shots, Game.player.hits, t / 60, t % 60])
	Game.ui.ending(title, out)


# ------------------------------------------------------------------ survival
func survive() -> void:
	mode = "survival"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.I.black = 1.; Game.I.black_to = 0.
	_clear_guest()
	var pl := Game.player
	for d: String in Game.level.doors: Game.level.doors[d].unlock()
	pl.global_position = Vector3(0, 0, -16.2); pl.yaw = 0.; pl.pitch = 0.
	pl.has.shotgun = true; pl.tube = Player.TUBE; pl.shells = 12; pl.spare = 45; pl.bandages = 1
	pl.control = true; pl.torch.visible = true
	pl.give("pistol")
	_flags.up = Game.now
	Game.ui.hint("1  2  or wheel   change gun          V   shove          H   bandage", 9.)
	_began = Game.now
	_wave_t = 3.


func _survival(dt: float) -> void:
	if Game.player.dead or over: return
	if _left <= 0 and _spawns.is_empty():
		_wave_t -= dt
		if _wave_t < 0.: _next_wave()
	elif not _spawns.is_empty():
		_wave_t -= dt
		if _wave_t < 0. and _alive() < 7:
			_wave_t = randf_range(.7, 2.2)
			var k: String = _spawns.pop_back()
			var m := Game.I.spawn(Game.level.away_from(Game.player.global_position), k)
			m.wake()


## the oldest bodies go when nobody is looking, or the floor would fill up
func _tidy(keep: int) -> void:
	var dead: Array = Game.monsters.filter(func(m: Monster) -> bool: return m.dead)
	var c := Game.player.cam
	for m: Monster in dead:
		if dead.size() <= keep: return
		var to: Vector3 = m.P[Monster.HC] - c.global_position
		if to.length() > 7. or to.normalized().dot(-c.global_basis.z) < .2 and to.length() > 2.5:
			dead.erase(m); Game.monsters.erase(m); m.queue_free()


func _next_wave() -> void:
	wave += 1
	_tidy(10)
	var n := 2 + int(wave * 1.4)
	for i in n:
		var r := randf()
		_spawns.append("patient" if r < .20 + wave * .015 else "nurse" if r < .48 else "crew")
	if wave % 4 == 0: _spawns.insert(randi() % _spawns.size(), "brute")
	_left = _spawns.size()
	_wave_t = 2.
	Game.ui.goal("Wave %d" % wave)
	Game.play("chime", null, -14., .7)
	if wave > 1:
		for i in 1 + wave / 3:
			var k: String = ["mags", "shells", "shells", "medkit"].pick_random()
			var p: Vector3 = [Vector3(4.42, .78, -18.86), Vector3(4.6, .78, -16.95), Vector3(-2.62, .78, -31.62), Vector3(4.60, .93, -32.2), Vector3(5.4, .93, -36.7), Vector3(1.66, 1.35, -57.55), Vector3(0, .02, -15.), Vector3(-2.5, .02, -24.6)].pick_random()
			_supply(k, p + Vector3(randf_range(-.06, .06), 0, randf_range(-.06, .06)), randf() * TAU)
		Game.ui.hint("New supplies somewhere on this floor", 5.)


func _lost() -> void:
	over = true
	await _wait(2.4)
	var best := Game.ui.best
	if wave - 1 > best:
		Game.ui.best = wave - 1; Game.ui.apply()
	mode = "end"
	var t := int(Game.now - _began)
	Game.ui.ending("THEY GOT YOU", ["You survived %d %s." % [wave - 1, "wave" if wave == 2 else "waves"], "", "%d killed,  %d shots,  %d hits" % [Game.I.kills, Game.player.shots, Game.player.hits], "%d min %02d s" % [t / 60, t % 60], "", "best: %d" % Game.ui.best])


# ------------------------------------------------------------------ every frame
func _process(dt: float) -> void:
	var pl := Game.player
	sick = lerpf(sick, _base * (.7 + .3 * sin(Game.now * .31)), 1. - exp(-.22 * dt))
	if mode == "menu":
		_menu_cam += dt
		var t := _menu_cam
		pl.cam.global_transform = Transform3D(Basis.from_euler(Vector3(-.03 + sin(t * .23) * .012, .06 + sin(t * .17) * .035, .02)), Vector3(.62 + sin(t * .13) * .10, 1.42, -4.9 - 1.0 * (.5 - .5 * cos(t * .10))))
		return
	if not pl.control or pl.dead or Game.ui.reading():
		_aim = {}
		Game.ui.prompt("")
		return
	if mode == "survival": _survival(dt)
	_aim = _looking_at()
	var text: String = _aim.get("text", "")
	if text == "" and pl.armed and pl.low() and (pl.ammo if pl.gun == "pistol" else pl.tube) == 0 and not pl.arms.busy(): text = "R   reload" if (pl.spare if pl.gun == "pistol" else pl.shells) > 0 else "empty"
	Game.ui.prompt(text)
	if _helper: _comfort(dt)
	if truth and not over: _names(dt)


func _names(dt: float) -> void:
	var pl := Game.player
	if _flags.has("choose") and _dana and not _dana.dead:
		Game.ui.prompt("E   put the gun down")
		if Input.is_action_just_pressed("use") and not Game.I.testing: _put_down()
		return
	var best: Monster = null
	var d := 2.1
	for m in Game.monsters:
		if m.who == "" or m == _dana: continue
		var q := (m.P[Monster.NK] - pl.cam.global_position) * Vector3(1, .5, 1)
		if q.length() < d and q.normalized().dot(-pl.cam.global_basis.z) > .2:
			best = m; d = q.length()
	if best and best != _near:
		_near = best
		var s := best.who.split("|")
		Game.ui.say(s[1].to_upper(), s[0], 4.)
		if not best.has_meta("said"):
			best.set_meta("said", true)
			var id: String = {crew = ["c0", "c1", "c2", "c5", "c3"], nurse = ["c4", "c8", "c6"], patient = ["c9", "c6"], brute = ["c7"]}[best.kind].pick_random()
			voice("v_" + id, best.P[Monster.HD], -4.)


## old blood, put back whenever the effects are wiped
func dress() -> void:
	seed(11)
	var f := func(n: String, p: Vector3, nr: Vector3, s: float, up := Vector3.ZERO) -> void:
		Game.fx.decal(n, p, nr, s, up).modulate = Color(.66, .46, .42)
	var U := Vector3.UP
	for a: Array in [["smear", Vector3(.1, 0, -2.6), U, 1.3, Vector3(.1, 0, 1)], ["smear", Vector3(.25, 0, -3.7), U, 1.3, Vector3(0, 0, 1)], ["smear", Vector3(.1, 0, -5.4), U, 1.4, Vector3(-.1, 0, 1)], ["smear", Vector3(-.2, 0, -6.9), U, 1.4, Vector3(-.2, 0, 1)],
		["pool0", Vector3(-3.55, 0, -1.6), U, 1.5], ["splat1", Vector3(-2.9, 0, -.9), U, .9], ["drip1", Vector3(1.35, 1.25, -4.0), Vector3.BACK, 1.5, U], ["spray0", Vector3(-1.9, 1.7, -4.0), Vector3.BACK, 1.6, Vector3(.6, 1, 0)], ["drip0", Vector3(5.0, 1.55, .1), Vector3.LEFT, 1.4, U], ["splat2", Vector3(.75, 0, 2.3), U, 1.1], ["drip2", Vector3(-1.6, 1.4, -8.1), Vector3.RIGHT, 1.7, U], ["pool1", Vector3(-.7, 0, -9.0), U, 1.4],
		["smear", Vector3(.2, 0, -14.4), U, 1.5, Vector3(.1, 0, 1)], ["smear", Vector3(-.3, 0, -15.8), U, 1.5, Vector3(.5, 0, 1)], ["pool0", Vector3(-1.1, 0, -17.2), U, 1.7], ["spray1", Vector3(3.86, .7, -19.2), Vector3.LEFT, 1.3, Vector3(0, 1, .6)], ["drip1", Vector3(-7., 1.3, -15.2), Vector3.RIGHT, 1.4, U], ["smear", Vector3(-2.4, 0, -21.6), U, 1.6, Vector3(0, 0, 1)], ["splat3", Vector3(2.6, 0, -21.2), U, 1.2],
		["smear", Vector3(-2.6, 0, -24.6), U, 1.6, Vector3(.1, 0, 1)], ["pool1", Vector3(-1.4, 0, -27.3), U, 1.5], ["splat0", Vector3(-3.9, 0, -30.2), U, 1.2], ["drip2", Vector3(2.5, 1.35, -33.2), Vector3.LEFT, 1.5, U], ["smear", Vector3(-1.9, 0, -36.8), U, 1.5, Vector3(.2, 0, 1)], ["smear", Vector3(-2.3, 0, -39.6), U, 1.6, Vector3(-.1, 0, 1)],
		["pool0", Vector3(6.1, 0, -34.3), U, 1.9], ["splat2", Vector3(5.2, 0, -33.4), U, 1.1], ["spray2", Vector3(6.6, 1.4, -39.), Vector3.BACK, 1.5, Vector3(.3, 1, 0)], ["drip0", Vector3(10.3, 1.5, -36.2), Vector3.LEFT, 1.6, U],
		["drip1", Vector3(-3.9, 1.3, -44.8), Vector3.RIGHT, 1.4, U], ["spray0", Vector3(-1.1, 1.2, -50.3), Vector3.LEFT, 1.3, Vector3(0, 1, .4)],
		["smear", Vector3(-2.6, 0, -54.6), U, 1.6, Vector3(0, 0, 1)], ["pool1", Vector3(-3.4, 0, -59.4), U, 1.8], ["splat1", Vector3(-1.2, 0, -63.4), U, 1.3], ["drip2", Vector3(-.6, 1.5, -67.), Vector3.BACK, 1.5, U]]:
		f.call(a[0], a[1], a[2], a[3], a[4] if a.size() > 4 else Vector3.ZERO)
	randomize()
