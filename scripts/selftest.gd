extends Node
## Plays the room by itself, checks the rules that matter and saves screenshots.
## godot --path . --position 40,40 --resolution 1280x720 -- --test <out dir> <scene>

var out := ""
var n := 0
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	out = a[1]
	Game.I._black_to = 0.
	Game.I._black = 0.
	get_tree().create_timer(140. if a[2] == "intro" else 50.).timeout.connect(func() -> void:
		print("TEST FAIL timeout"); get_tree().quit(2))
	await wait(.5)
	if a[2] != "intro":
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


func look(p: Vector3, at: Vector3) -> void:
	var pl := Game.player
	pl.control = true
	pl.global_position = Vector3(p.x, 0, p.z)
	var d := (at - Vector3(p.x, 1.62, p.z)).normalized()
	pl.yaw = atan2(-d.x, -d.z)
	pl.pitch = asin(d.y)


func room() -> void:
	Game.I._put_pistol()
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


func alive() -> void:
	var pl := Game.player
	pl.torch.visible = true; pl.arm()
	look(Vector3(0, 0, 1.2), Vector3(0, 1.3, -4)); Game.I.open_doors()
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
	Game.I.open_doors()
	var m := Game.I.spawn(at); m.speed = 0.; m.state = "still"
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
	seed(5); m._pop(Vector3(0, 0, -1)); m.die(Vector3(0, 0, -1), 5.4, 3); await wait(.09); await freeze("m4_head")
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
	pl.torch.visible = true; pl.arm(); Game.I.open_doors()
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
	pl.torch.visible = true; pl.arm(); Game.I.open_doors()
	look(Vector3(-.6, 0, 3.2), Vector3(.6, 1.2, -4))
	var m := Game.I.spawn(Vector3(0, 0, -2.4)); m.speed = 0.
	await wait(1.)
	var e := Game.I.env
	await _measure("everything on")
	for f: String in ["sdfgi_enabled", "ssao_enabled", "ssil_enabled", "ssr_enabled", "volumetric_fog_enabled", "glow_enabled"]:
		e.set(f, false); await _measure("without " + f.trim_suffix("_enabled")); e.set(f, true)
	m.visible = false; await _measure("without monster"); m.visible = true
	pl.rig.visible = false; await _measure("without gun"); pl.rig.visible = true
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


func intro() -> void: # the real opening, then two waves, played by a bot
	Game.I.story = true
	Game.I._black = 1.; Game.I._black_to = 1.
	Game.player.control = false
	Engine.time_scale = 2.
	var t0 := Time.get_ticks_msec()
	Game.I._opening()
	await wait(9.); await shot("i0_bed")
	while not Game.player.control: await get_tree().process_frame
	print("  in control after %.0f s of game time" % ((Time.get_ticks_msec() - t0) * .002))
	await wait(.5); await shot("i1_up")
	check(not Game.player.armed, "you start without a gun")
	var gun_at: Vector3 = Game.I._pickup.global_position
	look(Vector3(.75, 0, 1.0), gun_at); await wait(.6)
	check(Game.I._near_pistol(), "the pistol can be reached"); await shot("i2_table")
	Game.I._take(); await wait(1.5)
	check(Game.player.armed, "you pick the pistol up")
	look(Vector3(0, 0, 2.2), Vector3(0, 1.3, -4.))
	var until := Time.get_ticks_msec() + 38000
	var pl := Game.player
	while Game.I.kills < 3 and Time.get_ticks_msec() < until and not pl.dead:
		await wait(.42)
		var foe: Monster = null
		for m in Game.monsters:
			if not m.dead and (foe == null or m.global_position.distance_to(pl.global_position) < foe.global_position.distance_to(pl.global_position)): foe = m
		if foe and foe.P[Monster.NK].z > -7.:
			var p: Vector3 = foe.P[[Monster.NK, Monster.BE, Monster.EL, Monster.KL].pick_random()]
			var d := (p - pl.cam.global_position).normalized()
			pl.yaw = atan2(-d.x, -d.z); pl.pitch = asin(d.y)
			await get_tree().process_frame
			if pl.ammo > 0: pl.fire()
			else: pl.reload()
	await shot("i3_after")
	check(Game.I.kills >= 3, "three of them killed (%d), wave %d, health %d, %d shots" % [Game.I.kills, Game.I._wave, pl.health, pl.shots])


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
	pl.torch.visible = true; pl.arm(); Game.I.open_doors()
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
