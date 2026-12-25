class_name Player
extends CharacterBody3D
## First person body: moving, crouching, shoving, torch, two guns, being hurt and patching yourself up.

const MAG := 15
const TUBE := 6

var cam: Camera3D
var arms: Arms
var torch: SpotLight3D
var health := 100.0
var dead := false
var armed := false
var gun := "pistol"
var has := {pistol = false, shotgun = false}
var ammo := MAG ## in the pistol
var spare := 30
var tube := TUBE ## in the shotgun
var shells := 0
var bandages := 0
var control := false
var ads := 0.0
var sens := 0.0021
var shots := 0
var hits := 0
var pitch := 0.0
var yaw := 0.0
var blood_lens := 0.0
var hurt_flash := 0.0
var fire_held := false # used by the self test
var crouch := 0.0 ## 0 standing, 1 down
var quiet := 0.0 ## seconds spent low, still and not shooting
var bob := 0.0
var _aim_held := false
var _crouch_held := false
var _move_held := Vector2.ZERO # self test: walk by itself
var _punch := Vector2.ZERO
var _punch_v := Vector2.ZERO
var _cool := 0.0
var _step := 0.0
var _left := false
var _wet := 0.0 # blood on the soles
var _eye := 1.62
var _since_hurt := 99.0
var _roll := 0.0
var _heart := 0.0
var _wind := 1.0
var _breath := 0.0
var _puff_t := -10.0
var _shove := 0.0
var _shape: CollisionShape3D
var _was := 0.0
var _kick := Vector3.ZERO # thrown back by a blow


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2 | 4
	_shape = CollisionShape3D.new()
	var s := CapsuleShape3D.new(); s.radius = .27; s.height = 1.72
	_shape.shape = s; _shape.position.y = .87
	add_child(_shape)
	cam = Camera3D.new()
	cam.top_level = true
	cam.fov = 56; cam.near = .02; cam.far = 60
	add_child(cam)
	cam.make_current()
	torch = SpotLight3D.new()
	torch.position = Vector3(.11, -.13, -.10)
	torch.light_color = Color(1, .955, .87)
	torch.light_indirect_energy = 1.6
	torch.light_volumetric_fog_energy = .8; torch.light_specular = .6
	torch.spot_range = 26; torch.spot_angle = 31; torch.spot_attenuation = .9; torch.spot_angle_attenuation = .6
	torch.light_projector = Lib.tex("cookie")
	torch.light_size = .012
	torch.shadow_enabled = true; torch.shadow_bias = .02; torch.shadow_normal_bias = .6
	torch.light_cull_mask = 1 | 2
	torch.visible = false
	cam.add_child(torch)
	var spill := SpotLight3D.new() # the wide soft edge of the beam: what stands next to you is lit too
	spill.position = Vector3(-.10, .12, .10)
	spill.light_color = Color(1, .95, .88); spill.light_energy = 1.1; spill.light_specular = .35; spill.light_volumetric_fog_energy = 0.
	spill.spot_range = 9; spill.spot_angle = 68; spill.spot_attenuation = 1.1; spill.spot_angle_attenuation = 1.4
	spill.light_cull_mask = 1 | 2
	torch.add_child(spill)
	arms = Arms.new(self)
	arms.visible = false
	cam.add_child(arms)


func _unhandled_input(e: InputEvent) -> void:
	if not control or dead or Game.I.testing:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var k := sens * lerpf(1., .62, ads)
		yaw -= e.relative.x * k
		pitch = clampf(pitch - e.relative.y * k, -1.45, 1.45)
		arms.turn(e.relative)
	elif Game.ui.reading():
		return
	elif e.is_action_pressed("fire"): fire()
	elif e.is_action_pressed("reload"): reload()
	elif e.is_action_pressed("shove"): shove()
	elif e.is_action_pressed("heal"): heal()
	elif e.is_action_pressed("gun1"): take("pistol")
	elif e.is_action_pressed("gun2"): take("shotgun")
	elif e.is_action_pressed("next"): take("shotgun" if gun == "pistol" else "pistol")
	elif e.is_action_pressed("torch"):
		torch.visible = not torch.visible
		Game.play("torch", null, -8.)


# ------------------------------------------------------------------ guns
func give(g: String) -> void:
	has[g] = true
	if armed and gun != g: take(g)
	else:
		gun = g; armed = true
		arms.visible = true
		arms.draw(g)


func arm() -> void:
	give("pistol")


func take(g: String) -> void:
	if armed and has[g] and gun != g and not arms.bare and not arms.busy(true):
		arms.swap(g)


func ammo_text() -> String:
	return ("%d  |  %d" % [ammo, spare] if gun == "pistol" else "%d  |  %d" % [tube, shells]) + ("" if bandages == 0 else "      +%d" % bandages)


func low() -> bool:
	return ammo <= 3 if gun == "pistol" else tube <= 1


func reload() -> void:
	if not armed or arms.bare or arms.busy(): return
	if gun == "pistol" and ammo < MAG and spare > 0: arms.reload(ammo == 0)
	elif gun == "shotgun" and tube < TUBE and shells > 0: arms.reload(tube == 0)


func loaded() -> void: # the magazine clicks home
	var n := mini(MAG + (1 if ammo > 0 else 0) - ammo, spare)
	ammo += n; spare -= n


func shell_in() -> void:
	tube += 1; shells -= 1


func fire() -> void:
	if not armed or _cool > 0 or dead or arms.bare:
		return
	if arms.busy():
		arms.hurry()
		return
	quiet = 0.
	if (ammo if gun == "pistol" else tube) <= 0:
		Game.play("dry", null, -4.)
		_cool = .25
		if not Game.I.testing: reload.call_deferred()
		return
	shots += 1
	var fwd := -cam.global_basis.z
	var k := lerpf(1., .74, ads) * lerpf(1., .82, crouch)
	Game.noise(global_position, 17.)
	if gun == "pistol":
		ammo -= 1
		_cool = .135
		Game.play("shot%d" % (randi() % 4), null, 2., randf_range(.96, 1.04))
		Game.I.ring = minf(1.3, Game.I.ring + .13)
		arms.fired(ammo == 0, k)
		_punch_v += Vector2(randf_range(-.45, .45), 1.05) * k
		pitch += .0080 * k
		yaw += randf_range(-.004, .004) * k
		Game.fx.muzzle_smoke(arms.muzzle(), fwd)
		Game.fx.casing(arms.global_transform * Vector3(.018, .062, -.03), arms.global_basis * Vector3(randf_range(1.3, 2.1), randf_range(1.3, 2.0), randf_range(.1, .7)) + velocity)
		shoot(cam.global_position, _spread(lerpf(.017, .0025, ads) + velocity.length() * .004), 32., 5.4)
	else:
		tube -= 1
		_cool = .30
		Game.play("boom%d" % (randi() % 3), null, 4., randf_range(.96, 1.04))
		Game.I.ring = minf(1.5, Game.I.ring + .42)
		arms.fired(false, k)
		_punch_v += Vector2(randf_range(-.9, .9), 2.7) * k
		pitch += .026 * k
		yaw += randf_range(-.008, .008) * k
		velocity -= fwd * Vector3(1, 0, 1) * .55 * k
		for i in 3: Game.fx.muzzle_smoke(arms.muzzle(), fwd)
		blast(cam.global_position, fwd)


func _spread(s: float) -> Vector3:
	return (-cam.global_basis.z + cam.global_basis.x * randfn(0, s * .5) + cam.global_basis.y * randfn(0, s * .5)).normalized()


## one bullet, through glass, curtains and up to two bodies
func shoot(from: Vector3, dir: Vector3, dmg: float, force: float) -> void:
	var skip: Array[RID] = []
	var bodies := 0
	var began := from
	for step in 9:
		var wall := _trace(from, dir, skip)
		var far := from.distance_to(wall.position) if wall else 50.
		var best := _first(from, dir, far)
		if best.is_empty():
			if wall.is_empty() or not _wall_hit(wall, dir, dmg / 32., force): return
			skip.append(wall.rid)
			from = wall.position + dir * .01
			continue
		var at: Vector3 = from + dir * float(best.t)
		_splashed(began.distance_to(at))
		hits += 1
		best.who.hit(best, at, dir, dmg, force)
		bodies += 1
		if bodies == 2: return
		from = at + dir * (float(best.thick) + .3)
		dmg *= .5
		force *= .5
		dir = (dir + Vector3(randfn(0, .03), randfn(0, .03), randfn(0, .03))).normalized()


## nine lead balls: worked out together, so what they do to a body adds up
func blast(from: Vector3, fwd: Vector3) -> void:
	var on := {} # monster -> [hits]
	var s := lerpf(.042, .030, ads)
	var marks := 0
	for i in 9:
		var a := TAU * i / 8. + randf() * .5
		var r := (0. if i == 8 else sqrt(randf_range(.25, 1.))) * s
		var dir := (fwd + cam.global_basis.x * cos(a) * r + cam.global_basis.y * sin(a) * r).normalized()
		var at0 := from
		var skip: Array[RID] = []
		for step in 6:
			var wall := _trace(at0, dir, skip)
			var far := at0.distance_to(wall.position) if wall else 50.
			var best := _first(at0, dir, far)
			if not best.is_empty():
				if not on.has(best.who): on[best.who] = []
				best.at = at0 + dir * float(best.t); best.dir = dir; best.far = from.distance_to(best.at)
				on[best.who].append(best)
				break
			if wall.is_empty() or not _wall_hit(wall, dir, .8, 2.6, marks < 5):
				marks += 1
				break
			skip.append(wall.rid)
			at0 = wall.position + dir * .01
	for m: Monster in on:
		var l: Array = on[m]
		_splashed(l[0].far)
		if l[0].far < 2.2:
			blood_lens = minf(1., blood_lens + .5); arms.set_blood(minf(.6, arms.blood + .16))
		hits += 1
		m.blasted(l, fwd)


func _trace(from: Vector3, dir: Vector3, skip: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 50., 1 | 16)
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(q)


func _first(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	var best := {}
	for m: Monster in Game.monsters:
		var h := m.hit_test(from, dir, far)
		if h and (best.is_empty() or h.t < best.t):
			best = h
	return best


func _splashed(d: float) -> void:
	if d < 1.7: blood_lens = minf(1., blood_lens + .42)
	if d < 2.6: arms.set_blood(minf(.50, arms.blood + .055))


## what a bullet does to things. true if it goes on through
func _wall_hit(w: Dictionary, dir: Vector3, power: float, force: float, loud := true) -> bool:
	var o: Object = w.collider
	if o.has_meta("glass"):
		(o.get_meta("glass") as Glass).hit(w.position, dir, power)
		return true
	if o.has_meta("soft"):
		Game.level.curtain_shot(w.position)
		if loud: Game.fx.impact(w.position, w.normal, dir, "cloth", false)
		return true
	var surf: String = o.get_meta("surf", "stone")
	if o.has_meta("lamp"): Game.level.smash(o.get_meta("lamp"), w.position, dir)
	else: Game.level.near_lamp(w.position, dir)
	if o.has_meta("door"): (o.get_meta("door") as SwingDoor).shot(w.position, dir * power)
	if o.has_meta("prop"): (o.get_meta("prop") as Prop).shove(w.position, dir * force * 1.1)
	if surf == "ext":
		Game.level.burst(w.position, w.normal)
		surf = "metal"
	Game.fx.impact(w.position, w.normal, dir, surf, true, o as Node3D, loud)
	return false


# ------------------------------------------------------------------ hands
func shove() -> void:
	if _shove > 0. or dead or arms.bare or arms.busy(true): return
	_shove = .85
	quiet = 0.
	arms.shove()
	Game.play("swish%d" % (randi() % 2), null, -9.)
	await get_tree().create_timer(.13).timeout
	var f := -cam.global_basis.z; f.y = 0.; f = f.normalized()
	var any := false
	for m in Game.monsters:
		var to := m.global_position - global_position; to.y = 0.
		if not m.dead and to.length() < 1.45 and to.normalized().dot(f) > .45:
			m.shoved(f)
			any = true
	for p in Game.level.props:
		var to := p.global_position - global_position; to.y = 0.
		if to.length() < 1.3 and to.normalized().dot(f) > .5:
			p.shove(p.global_position + Vector3.UP * .55, f * minf(p.mass, 22.) * 2.1)
			any = true
	if any:
		Game.play("fall%d" % (randi() % 3), null, -3., 1.25)
		_punch_v += Vector2(0, -.7)
	var d := Game.ray(cam.global_position, cam.global_position + f * 1.3, 1)
	if d and d.collider.has_meta("door"): (d.collider.get_meta("door") as SwingDoor).slam(f, 7.)


func heal() -> void:
	if bandages <= 0 or health >= 99. or dead or not armed or arms.bare or arms.busy(): return
	bandages -= 1
	arms.bandage()


func healed() -> void:
	health = minf(100., health + 55.)


func hurt(n: float, from: Vector3, push := 0.) -> void:
	if dead or not control:
		return
	health -= n
	hurt_flash = 1.
	quiet = 0.
	_since_hurt = 0.
	var way := (global_position - from); way.y = 0.
	var d := cam.global_basis.inverse() * -way.normalized()
	_punch_v += Vector2(d.x * 1.6, -1.3) * (1. + push * .3)
	_kick += way.normalized() * push
	_roll = signf(d.x + .01) * .10
	Game.play("hurt%d" % (randi() % 2), null, -2., randf_range(.92, 1.05))
	Game.play("flesh%d" % (randi() % 5), null, -5.)
	Game.tension = 1.
	Game.fx.burst(cam.global_position + Vector3.DOWN * .4 - cam.global_basis.z * .3, -way.normalized() * .3 + Vector3.UP * .3, 7, 1.8, .6, .007)
	if health <= 0:
		dead = true
		arms.visible = false
		Game.story.died()


## the floor shakes under something heavy
func jolt(k: float) -> void:
	if k <= 0. or not control: return
	_punch_v += Vector2(randf_range(-.4, .4), -1.) * k * .9


func revive(at: Vector3, face: float) -> void:
	dead = false; health = 100.; hurt_flash = 0.; blood_lens = 0.; _roll = 0.; _kick = Vector3.ZERO; velocity = Vector3.ZERO
	global_position = at; yaw = face; pitch = 0.
	arms.visible = armed
	_eye = 1.2


func still() -> bool:
	return crouch > .8 and velocity.length() < .25


# ------------------------------------------------------------------ moving
func _physics_process(dt: float) -> void:
	var mv := Vector2.ZERO
	var run := false
	var down := false
	if control and not dead and not Game.ui.reading():
		if Game.I.testing:
			mv = _move_held; down = _crouch_held
		else:
			mv = Input.get_vector("left", "right", "forward", "back")
			down = Input.is_action_pressed("crouch")
			run = Input.is_action_pressed("run") and mv.y < -.2 and not Input.is_action_pressed("aim") and not arms.busy() and _wind > .02 and crouch < .3
	_wind = clampf(_wind + dt * (-.11 if run else .16), 0., 1.)
	crouch = move_toward(crouch, 1. if down else 0., dt * 4.6)
	var s: CapsuleShape3D = _shape.shape
	s.height = lerpf(1.72, 1.05, crouch); _shape.position.y = s.height * .5 + .01
	var wade := Game.level.floor_at(global_position) == "water"
	var v := (4.5 if run else 1.55 if ads > .5 else 2.75) * lerpf(1., .45, crouch) * (.74 if wade else 1.) * (.82 if health < 25. else 1.)
	var want := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0, mv.y) * v
	velocity = velocity.lerp(want, 1. - exp(-11. * dt))
	velocity += _kick * dt * 9.
	_kick = _kick.lerp(Vector3.ZERO, 1. - exp(-7. * dt))
	velocity.y = 0
	if control:
		move_and_slide()
		for p in Game.level.props:
			var out := p.leaned_on(global_position, .29, velocity, dt)
			if out != Vector3.ZERO: move_and_collide(out)
	global_position.y = 0
	var sp := velocity.length()
	quiet = quiet + dt if still() and _cool <= 0. else 0.
	bob += dt * sp * 2.35
	_step += sp * dt
	if _step > (1.02 if run else .74 if crouch < .5 else .55):
		_step = 0
		_left = not _left
		_foot(run)
	_since_hurt += dt
	if _since_hurt > 5. and not dead and health < 45.: # adrenaline only gets you so far
		health = minf(45., health + dt * 5.)
	if control:
		_eye = lerpf(_eye, lerpf(1.62, .98, crouch) if not dead else .24, 1. - exp(-(9. if not dead else 3.) * dt))


## bare feet: every floor sounds different, and blood travels
func _foot(run: bool) -> void:
	var f := Game.level.floor_at(global_position)
	var loud := (-11. if run else -18.) - 7. * crouch
	if f == "water":
		Game.play("splash%d" % (randi() % 3), null, loud - 1., randf_range(.85, 1.2))
		Game.level.ripple(global_position + Vector3(randfn(0, .05), 0, randfn(0, .05)), 1.2 if run else .8)
		if run: Game.fx.splash(global_position - cam.global_basis.z * .2, .6)
		_wet = 0.
	else:
		Game.play({tile = "step%d", lino = "stepl%d", concrete = "stepc%d", metal = "stepm%d"}.get(f, "step%d") % (randi() % 4), null, loud, randf_range(.9, 1.1))
		var side := Basis(Vector3.UP, yaw).x * (-.10 if _left else .10)
		if Game.fx.glass.near(global_position, .20): Game.play("crunch%d" % (randi() % 3), null, loud + 3., randf_range(.9, 1.15))
		if Game.fx.blood_at(global_position):
			if _wet < .9: Game.play("drip%d" % (randi() % 4), null, -12., .7)
			_wet = 1.
		elif _wet > .08:
			Game.fx.footprint(global_position + side, -Basis(Vector3.UP, yaw).z, _left, _wet)
			_wet *= .80
	if run: Game.noise(global_position, 6.5)


func _process(dt: float) -> void:
	_cool -= dt
	_shove -= dt
	if fire_held:
		fire()
	var aim := (Input.is_action_pressed("aim") and control and not dead and not Game.I.testing) or _aim_held
	ads = lerpf(ads, 1. if aim and armed and arms.steady() else 0., 1. - exp(-(15. if gun == "pistol" else 11.) * dt))
	# springs
	_punch_v += (-_punch * 210. - _punch_v * 19.) * dt
	_punch += _punch_v * dt
	_roll = lerpf(_roll, 0. if not dead else .9, 1. - exp(-(5. if not dead else 2.) * dt))
	blood_lens = maxf(0., blood_lens - dt * .16)
	hurt_flash = maxf(0., hurt_flash - dt * 1.5)
	if health < 45 and not dead:
		_heart -= dt
		if _heart < 0:
			_heart = lerpf(.62, 1.05, health / 45.)
			Game.play("heart", null, -5.)
	_breath -= dt
	if _breath < 0. and control and not dead: # you hear yourself
		var hard := maxf(1. - _wind, .55 * Game.tension)
		_breath = lerpf(3.6, 1.05, hard)
		Game.play("breath%d" % (randi() % 4), null, lerpf(-34., -13., hard), randf_range(.95, 1.05))
		_puff_t = .5
	_puff_t -= dt
	if _puff_t < 0. and _puff_t > -9.:
		_puff_t = -10.
		if control and global_position.z > -53.: Game.fx.breath(cam.global_position - cam.global_basis.z * .20 - cam.global_basis.y * .15, -cam.global_basis.z - cam.global_basis.y * .25 + velocity * .3, .55)
	# camera
	if control:
		var sp := velocity.length()
		var amp := clampf(sp / 3., 0, 1.4) * lerpf(1., .35, ads)
		var b := Vector3(cos(bob) * .018, absf(sin(bob)) * .034 - .017, 0) * amp
		var tired := (1. - _wind) * .006
		cam.global_position = global_position + Vector3.UP * (_eye + b.y + sin(Game.now * 1.3) * .003 + sin(Game.now * 5.2) * tired) + Basis(Vector3.UP, yaw).x * b.x
		cam.global_basis = Basis.from_euler(Vector3(pitch + _punch.y * .055 + sin(Game.now * 5.2 + 1.) * tired * .6, yaw + _punch.x * .05, _roll - cos(bob) * .0045 * amp))
		cam.fov = lerpf(56., 40. if gun == "pistol" else 44., ads)
	# the torch hand trails the eyes, and the eye adjusts: less glare up close, more reach far away
	torch.basis = Basis.from_euler(Vector3(arms._s.x * .55 + sin(Game.now * 1.1) * .006 + .012, arms._s.y * .55 + sin(Game.now * .8) * .007 + .012, 0))
	var h := Game.ray(cam.global_position, cam.global_position - cam.global_basis.z * 9., 1)
	var far := cam.global_position.distance_to(h.position) if h else 9.
	for m in Game.monsters:
		var d := m.P[Monster.NK] - cam.global_position
		if d.length() < far and d.normalized().dot(-cam.global_basis.z) > .86:
			far = d.length()
	torch.light_energy = lerpf(torch.light_energy, lerpf(1.7, 17., smoothstep(.55, 6.8, far)) * (.45 if Game.level.power else 1.), 1. - exp(-6. * dt))
	if armed:
		arms.update(dt)


func drop_mag(src: Node3D) -> void:
	var b := RigidBody3D.new()
	b.collision_layer = 0; b.collision_mask = 1 | 2; b.mass = .2
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new(); s.size = Vector3(.026, .115, .04)
	c.shape = s; c.position = Vector3(0, -.05, .035)
	b.add_child(c)
	var d := src.duplicate() as Node3D
	d.transform = Transform3D()
	b.add_child(d)
	for m: MeshInstance3D in d.find_children("*", "MeshInstance3D", true, false):
		m.layers = 2
	Game.I.add_child(b)
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	b.global_transform = src.global_transform
	b.linear_velocity = velocity + Vector3(randf_range(-.2, .2), -.7, 0)
	b.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	b.contact_monitor = true; b.max_contacts_reported = 1
	b.body_entered.connect(func(_o: Node) -> void:
		if not b.has_meta("hit"):
			b.set_meta("hit", true)
			Game.play("mag_out", b.global_position, -7., .8))
