extends Node
## Plays the room by itself, checks the rules that matter and saves screenshots.
## godot --path . --position 40,40 --resolution 1280x720 -- --test <out dir> <scene>

var out := ""
var n := 0
var fails := 0
var on_foot := OS.has_environment("WALK") ## the story scenes walk everywhere instead of jumping


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	out = a[1]
	Game.I.black_to = 0.
	Game.I.black = 0.
	get_tree().create_timer(140. if a[2] == "intro" or on_foot else 50., true, false, true).timeout.connect(func() -> void:
		print("TEST FAIL timeout"); get_tree().quit(2))
	await wait(.5)
	if a[2] != "intro":
		Engine.time_scale = 1.
		await Game.I.warm()
		await wait(.9)
	await call(a[2])
	print("  window at ", DisplayServer.window_get_position())
	print("TEST ", a[2], " done, fails=", fails, "  fps=", Engine.get_frames_per_second())
	get_tree().quit(1 if fails else 0)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func check(ok: bool, what: String) -> void:
	print("  ", "ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("  shot ", name_, " fps=", Engine.get_frames_per_second())


func open_up() -> void:
	for d: String in Game.level.doors: Game.level.doors[d].unlock()


## every room from a few places, dark with the torch and then with the power on
const VIEWS := {
	hall0 = [Vector3(0, 0, -13.9), Vector3(1.2, 1.1, -23)], hall1 = [Vector3(-5.6, 0, -15.4), Vector3(4.6, 1., -18.6)], hall2 = [Vector3(2.4, 0, -21.6), Vector3(-7, 1.2, -16.8)], desk = [Vector3(5.3, 0, -17.2), Vector3(7, 1.1, -18.8)], hall3 = [Vector3(2.2, 0, -14.4), Vector3(4.2, .9, -19.)],
	ward0 = [Vector3(-2.4, 0, -24.2), Vector3(-2.9, 1.0, -34)], ward1 = [Vector3(-4.4, 0, -27.0), Vector3(-7.5, .9, -29.4)], ward2 = [Vector3(-3.6, 0, -37.6), Vector3(-6.9, 1.2, -34.8)], ward3 = [Vector3(-1.2, 0, -30.4), Vector3(-2.6, .9, -32.4)], ward4 = [Vector3(-3., 0, -40.2), Vector3(-1.6, 1.1, -28)],
	theatre0 = [Vector3(3.5, 0, -34.0), Vector3(8, 1.1, -35.4)], theatre1 = [Vector3(9.4, 0, -31.8), Vector3(5.4, .9, -36)], theatre2 = [Vector3(6.6, 0, -33.4), Vector3(7.2, 1.0, -34.4)],
	link0 = [Vector3(-2.5, 0, -41.9), Vector3(-2.5, 1., -50)], link1 = [Vector3(-2.3, 0, -51.6), Vector3(-3.6, 1.1, -46.)],
	plant0 = [Vector3(-2.5, 0, -54.0), Vector3(-2.2, 1.7, -66)], plant1 = [Vector3(-1.0, 0, -65.4), Vector3(-6.5, 1.5, -58)], plant2 = [Vector3(-3.6, 0, -57.8), Vector3(3.8, 1.8, -60.4)], plant3 = [Vector3(-1.9, 0, -64.6), Vector3(-2.3, 1.4, -67)]}


func rooms() -> void:
	open_up()
	Game.story._set_table()
	Game.player.torch.visible = true
	for v: String in VIEWS:
		look(VIEWS[v][0], VIEWS[v][1]); await wait(.6); await shot("v_" + v)


func lit() -> void:
	open_up()
	Game.story.truth = true
	Game.level.power_on(); await wait(2.4)
	for v: String in VIEWS:
		look(VIEWS[v][0], VIEWS[v][1]); await wait(.6); await shot("w_" + v)


func look(p: Vector3, at: Vector3) -> void:
	var pl := Game.player
	pl.control = true
	pl.global_position = Vector3(p.x, 0, p.z)
	var d := (at - Vector3(p.x, pl._eye if pl._crouch_held else 1.62, p.z)).normalized()
	pl.yaw = atan2(-d.x, -d.z)
	pl.pitch = asin(d.y)


## every kind from the front, close and behind, as you see them and as they are
func kinds() -> void:
	await _line_up(false)


func people() -> void:
	await _line_up(true)


func _line_up(human: bool) -> void:
	Game.player.torch.visible = true
	Game.story.truth = human
	for k: String in Monster.KINDS:
		var m := Game.I.spawn(Vector3(0, 0, -1.4), k, "scenery")
		m._arms = 0.
		if human: m.reveal(true)
		var h: float = m.S
		var pre := ("h_" if human else "k_") + k
		look(Vector3(.35, 0, .95 + (h - 1.) * 2.), Vector3(0, .98 * h, -1.4)); await wait(.7); await shot(pre + "_full")
		look(Vector3(.22, 0, -.40), Vector3(0, 1.55 * h, -1.4)); await wait(.35); await shot(pre + "_face")
		m.yaw = PI * .92; look(Vector3(.30, 0, .55 + (h - 1.) * 2.), Vector3(0, 1.10 * h, -1.4)); await wait(.9); await shot(pre + "_back")
		Game.monsters.erase(m); m.queue_free(); await wait(.1)


## how each of them walks and strikes, side on and coming at you
func gaits() -> void:
	open_up()
	var pl := Game.player
	pl.torch.visible = true
	for k: String in Monster.KINDS:
		pl.health = 100000.
		look(Vector3(-1.2, 0, -17.8), Vector3(3.5, 1.0, -18.4))
		var m := Game.I.spawn(Vector3(2.6, 0, -21.6), k, "hunt")
		m.global_position = Vector3(2.2, 0, -20.6)
		m._reach = 0.
		var from := m.global_position; var t0 := Game.now
		for i in 4:
			await wait(.16); await shot("m_%s_%d" % [k, i]); look(pl.global_position, m.P[Monster.BE] + Vector3(0, .1, 0))
		var gone := m.global_position.distance_to(from) / (Game.now - t0)
		var was := pl.health; var t1 := Game.now
		while m._atk <= 0. and Game.now - t1 < 6.: await wait(.02); look(pl.global_position, m.P[Monster.NK])
		for f: float in [.36, .50]:
			while m._atk > 0. and 1. - m._atk / m._atk_t < f: await get_tree().process_frame
			await shot("m_%s_hit%d" % [k, int(f * 100)])
		await wait(.4)
		check(pl.health < was, "%s walks %.1f m/s, reaches you in %.1f s and hits for %d" % [k, gone, t1 - t0 + (Game.now - t1), int(was - pl.health)])
		Game.monsters.erase(m); m.queue_free(); await wait(.1)


## every kind taken apart, then the same body as a person
func mangle1() -> void:
	await _mangle(["nurse", "patient"])


func mangle2() -> void:
	await _mangle(["brute", "crew"])


func _mangle(l: Array) -> void:
	var pl := Game.player
	pl.torch.visible = true
	for k: String in l:
		var m := Game.I.spawn(Vector3(0, 0, -1.6), k, "scenery")
		var h: float = m.S
		look(Vector3(.3, 0, .55 + (h - 1.) * 3.), Vector3(0, 1.25 * h, -1.6)); await wait(.5)
		m.sever("faL", Vector3(.2, 0, -1), 5.); m.sever("uaR", Vector3(-.2, 0, -1), 5.)
		await hold_at("x_%s_0" % k, after(.12))
		m.pop(Vector3.FORWARD); await hold_at("x_%s_1" % k, after(.10))
		m.die(Vector3.FORWARD, 6., 2); m.halve(Vector3.FORWARD, 6.)
		await hold_at("x_%s_2" % k, after(.30))
		await wait(1.6)
		var at := m.P[Monster.HC].lerp(m.P[Monster.NK], .5)
		var eye := Vector3(clampf(at.x + .3, -1.4, 1.4), 0, at.z + 1.7)
		look(eye if eye.z < 3. else Vector3(eye.x, 0, at.z - 1.7), m.P[Monster.NK].lerp(at, .4)); await wait(.4); await shot("x_%s_3" % k)
		check(at.y < .5 and at.y > .02, "%s lies on the floor (%.2f m up)" % [k, at.y])
		m.reveal(true); await wait(.15); await shot("x_%s_4" % k)
		Game.monsters.erase(m); m.queue_free(); Game.fx.clear(); await wait(.2)


func after(s: float) -> Callable:
	var till := Game.now + s
	return func() -> bool: return Game.now >= till


func room() -> void:
	Game.story._set_table()
	look(Vector3(-.6, 0, 3.2), Vector3(.6, 1.2, -4)); await wait(1.5); await shot("room_dark")
	Game.player.torch.visible = true
	await wait(1.2); await shot("room_torch")
	look(Vector3(1.2, 0, 1.9), Vector3(-5, 1.1, -1.2)); await wait(1.); await shot("room_drawers")
	look(Vector3(-.4, 0, -.9), Vector3(5, 1.2, .6)); await wait(1.); await shot("room_east")


func gun() -> void:
	var pl := Game.player
	pl.torch.visible = true
	look(Vector3(-.5, 0, 2.8), Vector3(.3, 1.4, -4)); pl.arm()
	await wait(.62); await shot("g0_rack"); await wait(1.); await shot("g1_hip")
	var before := pl.ammo
	pl.fire(); await get_tree().process_frame; await shot("g2_fire")
	check(pl.ammo == before - 1, "a shot uses one round")
	await wait(.5)
	pl._aim_held = true; await wait(.6); await shot("g3_ads"); pl.fire(); await wait(.045); await shot("g4_ads_fire"); pl._aim_held = false
	await wait(.4)
	pl.ammo = 1; pl.fire(); await wait(.3); await shot("g5_empty")
	check(pl.arms.parts.slide.position.z > .03, "the slide locks back when empty")


func swap() -> void: # every stage of the reload; time stands still for each picture
	var pl := Game.player
	pl.torch.visible = true
	look(Vector3(-.5, 0, 2.8), Vector3(.3, 1.4, -4)); pl.arm(); await wait(1.5)
	# the hand must travel smoothly: no jumps between the stages
	pl.ammo = 1; pl.fire(); await wait(.4); pl.reload()
	var top := 0.; var when := 0.; var was: Vector3 = pl.arms.transform * pl.arms.hand_l.palm.origin; var t0 := 0.
	while pl.arms.busy():
		await get_tree().process_frame
		var at: Vector3 = pl.arms.transform * pl.arms.hand_l.palm.origin; var step := pl.arms._t - t0
		if step > .001 and at.distance_to(was) / step > top: top = at.distance_to(was) / step; when = pl.arms._t
		was = at; t0 = pl.arms._t
	check(top < 4.2, "the hand moves without jumps (fastest %.1f m/s at %.2f s)" % [top, when])
	await wait(.3)
	pl.ammo = 1; pl.fire(); await wait(.4); pl.reload()
	for t: float in [.24, .80, 1.0, 1.10, 1.46, 1.62]:
		while pl.arms._t < t: await get_tree().process_frame
		Engine.time_scale = 0.0001; await get_tree().process_frame; await shot("r_%03d" % int(t * 100)); Engine.time_scale = 1.
	while pl.arms.busy(): await get_tree().process_frame
	check(pl.ammo == Player.MAG, "reload fills the magazine")
	check(pl.arms.parts.slide.position.z < .001, "the slide is closed again")
	await wait(.5); await shot("r_after")


## stop the clock and take a picture when the hands get there
func hold_at(name_: String, ready: Callable) -> void:
	var began := Time.get_ticks_msec()
	while not ready.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - began > 6000: check(false, "never got to " + name_); return
	Engine.time_scale = 0.0001; await get_tree().process_frame; await shot(name_); Engine.time_scale = 1.


func fastest(what: String, limit: float) -> void: # no hand may jump while the sequence runs
	var a := Game.player.arms
	var top := 0.; var when := ""; var was := [a.transform * a.hand_l.palm.origin, a.transform * a.hand_r.palm.origin]; var t0 := Game.now
	while a.busy():
		await get_tree().process_frame
		var at := [a.transform * a.hand_l.palm.origin, a.transform * a.hand_r.palm.origin]; var step := Game.now - t0
		for i in 2:
			var v: float = at[i].distance_to(was[i]) / maxf(step, .001)
			if at[i].y < at[i].z * .62 - .05 and was[i].y < was[i].z * .62 - .05: continue # both below the edge of the picture
			if step > .001 and v > top: top = v; when = "%s hand at %.2f s %s" % ["left" if i == 0 else "right", a._t, a._phase]
		was = at; t0 = Game.now
	check(top < limit, "%s: hands move without jumps (fastest %.1f m/s, %s)" % [what, top, when])


func pump() -> void:
	var pl := Game.player; var a := pl.arms
	pl.torch.visible = true
	look(Vector3(-.5, 0, 2.8), Vector3(.3, 1.4, -4)); pl.give("pistol"); await wait(1.5)
	pl.give("shotgun")
	await hold_at("p0_cock", func() -> bool: return a._seq == "cock" and a._t > .68)
	while a.busy(): await get_tree().process_frame
	check(pl.gun == "shotgun", "the shotgun is in hand")
	await wait(.5); await shot("p1_hip")
	pl.shells = 9
	var n0 := pl.tube
	pl.fire(); await get_tree().process_frame; await shot("p2_fire")
	check(pl.tube == n0 - 1, "a shot uses one shell")
	await hold_at("p3_pump", func() -> bool: return a._t > .26)
	while a.busy(): await get_tree().process_frame
	pl._aim_held = true; await wait(.7); await shot("p4_ads"); pl.fire(); await wait(.05); await shot("p5_ads_fire"); await fastest("pump", 3.6); pl._aim_held = false


func load_up() -> void:
	var pl := Game.player; var a := pl.arms
	pl.torch.visible = true
	look(Vector3(-.5, 0, 2.8), Vector3(.3, 1.4, -4)); pl.give("shotgun"); pl.shells = 9; await wait(1.4)
	pl.tube = 3; pl.reload()
	await hold_at("p6_in", func() -> bool: return a._phase == "in" and a._pt > .24)
	await hold_at("p7_ready", func() -> bool: return a._phase == "shell" and a._pt > .23)
	await hold_at("p8_port", func() -> bool: return a._phase == "shell" and a._pt > .35)
	await hold_at("p9_push", func() -> bool: return a._phase == "shell" and a._pt > .425)
	pl.fire()
	while a.busy(): await get_tree().process_frame
	check(pl.tube == 4, "a click stops the loading after the shell in hand (%d)" % pl.tube)
	pl.tube = 0; pl.reload(); await fastest("load", 4.6)
	check(pl.tube == mini(6, 8) and pl.shells == 2, "six shells go in one by one (%d, %d left)" % [pl.tube, pl.shells])
	pl.shove(); await hold_at("p10_shove", func() -> bool: return a._t > .16)
	while a.busy(): await get_tree().process_frame
	pl.has.pistol = true; pl.take("pistol"); await fastest("change guns", 5.); check(pl.gun == "pistol", "back to the pistol")
	await wait(.7); pl.shove(); await hold_at("p11_palm", func() -> bool: return a._t > .17)
	await fastest("push", 6.5)


func patch() -> void: # bandage, laying the gun down, the radio
	var pl := Game.player; var a := pl.arms
	pl.torch.visible = true
	look(Vector3(-.5, 0, 2.8), Vector3(.3, 1.4, -4)); pl.give("pistol"); await wait(1.6)
	pl.health = 30.; pl.bandages = 1; pl.heal()
	for t: float in [.62, 1.0, 1.35, 1.7, 2.2, 2.7]: await hold_at("b_%03d" % int(t * 100), func() -> bool: return a._t > t)
	while a.busy(): await get_tree().process_frame
	check(pl.health > 80., "the bandage helps (%d)" % pl.health)
	await wait(.6); await shot("b_after")
	pl.health = 30.; pl.bandages = 1; pl.heal(); await fastest("bandage", 4.)
	a.lay_down()
	for t: float in [.6, 2.4]: await hold_at("l_%03d" % int(t * 100), func() -> bool: return a._t > t)
	while a.busy(): await get_tree().process_frame
	pl.pitch = -.7; await wait(.4); await shot("l_floor"); pl.pitch = 0.
	a.look_at_radio()
	for t: float in [1.0, 1.55, 3.0]: await hold_at("q_%03d" % int(t * 100), func() -> bool: return a._t > t)
	while a.busy(): await get_tree().process_frame
	check(a.bare, "the hands stay empty")


func alive() -> void:
	var pl := Game.player
	pl.torch.visible = true; pl.arm()
	look(Vector3(0, 0, 1.2), Vector3(0, 1.3, -4)); open_up()
	var m := Game.I.spawn(Vector3(0, 0, -6.4)); m.wake()
	await wait(1.6); await shot("mon_door")
	await wait(1.3); await shot("mon_mid")
	var far := m.global_position.distance_to(pl.global_position)
	check(far < 5., "it walks to the player (%.1f m)" % far)
	await wait(1.6); await shot("mon_near")
	await wait(2.4)
	check(pl.health < 100., "it can hurt the player (health %d)" % pl.health)


func aim_at(m: Monster, p: Vector3) -> void:
	var pl := Game.player
	pl.cam.global_position = pl.global_position + Vector3.UP * 1.62
	pl.shoot(pl.cam.global_position, (p - pl.cam.global_position).normalized(), 32., 5.4)


func freeze(name_: String) -> void: # stop time for the picture, so the effects are caught mid flight
	get_tree().paused = true; await get_tree().process_frame; await shot(name_); get_tree().paused = false


func bare(at: Vector3, from: Vector3, aim_y := 1.15) -> Monster:
	Game.player.torch.visible = true
	if not Game.player.armed: Game.player.arm()
	open_up()
	var m := Game.I.spawn(at); m.speed = 0.; m.state = "scenery"
	look(from, Vector3(at.x, aim_y, at.z))
	return m


func gore() -> void:
	var m := await bare(Vector3(.1, 0, -1.4), Vector3(.1, 0, .9))
	await wait(1.3); await freeze("m0_whole")
	aim_at(m, m.P[Monster.NK] - Vector3(0, .12, 0)); await wait(.09); await freeze("m1_hit")
	check(m.wounds > 0, "wounds are recorded")
	await wait(.6)
	aim_at(m, m.P[Monster.EL].lerp(m.P[Monster.WL], .45)); await wait(.15); await freeze("m2_arm")
	check(m.cut.has("faL"), "a forearm comes off")
	await wait(.9); await freeze("m3_stump")
	m.hp = 5.
	seed(5); m.pop(Vector3(0, 0, -1)); m.die(Vector3(0, 0, -1), 5.4, 3); await wait(.09); await freeze("m4_head")
	check(m.dead, "a headshot kills")
	await wait(2.6)
	look(Vector3(m.P[0].x + .9, 0, m.P[0].z + 1.4), m.P[0]); await wait(.8); await freeze("m5_body")
	var top := 0.
	for b in Monster.RAG: top = maxf(top, m.body[b].global_position.y)
	check(top < .75, "the body lies down (highest joint %.2f m)" % top)
	var gap := 0.
	for b in [6, 9, 12, 15]:
		if m.joint.has(b): gap = maxf(gap, (m.body[b].global_position).distance_to(m.body[Monster.PARENT_RB[b]].global_transform * (Monster.REST[Monster.BONE[b][0]] - Monster.REST[Monster.BONE[Monster.PARENT_RB[b]][0]])))
	check(gap < .06, "joints hold together (gap %.3f m)" % gap)


func torn() -> void: # split at the waist, then a head with its spine
	var m := await bare(Vector3(.1, 0, -1.3), Vector3(.1, 0, 1.0), 1.0)
	await wait(1.)
	m.hp = 1.; m.limb.torso = 10.
	aim_at(m, m.P[Monster.BE]); await wait(.13); await freeze("t1_split")
	check(m.halved and m.dead, "a body can be torn in half")
	await wait(.35); await freeze("t2_split")
	await wait(2.4)
	var d: float = m.body[0].global_position.distance_to(m.body[2].global_position)
	check(d > .35, "the halves come apart (%.2f m)" % d)
	var mid: Vector3 = (m.body[0].global_position + m.body[2].global_position) * .5
	look(mid + Vector3(.7, 0, 1.6), mid); await wait(.7); await freeze("t3_halves")
	var h := await bare(Vector3(1.0, 0, 1.6), Vector3(-.5, 0, 2.7), 1.35)
	await wait(.8)
	h.sever("head", Vector3(1, .1, -.7).normalized(), 5.4); h.die(Vector3(1, 0, -.7).normalized(), 5.4, 3); await wait(.16); await freeze("t4_spine")
	check(h.cut.has("head"), "a head comes off")
	await wait(2.2)
	var at: Vector3 = h.body[3].global_transform * Vector3(0, .12, 0)
	look(at + (Vector3(0, 0, 1.) - at).normalized() * Vector3(1.1, 0, 1.1), at); await wait(.7); await freeze("t5_head")


func legs() -> void:
	var m := await bare(Vector3(0, 0, -2.6), Vector3(.3, 0, 1.4), .6)
	m.speed = 1.6; m.state = "idle"; m.wake()
	await wait(.5)
	for i in 2: aim_at(m, m.P[Monster.KL].lerp(m.P[Monster.AL], .4)); await wait(.1)
	check(m.cut.has("shL") and m.crawl and not m.dead, "losing a leg makes it crawl")
	await freeze("l0_leg"); await wait(1.5); await freeze("l1_crawl")
	var a := m.global_position
	await wait(1.); check(m.global_position.distance_to(a) > .2, "it keeps coming on its hands")


func hitch() -> void: # the longest frame while everything goes off
	Game.I.slowmo = true
	var m := await bare(Vector3(.1, 0, -1.4), Vector3(.1, 0, .9))
	await wait(.8)
	var worst := [0.]
	var last := [Time.get_ticks_usec()]
	var watch := func() -> void:
		var n_ := Time.get_ticks_usec(); worst[0] = maxf(worst[0], (n_ - last[0]) / 1000.); last[0] = n_
	last[0] = Time.get_ticks_usec(); get_tree().process_frame.connect(watch)
	for w: Array in [["one hit", 12], ["arm off", 6], ["killed and halved", 2]]:
		worst[0] = 0.
		if w[1] == 2: m.hp = 1.; m.limb.torso = 1.
		aim_at(m, m.P[Monster.EL].lerp(m.P[Monster.WL], .45) if w[1] == 6 else m.P[Monster.BE])
		for i in 50: await get_tree().process_frame
		print("  worst frame, %s: %.1f ms" % [w[0], worst[0]])
		check(worst[0] < 60., "no stutter: " + w[0])
	check(m.halved, "it was torn in half")


func crowd() -> void: # worst case for speed: four alive, bodies on the floor, blood everywhere
	var pl := Game.player
	pl.torch.visible = true; pl.arm(); open_up()
	look(Vector3(0, 0, 3.), Vector3(0, 1., -4))
	for i in 7:
		var m := Game.I.spawn(Vector3(randf_range(-1.2, 1.2), 0, randf_range(-3, -1)))
		if i < 3:
			await wait(.1); m.hp = 1.; aim_at(m, m.P[Monster.NK])
		else:
			m.speed = 0.; m.wake()
	pl.health = 1e6
	for i in 30: fx_spam(); await wait(.05)
	var f0 := Engine.get_frames_drawn(); var t0 := Time.get_ticks_msec()
	await wait(4.)
	var fps := (Engine.get_frames_drawn() - f0) * 1000. / (Time.get_ticks_msec() - t0)
	await shot("crowd")
	check(fps > 45., "runs smoothly with 7 bodies (%.0f fps)" % fps)


func fx_spam() -> void:
	Game.fx.splat(Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), Vector3.UP, randf_range(.3, 1.))


func _measure(label: String) -> float:
	await wait(.5)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var f0 := Engine.get_frames_drawn(); var t0 := Time.get_ticks_usec(); var g := 0.; var c := 0.; var k := 0
	while Time.get_ticks_usec() - t0 < 1300000:
		await get_tree().process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(rid); c += RenderingServer.viewport_get_measured_render_time_cpu(rid); k += 1
	var fps := (Engine.get_frames_drawn() - f0) * 1e6 / (Time.get_ticks_usec() - t0)
	print("  %-22s %5.0f fps   gpu %5.2f ms   cpu %5.2f ms" % [label, fps, g / k, c / k])
	return fps


func perf() -> void: # what does each effect cost at this size?
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("  screen ", DisplayServer.screen_get_size(), " @", DisplayServer.screen_get_refresh_rate(), "Hz  render ", get_viewport().get_visible_rect().size, " window ", DisplayServer.window_get_size())
	var pl := Game.player
	pl.torch.visible = true; pl.arm(); open_up()
	look(Vector3(-.6, 0, 3.2), Vector3(.6, 1.2, -4))
	var m := Game.I.spawn(Vector3(0, 0, -2.4)); m.speed = 0.
	await wait(1.)
	var e := Game.I.env
	await _measure("everything on")
	for f: String in ["sdfgi_enabled", "ssao_enabled", "ssil_enabled", "ssr_enabled", "volumetric_fog_enabled", "glow_enabled"]:
		e.set(f, false); await _measure("without " + f.trim_suffix("_enabled")); e.set(f, true)
	m.visible = false; await _measure("without monster"); m.visible = true
	pl.arms.visible = false; await _measure("without gun"); pl.arms.visible = true
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2; get_viewport().scaling_3d_scale = .67; await _measure("FSR2 at 67%")


func where() -> void: # where do the pieces of a torn body go?
	for run_ in 3:
		var m := await bare(Vector3(.1, 0, -1.3), Vector3(.1, 0, 1.0), 1.0)
		await wait(.6)
		m.hp = 1.; m.limb.torso = 10.
		aim_at(m, m.P[Monster.BE])
		for i in 8:
			print("  %.1fs  hips %s v%.1f   chest %s v%.1f" % [i * .25, m.body[0].global_position.snapped(Vector3.ONE * .01), m.body[0].linear_velocity.length(), m.body[2].global_position.snapped(Vector3.ONE * .01), m.body[2].linear_velocity.length()])
			await wait(.25)
		var d: float = m.body[0].global_position.distance_to(m.body[2].global_position)
		check(d < 2.4, "the halves stay in the same place (%.2f m apart)" % d)


func intro() -> void: # the real opening, the pistol and the first two of them, played by a bot
	var st: Story = Game.story
	st.mode = "story"
	Game.I.black = 1.; Game.I.black_to = 1.
	Engine.time_scale = 2.
	st._set_table()
	st._opening()
	await wait(9.); await shot("i0_bed")
	while not Game.player.control: await get_tree().process_frame
	await wait(.5); await shot("i1_up")
	check(not Game.player.armed, "you start without a gun")
	look(Vector3(.75, 0, 1.0), Vector3(1.62, .892, .30)); await wait(.6)
	check(st._aim.get("id", "") == "pistol", "the pistol can be reached"); await shot("i2_table")
	st.use(); await wait(1.5)
	check(Game.player.armed, "you pick the pistol up")
	look(Vector3(0, 0, 2.2), Vector3(0, 1.3, -4.))
	var until := Time.get_ticks_msec() + 30000
	while Game.I.kills < 2 and Time.get_ticks_msec() < until and not Game.player.dead:
		await wait(.42)
		bot()
	await shot("i3_after")
	check(Game.I.kills >= 2, "two of them killed (%d), health %d, %d shots" % [Game.I.kills, Game.player.health, Game.player.shots])


func bot() -> void: # looks at the nearest one it can see and shoots
	var pl := Game.player
	var foe: Monster = null
	for m in Game.monsters:
		if m.dead or m.state in ["still", "scenery"] or Game.ray(pl.cam.global_position, m.P[Monster.NK], 1): continue
		if foe == null or m.global_position.distance_to(pl.global_position) < foe.global_position.distance_to(pl.global_position): foe = m
	if foe == null: return
	var p: Vector3 = foe.P[[Monster.NK, Monster.BE, Monster.EL, Monster.KL].pick_random()]
	var d := (p - pl.cam.global_position).normalized()
	pl.yaw = atan2(-d.x, -d.z); pl.pitch = asin(d.y)
	await get_tree().process_frame
	if (pl.ammo if pl.gun == "pistol" else pl.tube) > 0: pl.fire()
	else: pl.reload()


func slowwhere() -> void: # the same, through the game's own slow motion
	Game.I.slowmo = true
	await where()


func _cost(label: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await wait(.3)
	var t0 := Time.get_ticks_usec(); var f0 := Engine.get_frames_drawn(); var g := 0.; var c := 0.; var p := 0.; var q := 0.; var k := 0
	while Time.get_ticks_usec() - t0 < 1200000:
		await get_tree().process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(rid); c += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		p += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.; q += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.; k += 1
	print("  %-26s %4.0f fps  gpu %5.1f  draw-cpu %4.1f  scripts/frame %5.1f  physics/tick %5.2f ms  tris %.1fM" % [label, (Engine.get_frames_drawn() - f0) * 1e6 / (Time.get_ticks_usec() - t0), g / k, c / k, p / k, q / k, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])


func cost() -> void: # what makes a crowd slow?
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var pl := Game.player
	pl.torch.visible = true; pl.arm(); open_up()
	look(Vector3(0, 0, 3.), Vector3(0, 1., -4))
	await _cost("empty room")
	var t0 := Time.get_ticks_usec()
	for i in 4:
		var m := Game.I.spawn(Vector3(-1.2 + i * .8, 0, -2.)); m.speed = 0.; m.wake()
	print("  one spawn takes %.1f ms" % ((Time.get_ticks_usec() - t0) / 4000.))
	pl.health = 1e6
	await _cost("4 alive")
	for m in Game.monsters: m._shade.visible = false #GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _cost("4 alive, no body shadows")
	for m in Game.monsters: m.visible = false; m.skel.visible = false
	await _cost("4 alive, not drawn")
	for m in Game.monsters: m.set_physics_process(false); m.set_process(false)
	await _cost("4 frozen, not drawn")


func lens() -> void: # blood on the camera should look soft
	var pl := Game.player
	pl.arm(); pl.torch.visible = true
	look(Vector3(0, 0, 2.2), Vector3(0, 1.3, -4.)); await wait(1.2)
	pl.blood_lens = 1.
	await get_tree().process_frame; await get_tree().process_frame
	check(pl.blood_lens > .9, "the lens can be bloodied")
	await shot("lens")
	await wait(7.)
	check(pl.blood_lens == 0., "it clears by itself")


func air() -> void: # steam, breath, what a quick turn looks like
	open_up()
	Game.player.torch.visible = true
	for v: Array in [["air_link", Vector3(-2.9, 0, -45.6), Vector3(-1.6, 1.3, -49.4)], ["air_plant", Vector3(-6.0, 0, -56.0), Vector3(-9.0, 2.0, -60.4)], ["air_ward", Vector3(-4.4, 0, -29.2), Vector3(-7.3, 1.9, -31.0)]]:
		look(v[1], v[2]); await wait(1.6); await shot(v[0])
	check(Game.I.steam.size() == 5, "five leaks")
	var m := Game.I.spawn(Vector3(0, 0, -1.2), "nurse", "scenery", 0.)
	look(Vector3(0, 0, .2), Vector3(0, 1.45, -1.2)); await wait(.3)
	for i in 6:
		m._mist_t = 0.; Game.player._puff_t = 0.; await wait(.22)
		if i == 5: await shot("air_breath")
	Game.monsters.erase(m); m.queue_free()
	Game.player.give("pistol"); look(Vector3(0, 0, -14.2), Vector3(-6, 1.2, -18)); await wait(1.2)
	await shot("air_sharp")
	for i in 5: # turning
		Game.player.yaw -= .05
		await get_tree().process_frame
	Game.player.yaw -= .05
	await shot("air_turn")
	print("  shutter ", Game.I._mb.material_override.get_shader_parameter("shutter"))
	var k := Game.I.spawn(Vector3(-2.5, 0, -19.), "crew"); k.wake()
	await wait(2.2)
	check(Game.tension > .25, "fear rises when one is after you (%.2f)" % Game.tension)
	print("  music at %.0f dB" % Game.I._tense.volume_db)


func rise_floor() -> void: # everybody gets up off the floor
	open_up()
	Game.player.torch.visible = true
	for k: String in Monster.KINDS:
		look(Vector3(-.9, 0, -15.4), Vector3(1.2, .5, -18.2))
		var m := Game.I.spawn(Vector3(1.2, 0, -18.2), k, "idle", -.9)
		m.lie(); await wait(.35); await shot("u_%s_0" % k)
		Game.player.health = 9999.; m._doze = 0.; m.rise()
		for i in range(1, 5):
			while m._st < float(m._script[-1][0]) * i * .24 and m.state == "rising": await get_tree().process_frame
			await shot("u_%s_%d" % [k, i])
		var low := 9.
		for p in m.P: low = minf(low, p.y)
		check(low > -.06, "%s: nothing sinks into the floor (lowest %.2f)" % [k, low])
		while m.state == "rising": await wait(.05)
		check(m.state == "hunt", "%s gets up in %.1f s and comes" % [k, float(m._script[-1][0])])
		Game.monsters.erase(m); m.queue_free(); await wait(.1)


func rise_bed() -> void: # and out of the beds, on both sides of the ward
	open_up()
	var st := Game.story
	Game.player.torch.visible = true
	for a: Array in [["w", -6.55, -28.6, 1., Vector3(-4.3, 0, -27.0)], ["e", 1.55, -25.2, -1., Vector3(-.6, 0, -26.9)], ["r", -6.55, -35.0, -1., Vector3(-4.2, 0, -36.6)]]:
		look(a[4], Vector3(a[1], .8, a[2]))
		var m := Game.I.spawn(Vector3(a[1], 0, a[2]), "patient")
		st._bed(m, a[1] < 0., a[3])
		await wait(.5); await shot("b_%s_0" % a[0])
		Game.player.health = 9999.; m.rise()
		for i in range(1, 5):
			while m._st < float(m._script[-1][0]) * i * .24 and m.state == "rising": await get_tree().process_frame
			await shot("b_%s_%d" % [a[0], i])
		while m.state == "rising": await wait(.05)
		var from := m.global_position
		await wait(2.2)
		check(m.global_position.distance_to(from) > .7 or m._atk > 0. or m.global_position.distance_to(Game.player.global_position) < 1.4, "patient %s leaves the bed and comes (%.1f m)" % [a[0], m.global_position.distance_to(from)])
		Game.monsters.erase(m); m.queue_free(); await wait(.1)


func hands() -> void: # the ones who never attack
	open_up()
	Game.player.torch.visible = true
	for k: String in Monster.KINDS:
		Game.player._crouch_held = false
		look(Vector3(0, 0, -14.4), Vector3(0, 1.2, -18.4))
		var m := Game.I.spawn(Vector3(0, 0, -18.4), k, "idle"); m.plead()
		await wait(.5); await shot("q_%s_far" % k)
		look(Vector3(0, 0, -16.2), Vector3(0, .95, -18.4)); await wait(2.4); await shot("q_%s_near" % k)
		check(m.state == "still" and Game.player.health >= 100., "%s keeps the hands up and does nothing" % k)
		m.reveal(true); await wait(.3); await shot("q_%s_man" % k); m.reveal(false)
		Game.monsters.erase(m); m.queue_free(); await wait(.1)


func calm() -> void: # sit down, do nothing: the way out that nobody tells you about
	open_up()
	var pl := Game.player; var st := Game.story
	pl.torch.visible = true; pl.give("pistol"); st.mode = "story"; st._flags.up = 0.
	for f: String in ["hall", "ward", "theatre", "link", "plant"]: st._flags[f] = 0.
	look(Vector3(0, 0, -15.0), Vector3(0, 1.0, -21.))
	var m := Game.I.spawn(Vector3(-1.2, 0, -21.6), "crew", "hunt"); var o := Game.I.spawn(Vector3(1.4, 0, -22.2), "nurse", "hunt")
	pl._crouch_held = true
	var t := 0.
	while m.state == "hunt" and o.state == "hunt" and t < 16.: await wait(.1); t += .1; pl.health = 100.
	check(m.state == "calm" and o.state == "calm", "both of them stop after %.1f s" % t)
	await wait(1.0); look(pl.global_position, (m.P[Monster.NK] + o.P[Monster.NK]) * .5); await wait(.3); await shot("c_stop")
	t = 0.
	while (st._helper == null or st._helper._hold < .82) and t < 12.: await wait(.05); t += .05; if st._helper: look(pl.global_position, st._helper.P[Monster.NK] - Vector3(0, .1, 0))
	check(st._helper != null and st._helper._hold > .8, "one kneels and holds out a hand (%.1f s)" % t)
	await wait(.3); await shot("c_hand")
	if st._helper == null: return
	for i in 60:
		if st._helper.known: break
		await wait(.05)
	check(st._helper.known, "the picture flickers into a person"); await shot("c_flicker")
	st.use()
	for i in 7: await wait(.85); await shot("c_take%d" % i)
	check(st.truth and st.over, "the hand is taken")
	await wait(7.); await shot("c_end")
	check(st.mode == "end" and Game.I.kills == 0, "ending shown with nobody killed")


# ------------------------------------------------------------------ the whole story, played quickly
func _until(f: Callable, limit: float, what: String) -> bool:
	var t := 0.
	while not f.call() and t < limit:
		await wait(.05); t += .05
	check(f.call(), what + ("  (%.1f s)" % t))
	return f.call()


func _at_item(id: String, from: Vector3) -> void: # walk up to it, look at it, press E
	var st := Game.story
	for d in st.items:
		if d.id == id:
			if on_foot: await _walk(from); from = Game.player.global_position
			look(from, d.at); await wait(.12)
			var seen: String = st._looking_at().get("id", "nothing")
			check(seen == id, "standing at %s, E is for %s" % [id, seen])
			await shot("st_" + id)
			(d.act as Callable).call()
			return
	check(false, "there is no " + id)


func _kill_all(why: String) -> void:
	for m in Game.monsters.duplicate():
		if not m.dead and m.state != "still":
			m.hp = 0.; m.die(Vector3(0, 0, -1), 5., 2)
	await wait(.2)
	print("  killed everybody ", why, ": ", Game.I.kills, " so far")


func _walk(to: Vector3) -> void: # along the same paths the others use, pushing doors open on the way
	var pl := Game.player; var t := 0.; var from := pl.global_position; to.y = 0.
	var slow := 0.; var was := from
	while t < 40.:
		var dir := (to - pl.global_position) * Vector3(1, 0, 1)
		if dir.length() < .35: break
		for p in NavigationServer3D.map_get_path(pl.get_world_3d().navigation_map, pl.global_position, to, true):
			var e: Vector3 = (p - pl.global_position) * Vector3(1, 0, 1)
			if e.length() > .30: dir = e; break
		dir = dir.normalized(); pl.yaw = atan2(-dir.x, -dir.z); pl.pitch = 0.; pl._move_held = Vector2(0, -1); pl.health = 100.
		await wait(.05); t += .05
		if pl.global_position.distance_to(was) > .3: was = pl.global_position; slow = 0.
		else: slow += .05
		if slow > 3.: break
	pl._move_held = Vector2.ZERO
	var off := ((to - pl.global_position) * Vector3(1, 0, 1)).length()
	check(off < .45, "walked %.0f m to %s in %.0f s, stopped %.2f m from it at %s" % [from.distance_to(to), to, t, off, pl.global_position])


func _go(p: Vector3) -> void:
	if on_foot: await _walk(p); return
	Game.player.global_position = Vector3(p.x, 0, p.z); Game.player.health = 100.
	await wait(.25)


func story1() -> void: # waking up, the pistol, the corridor, the hall, the shotgun
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	st.begin(); await wait(2.6); await shot("st_wake"); st._skip = true; Game.ui.skip = true
	await _until(func() -> bool: return st._flags.has("up"), 12., "awake and on your feet")
	await wait(.5); await shot("st_up")
	await _at_item("note_mortuary", Vector3(3.0, 0, 1.2)); await wait(.2); check(Game.ui.reading(), "the note opens"); await shot("st_note"); st.use(); check(not Game.ui.reading(), "and closes")
	await _at_item("pistol", Vector3(.9, 0, .9))
	check(pl.armed and pl.gun == "pistol", "pistol in hand")
	await _until(func() -> bool: return st._flags.has("first"), 9., "the door bursts open"); check(Game.level.doors.d1.locked == false, "door unlocked")
	look(Vector3(0, 0, .6), Vector3(0, 1.1, -4.)); await wait(1.2); await shot("st_first")
	await _kill_all("in the mortuary")
	await _until(func() -> bool: return st._flags.has("second"), 9., "a second one comes")
	await _kill_all("in the corridor")
	await _until(func() -> bool: return st._flags.has("go"), 5., "the way on is open")
	check(not Game.level.doors.d2.locked, "hall door unlocked")
	await _go(Vector3(0, 0, -14.4)); await wait(.4); check(st._flags.has("hall") and Game.monsters.filter(func(m: Monster) -> bool: return not m.dead).size() >= 3, "somebody waits in the hall")
	look(Vector3(0, 0, -14.4), Vector3(-1, 1., -20.)); await shot("st_hall")
	await _kill_all("in the hall")
	await _at_item("call", Vector3(-5.9, 0, -17.6)); await wait(.3); check(st._flags.has("lift"), "the lift has no power")
	await _at_item("shotgun", Vector3(5.6, 0, -18.7)); check(pl.has.shotgun and pl.shells == 6, "shotgun taken")
	await _at_item(st.items.filter(func(d: Dictionary) -> bool: return d.id.begins_with("shells") and d.at.z > -20.)[0].id, Vector3(5.7, 0, -18.7)); check(pl.shells == 14, "shells taken")
	await _until(func() -> bool: return Game.monsters.filter(func(m: Monster) -> bool: return m.state == "hunt").size() >= 2, 9., "they come out of the ward")
	print("  gun in hand: ", pl.gun, ", names: ", st.names)
	check(st.names.size() == Game.I.kills, "every kill has a name")


func story2() -> void: # the ward, the theatre, the key, the flooded tunnel, the plant room, the big one, the switch
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	open_up(); Game.level.doors.d6.locked = true
	st._set_table(); st.mode = "story"; for f: String in ["up", "first", "clear", "second", "go", "hall", "lift"]: st._flags[f] = 0.
	pl.torch.visible = true; pl.control = true; pl.give("shotgun"); pl.shells = 12
	await _go(Vector3(-2.5, 0, -24.4)); await wait(.4)
	check(Game.monsters.filter(func(m: Monster) -> bool: return m.state == "lying").size() == 5, "five lie in their beds")
	look(Vector3(-2.5, 0, -24.4), Vector3(-2.4, 1., -32)); await shot("st_ward")
	await _go(Vector3(-2.5, 0, -30.4)); await wait(.6); print("  awake: ", Game.monsters.filter(func(m: Monster) -> bool: return m.state in ["rising", "hunt"]).size())
	await _kill_all("in the ward")
	await _go(Vector3(-2.5, 0, -42.4)); await wait(.3); await _go(Vector3(-2.5, 0, -51.9)); await _at_item("d6", Vector3(-2.5, 0, -51.9)); await wait(.3); check(st._flags.has("d6") and Game.level.doors.d6.locked, "plant room is locked")
	await _go(Vector3(3.6, 0, -34.)); await wait(.4); look(Vector3(3.6, 0, -34.), Vector3(8.6, 1.1, -36.5)); await wait(.4); await shot("st_theatre")
	check(Game.monsters.filter(func(m: Monster) -> bool: return m.state == "still").size() >= 3, "two hold their hands up in the theatre, one in the tunnel")
	await _at_item("key", Vector3(7.1, 0, -33.1)); check(st._flags.has("key"), "key taken")
	await _go(Vector3(-2.5, 0, -51.9)); await _at_item("d6", Vector3(-2.5, 0, -51.9))
	await _until(func() -> bool: return not Game.level.doors.d6.locked, 4., "plant room unlocked")
	await _kill_all("on the way"); await _go(Vector3(-2.5, 0, -55.)); await wait(.4); check(st._flags.has("brute") and st._flags.brute is Monster, "the big one is there")
	look(Vector3(-2.5, 0, -55.), Vector3(2.6, 1.3, -63.)); await wait(.6); await shot("st_plant")
	var b: Monster = st._flags.brute
	b.hp = 320.; await wait(.2); check(st._flags.has("half"), "more come when it is half dead")
	await _kill_all("in the plant room")
	await _until(func() -> bool: return st.items.any(func(d: Dictionary) -> bool: return d.id == "lever"), 5., "the breaker can be thrown")
	await _at_item("lever", Vector3(-2.4, 0, -65.2))
	await _until(func() -> bool: return st.truth, 5., "the lights come on")
	await wait(1.2); look(Vector3(-2.0, 0, -65.0), Vector3(-2.5, .4, -58.)); await wait(.5); await shot("st_truth")
	check(Game.monsters.all(func(m: Monster) -> bool: return m.known), "everybody is seen as they are")
	check(not st.items.any(func(d: Dictionary) -> bool: return d.id.begins_with("mags") or d.id.begins_with("shells")), "no more ammunition lies about")


func _after_the_lights(quick := false) -> void:
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	open_up(); st._set_table(); st.mode = "story"
	for f: String in ["up", "first", "clear", "second", "go", "hall", "lift", "ward", "theatre", "link", "plant", "lever", "key"]: st._flags[f] = 0.
	pl.torch.visible = true; pl.control = true; pl.give("pistol")
	for a: Array in [[Vector3(-2.2, 0, -47.), "crew"], [Vector3(-2.8, 0, -29.), "nurse"], [Vector3(-.4, 0, -20.4), "crew"]]:
		var m := Game.I.spawn(a[0], a[1]); await wait(.05); m.begged = a[1] == "nurse"; m.die(Vector3(.3, 0, 1), 6., 2)
	await _go(Vector3(-2.4, 0, -64.)); st._throw(); await wait(3.)
	check(st.truth and Game.level.power, "power and truth")
	if quick:
		st._flags.back1 = 0.; st._flags.back2 = 0.; Game.ui.skip = true; await _go(Vector3(-3.4, 0, -17.2)); await _until(func() -> bool: return st._flags.has("choose"), 14., "Dana is here"); Game.ui.skip = false; await wait(1.5); look(pl.global_position, st._dana.P[Monster.NK]); return
	await _go(Vector3(-2.5, 0, -50.4)); look(Vector3(-2.5, 0, -50.4), Vector3(-2.4, .3, -47)); await wait(.6); await shot("st_back1")
	await _go(Vector3(-2.6, 0, -27.4)); look(Vector3(-2.6, 0, -27.0), Vector3(-2.7, .2, -29.)); await wait(.8); await shot("st_back2")
	await _go(Vector3(-.6, 0, -18.6)); look(Vector3(-.6, 0, -18.6), Vector3(-7, 1.3, -17.)); await wait(1.2); check(st._dana != null, "the lift opens, somebody is in it"); await shot("st_lift")
	await _go(Vector3(-3.4, 0, -17.2)); look(Vector3(-3.4, 0, -17.2), Vector3(-7, 1.3, -17.)); await wait(2.); await shot("st_dana")
	await _until(func() -> bool: return st._flags.has("choose"), 34., "she has said it")
	look(pl.global_position, st._dana.P[Monster.NK]); await wait(.3); await shot("st_choose")


func story3() -> void: # you put the gun down
	await _after_the_lights(true)
	var st := Game.story
	await shot("st_face"); st._put_down(); await wait(2.6); await shot("st_down0"); await wait(1.4); await shot("st_down"); await wait(5.4); await shot("st_radio")
	for i in 7: await wait(1.7); await shot("st_join%d" % i)
	await _until(func() -> bool: return st.mode == "end", 14., "ending"); await wait(9.); await shot("st_end_down")


func story4() -> void: # you shoot
	await _after_the_lights()
	var st := Game.story; var pl := Game.player
	look(pl.global_position, st._dana.P[Monster.NK]); await wait(.1)
	for i in 6:
		if st._dana.dead: break
		pl.fire(); await wait(.35); look(pl.global_position, st._dana.P[Monster.NK])
	check(st._dana.dead and st.over, "she is dead"); await wait(.8); await shot("st_shot")
	await _until(func() -> bool: return st.mode == "end", 14., "ending"); await wait(9.); await shot("st_end_shot")


## is everything that lies about really lying on something?
func lying() -> void:
	open_up(); Game.story._set_table(); await wait(.3)
	for d in Game.story.items:
		if d.node == null: continue
		var box := AABB(); var first := true
		for m: MeshInstance3D in d.node.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = m.global_transform * m.get_aabb()
			box = b if first else box.merge(b); first = false
		var under := 9.; var over := 0
		for i in 9: # nine points of its footprint
			var p := Vector3(lerpf(box.position.x, box.end.x, .12 + .38 * (i % 3)), box.position.y + .06, lerpf(box.position.z, box.end.z, .12 + .38 * (i / 3)))
			var h := Game.ray(p, p + Vector3.DOWN * 1.2, 1)
			if h:
				under = minf(under, box.position.y - h.position.y)
				if box.position.y - h.position.y < .03: over += 1
		print("  %-18s at %s  gap %.3f  on something at %d of 9 points" % [d.id, d.at, under, over])
		check(absf(under) < .02 or d.id in ["shotgun", "note_plant"], d.id + " rests on something")
	for v: Array in [["l_note", Vector3(2.9, 0, 1.6), "note_mortuary"], ["l_hall", Vector3(5.5, 0, -17.6), "note_hall"], ["l_ward", Vector3(-2.6, 0, -30.3), "note_ward"], ["l_theatre", Vector3(4.6, 0, -33.2), "note_theatre"], ["l_plant", Vector3(-1.6, 0, -65.2), "note_plant"], ["l_key", Vector3(7.2, 0, -33.0), "key"]]:
		for d in Game.story.items:
			if d.id == v[2]: Game.player.torch.visible = true; look(v[1], d.at); await wait(.5); await shot(v[0])


func menus() -> void: # the first screen, settings, pause
	var ui := Game.ui
	Game.story.menu(); Game.I.black = 0.; await wait(1.2); await shot("n_menu")
	ui.settings(ui.menu); await wait(.2); await shot("n_settings"); ui.close_menu()
	Game.story.survive(); Game.I.black = 0.; await wait(1.5); await shot("n_survive")
	Game.I.pause(true); await RenderingServer.frame_post_draw; await wait(.2); await shot("n_pause"); check(get_tree().paused, "paused")
	var was := Game.now
	await wait(.4); check(absf(Game.now - was) < .01, "nothing moves while paused"); Game.I.pause(false); await wait(.2); check(not get_tree().paused and Game.now > was, "and goes on")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func waves() -> void: # survival: four waves with everybody dying at once, then you
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	st.survive(); Game.I.black = 0.; await wait(.6)
	check(pl.has.pistol and pl.has.shotgun and pl.control, "both guns")
	for w in range(1, 5):
		await _until(func() -> bool: return st.wave == w, 14., "wave %d begins" % w)
		var seen := {}
		var t := 0.
		while (st._left > 0 or not st._spawns.is_empty()) and t < 40.:
			await wait(.4); t += .4; pl.health = 100.
			for m in Game.monsters.duplicate():
				if not m.dead:
					seen[m.kind] = int(seen.get(m.kind, 0)) + 1
					check(m.global_position.distance_to(pl.global_position) > 1.0 or m.state == "hunt", "nobody appears on top of you")
					m.hp = 0.; m.die(Vector3(0, 0, -1), 4., 2)
		print("  wave %d: %s in %.0f s, %d bodies" % [w, seen, t, Game.monsters.size()])
		if w == 4: check(seen.has("brute"), "the big one comes in the fourth")
	await shot("n_wave")
	print("  supplies: ", st.items.map(func(d: Dictionary) -> String: return d.id))
	check(st.items.size() > 0, "supplies were put out")
	pl.global_position = Vector3(-2.5, 0, -40.)
	await _until(func() -> bool: return st.wave == 5, 14., "wave 5 begins")
	await wait(.3); check(Game.monsters.filter(func(m: Monster) -> bool: return m.dead).size() <= 10, "old bodies are cleared away unseen")


func lost() -> void:
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	st.wave = 4; st.survive(); Game.I.black = 0.
	await _until(func() -> bool: return st.wave == 5, 14., "wave 5 begins")
	await _until(func() -> bool: return st._alive() > 0, 9., "they come")
	pl.hurt(500., pl.global_position + Vector3(0, 0, -1)); await wait(.6); await shot("n_dead"); check(pl.dead, "you can die")
	await _until(func() -> bool: return st.mode == "end", 14., "the end is shown"); await wait(6.); await shot("n_lost")


func death() -> void: # in the story you wake up where you last were safe
	Engine.time_scale = 2.
	var st := Game.story; var pl := Game.player
	open_up(); st._set_table(); st.mode = "story"; for f: String in ["up", "first", "clear", "second", "go"]: st._flags[f] = 0.
	pl.torch.visible = true; pl.control = true; pl.give("pistol")
	await _go(Vector3(0, 0, -14.4)); await wait(.5)
	check(st._cp.name == "hall", "checkpoint: hall")
	await _go(Vector3(-2., 0, -19.)); await wait(1.); pl.ammo = 0; pl.spare = 0
	pl.hurt(500., pl.global_position + Vector3(0, 0, -1)); await wait(1.2); check(Game.I.black > .3, "dark")
	await _until(func() -> bool: return not pl.dead, 12., "back on your feet"); await wait(2.2)
	check(pl.global_position.distance_to(Vector3(0, 0, -14.1)) < .4 and pl.health == 100. and pl.ammo >= 10, "at the checkpoint, patched up, with a few rounds")
	check(Game.monsters.all(func(m: Monster) -> bool: return m.dead or m.global_position.distance_to(pl.global_position) > 3.), "nobody next to you")
	await shot("n_back")


func dana() -> void: # her face, near, in the light of the ending
	open_up(); Game.story.truth = true; Game.level.power = true
	var pl := Game.player; pl.torch.visible = true; Game.ui.visible = false
	for l: Dictionary in Game.level.lamps:
		if l.mains: l.t0 = -9.
	var m := Game.I.spawn(Vector3(-4.6, 0, -17.), "crew", "scenery"); m.guise = "man_dana"; m.known = false; m.yaw = PI * .5; m.reveal(true); m.state = "scenery"; await wait(.4); m.mat.set_shader_parameter("coat", Vector3(.012, .096, .044)); m.mat.set_shader_parameter("word", 1.); m.mat.set_shader_parameter("tone", Monster.TONES[1] * .82); m._arms = 0.
	for v: Array in [[Vector3(-3.85, 0, -17.), "0"], [Vector3(-3.95, 0, -16.55), "1"], [Vector3(-4.5, 0, -16.2), "2"], [Vector3(-3.0, 0, -17.2), "3"]]:
		look(v[0], Vector3(-4.55, 1.60 if v[1] != "3" else 1.25, -17)); await wait(.9); await shot("dn_" + v[1])


## everything a bullet or a shoulder should be able to change: glass, lamps, loose things, the extinguisher, doors
func breaking() -> void:
	var pl := Game.player; var lv := Game.level
	pl.torch.visible = true; pl.control = true; pl.give("pistol"); pl.spare = 90; Game.ui.visible = false; await wait(1.4)
	var shoot := func(at: Vector3, from: Vector3) -> void:
		look(from, at); pl.ammo = 15; await wait(.3); look(from, at); pl.fire(); await wait(.3)
	var big: Glass = null # glass: cracks first, falls out later
	for g in lv.panes:
		if not g.broken and g.kind == "glass" and (big == null or g.w * g.h > big.w * big.h) and lv.room_at(g.global_position + g.global_basis.z * 1.6) != "": big = g
	var stand := big.global_position + big.global_basis.z * 1.8; stand.y = 0.
	await shoot.call(big.global_position + Vector3(.05, .06, 0), stand); check(big._hits == 1 and not big.broken, "the first bullet only cracks it"); await shot("v_crack")
	for i in 3:
		if not big.broken: await shoot.call(big.global_position + Vector3(0, -.05, -.08 * i), stand)
	check(big.broken, "then it falls out"); await shot("v_glass")
	var i0 := lv.lamps.find_custom(func(d: Dictionary) -> bool: return d.small and d.room == "hall")
	await shoot.call(Vector3(4.60, 1.18, -18.1), Vector3(5.9, 0, -18.1)); check(not lv.lamps[i0].alive, "a desk lamp goes out when its shade is hit"); await shot("v_lamp")
	for k: String in ["bucket", "stool", "wheelchair"]:
		var p: Prop = lv.props.filter(func(q: Prop) -> bool: return q.kind == k)[0]
		var was := p.global_position; var room := lv.room_at(was); var got := false; var turn := p.global_basis
		for d: Vector3 in [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
			if got or lv.room_at(was + d) != room: continue
			for n in 2: await shoot.call(p.global_position + p.global_basis * Vector3(0, float({bucket = .16, stool = .47, wheelchair = .45}[k]), 0), was + d)
			got = p.global_position.distance_to(was) > .015 or p.global_basis.y.distance_to(turn.y) > .03
		check(got, "%s moves when it is shot (%.2f m)" % [k, p.global_position.distance_to(was)])
	await shot("v_prop")
	await shoot.call(Vector3(-6.88, 1.15, -19.75), Vector3(-5.2, 0, -19.5)); check(lv.spent.size() == 1, "the extinguisher bursts"); await wait(.7); await shot("v_powder"); await wait(1.6); await shot("v_powder2")


func pushing() -> void: # doors
	var pl := Game.player; var lv := Game.level
	pl.torch.visible = true; pl.control = true; pl.give("shotgun"); pl.shells = 9; Game.ui.visible = false
	var d: Object = lv.doors.d2
	look(Vector3(0, 0, -11.6), Vector3(0, 1.3, -14)); await wait(.8); check(d.openness() < .05, "shut")
	pl._move_held = Vector2(0, -1); await _until(func() -> bool: return pl.global_position.z < -12.75, 3., "up to it"); await shot("v_door0")
	await _until(func() -> bool: return pl.global_position.z < -14.2, 3., "you can walk through it"); await shot("v_door1"); pl._move_held = Vector2.ZERO
	check(d.opened, "it noticed"); await wait(3.); check(d.openness() < .5, "it swings shut again (%.2f)" % d.openness())
	d.slam(Vector3(0, 0, -1), 9.); await wait(.25); check(d.openness() > .3, "it can be slammed open"); await shot("v_slam")
	look(Vector3(0, 0, -2.6), Vector3(0, 1.3, -4.15)); await wait(.4); pl._move_held = Vector2(0, -1); await wait(1.2); pl._move_held = Vector2.ZERO
	check(pl.global_position.z > -4.0 and pl.global_position.z < -2.9 and lv.doors.d1.locked, "a locked one holds (%.2f)" % pl.global_position.z)
	lv.doors.d1.rattle(); await wait(.1); await shot("v_locked")


func speed() -> void: # how fast is every room, with three of them coming at you?
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Game.ui.sharp = float(OS.get_environment("SHARP")) if OS.has_environment("SHARP") else 1.; Game.ui.quality(); print("  quality ", Game.ui.sharp)
	print("  picture ", DisplayServer.window_get_size(), " (the screen shows at most %.0f a second)" % DisplayServer.screen_get_refresh_rate())
	var pl := Game.player; open_up(); pl.torch.visible = true; pl.give("shotgun"); pl.shells = 40
	var low := 9999.
	for v: Array in [["mortuary", Vector3(-.6, 0, 3.2), Vector3(.6, 1.2, -4)], ["corridor", Vector3(0, 0, -5.2), Vector3(0, 1.2, -13)], ["hall", Vector3(5.6, 0, -14.4), Vector3(-6, 1.0, -21)], ["ward", Vector3(-2.5, 0, -24.4), Vector3(-2.7, 1.1, -40)], ["ward, side", Vector3(1.6, 0, -39.8), Vector3(-6, 1., -27)], ["theatre", Vector3(3.6, 0, -33.6), Vector3(9, 1., -36)], ["tunnel", Vector3(-2.5, 0, -42.2), Vector3(-2.5, 1., -53)], ["plant", Vector3(-2.4, 0, -54.4), Vector3(-1, 1.2, -66)], ["lights on: hall", Vector3(5.6, 0, -14.4), Vector3(-6, 1.0, -21)], ["lights on: ward", Vector3(-2.5, 0, -24.4), Vector3(-2.7, 1.1, -40)], ["lights on: plant", Vector3(-2.4, 0, -54.4), Vector3(-1, 1.2, -66)]]:
		if (v[0] as String).begins_with("lights") and not Game.level.power:
			Game.level.power_on(); await wait(2.6)
		look(v[1], v[2]); pl.health = 1e9
		var f: Vector3 = (v[2] - v[1]) * Vector3(1, 0, 1); f = f.normalized()
		var ms: Array[Monster] = []
		for i in 3:
			var m := Game.I.spawn(v[1] + f * (2.6 + i * .8) + f.cross(Vector3.UP) * (i - 1) * .8, ["crew", "nurse", "patient"][i], "scenery"); ms.append(m)
		await wait(.7); low = minf(low, await _measure(v[0]))
		for m in ms: Game.monsters.erase(m); m.queue_free()
	check(low > 58., "never below the 60 the screen can show (%.0f)" % low)


func adapt() -> void: # does the picture jump when the quality changes by itself?
	open_up(); Game.player.torch.visible = true; look(Vector3(5.6, 0, -14.4), Vector3(-6, 1.0, -21)); await wait(1.5)
	var mean := func() -> float:
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image(); im.resize(64, 36, Image.INTERPOLATE_BILINEAR); var sum := 0.
		for y in 36:
			for x in 64: sum += im.get_pixel(x, y).srgb_to_linear().get_luminance()
		return sum / 2304.
	var base: float = await mean.call()
	for q: int in [1, 2, 3, 0]:
		var t0 := Time.get_ticks_usec(); Game.ui.eased = q; Game.ui.quality(); await get_tree().process_frame; await get_tree().process_frame
		var jump := (Time.get_ticks_usec() - t0) / 1000.; var all: Array[float] = []
		for i in 24: all.append(await mean.call())
		await wait(.6); var after: float = await mean.call()
		print("  step %d: change took %.0f ms, light before %.4f, in the next frames %.4f to %.4f, later %.4f" % [q, jump, base, all.min(), all.max(), after]); await shot("ad_%d" % q)
		check(all.min() > base * .85 and all.max() < base * 1.15, "no flash or gap")
	Game.I._settle = 0.; Game.I._gpu = 20.; Game.I._keep_up(.05, 20.); check(Game.ui.eased == 1, "too slow: one step down")
	Game.I._settle = 0.; Game.I._gpu = 8.
	for i in 400: Game.I._keep_up(.05, 8.)
	check(Game.ui.eased == 0, "easy again: back up")
