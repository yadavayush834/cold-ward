class_name Player
extends CharacterBody3D
## First person body: movement, torch, pistol handling, recoil, reload, damage.

const MAG := 15

var cam: Camera3D
var arms: Arms
var torch: SpotLight3D
var health := 100.0
var dead := false
var armed := false
var ammo := MAG
var control := false
var ads := 0.0
var sens := 0.0021
var shots := 0
var pitch := 0.0
var yaw := 0.0
var blood_lens := 0.0
var hurt_flash := 0.0
var fire_held := false # used by the self test
var _aim_held := false
var _punch := Vector2.ZERO
var _punch_v := Vector2.ZERO
var _cool := 0.0
var bob := 0.0
var _step := 0.0
var _eye := 1.62
var _since_hurt := 99.0
var _roll := 0.0
var _heart := 0.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2 | 4
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new(); s.radius = .27; s.height = 1.72
	c.shape = s; c.position.y = .87
	add_child(c)
	cam = Camera3D.new()
	cam.top_level = true
	cam.fov = 56; cam.near = .02; cam.far = 60
	add_child(cam)
	cam.make_current()
	torch = SpotLight3D.new()
	torch.position = Vector3(.11, -.13, -.10)
	torch.light_color = Color(1, .955, .87)
	torch.light_indirect_energy = 1.6
	torch.light_volumetric_fog_energy = .8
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
	elif e.is_action_pressed("fire"):
		fire()
	elif e.is_action_pressed("reload"):
		reload()
	elif e.is_action_pressed("torch"):
		torch.visible = not torch.visible
		Game.play("torch", null, -8.)


func arm() -> void:
	armed = true
	arms.visible = true
	arms.draw()


func reload() -> void:
	if armed and not arms.busy() and ammo < MAG:
		arms.reload(ammo == 0)


func loaded() -> void:
	ammo = MAG


func fire() -> void:
	if not armed or _cool > 0 or arms.busy():
		return
	if ammo <= 0:
		Game.play("dry", null, -4.)
		_cool = .2
		return
	ammo -= 1
	shots += 1
	_cool = .135
	Game.play("shot%d" % (randi() % 4), null, 2., randf_range(.96, 1.04))
	Game.noise()
	var k := lerpf(1., .74, ads)
	arms.fired(ammo == 0, k)
	_punch_v += Vector2(randf_range(-.45, .45), 1.05) * k
	pitch += .0080 * k
	yaw += randf_range(-.004, .004) * k
	var fwd := -cam.global_basis.z
	var side := arms.global_basis
	Game.fx.muzzle_smoke(arms.global_transform * Vector3(0, .0475, -.20), fwd)
	Game.fx.casing(arms.global_transform * Vector3(.018, .062, -.03), side * Vector3(randf_range(1.3, 2.1), randf_range(1.3, 2.0), randf_range(.1, .7)) + velocity)
	var spread := lerpf(.017, .0025, ads) + velocity.length() * .004
	var dir := (fwd + cam.global_basis.x * randfn(0, spread * .5) + cam.global_basis.y * randfn(0, spread * .5)).normalized()
	shoot(cam.global_position, dir, 32., 5.4)


func shoot(from: Vector3, dir: Vector3, dmg: float, force: float) -> void:
	for pass_no in 2: # a round can go through one body into the next
		var wall := Game.ray(from, from + dir * 50., 1)
		var far := from.distance_to(wall.position) if wall else 50.
		var best := {}
		for m: Monster in Game.monsters:
			var h := m.hit_test(from, dir, far)
			if h and (best.is_empty() or h.t < best.t):
				best = h
		if best.is_empty():
			if wall:
				var metal := false
				var o: Object = wall.collider
				if o.has_meta("metal"):
					metal = o.get_meta("metal")
				Game.fx.impact(wall.position, wall.normal, dir, metal)
			return
		var at: Vector3 = from + dir * float(best.t)
		if best.t < 1.7:
			blood_lens = minf(1., blood_lens + .42)
		if best.t < 2.6:
			arms.set_blood(minf(.50, arms.blood + .055))
		best.who.hit(best, at, dir, dmg, force)
		from = at + dir * (float(best.thick) + .3)
		dmg *= .5
		force *= .5
		dir = (dir + Vector3(randfn(0, .03), randfn(0, .03), randfn(0, .03))).normalized()


func hurt(n: float, from: Vector3) -> void:
	if dead or not control:
		return
	health -= n
	hurt_flash = 1.
	_since_hurt = 0.
	var d := cam.global_basis.inverse() * (from - global_position).normalized()
	_punch_v += Vector2(d.x * 1.6, -1.3)
	_roll = signf(d.x + .01) * .10
	Game.play("hurt%d" % (randi() % 2), null, -2., randf_range(.92, 1.05))
	Game.play("flesh%d" % (randi() % 5), null, -5.)
	if health <= 0:
		dead = true
		arms.visible = false
		Game.I.player_died()


func _physics_process(dt: float) -> void:
	var mv := Vector2.ZERO
	var run := false
	if control and not dead and not Game.I.testing:
		mv = Input.get_vector("left", "right", "forward", "back")
		run = Input.is_action_pressed("run") and mv.y < -.2 and not Input.is_action_pressed("aim") and not arms.busy()
	var v := (4.5 if run else 1.55 if ads > .5 else 2.75)
	var want := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0, mv.y) * v
	velocity = velocity.lerp(want, 1. - exp(-11. * dt))
	velocity.y = 0
	move_and_slide()
	global_position.y = 0
	var sp := velocity.length()
	bob += dt * sp * 2.35
	_step += sp * dt
	if _step > (1.02 if run else .74):
		_step = 0
		Game.play("step%d" % (randi() % 5), null, -13. if run else -19., randf_range(.9, 1.1))
	_since_hurt += dt
	if _since_hurt > 5. and not dead:
		health = minf(100., health + dt * 9.)
	if control:
		_eye = lerpf(_eye, 1.62 if not dead else .28, 1. - exp(-(9. if not dead else 3.) * dt))


func _process(dt: float) -> void:
	_cool -= dt
	if fire_held:
		fire()
	var aim := (Input.is_action_pressed("aim") and control and not dead and not Game.I.testing) or _aim_held
	ads = lerpf(ads, 1. if aim and armed and not arms.busy() else 0., 1. - exp(-15. * dt))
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
	# camera
	if control:
		var sp := velocity.length()
		var amp := clampf(sp / 3., 0, 1.4) * lerpf(1., .35, ads)
		var b := Vector3(cos(bob) * .018, absf(sin(bob)) * .034 - .017, 0) * amp
		cam.global_position = global_position + Vector3.UP * (_eye + b.y + sin(Game.now * 1.3) * .003) + Basis(Vector3.UP, yaw).x * b.x
		cam.global_basis = Basis.from_euler(Vector3(pitch + _punch.y * .055, yaw + _punch.x * .05, _roll - cos(bob) * .0045 * amp))
		cam.fov = lerpf(56., 40., ads)
	# the torch hand trails the eyes, and the eye adjusts: less glare up close, more reach far away
	torch.basis = Basis.from_euler(Vector3(arms._s.x * .55 + sin(Game.now * 1.1) * .006 + .012, arms._s.y * .55 + sin(Game.now * .8) * .007 + .012, 0))
	var h := Game.ray(cam.global_position, cam.global_position - cam.global_basis.z * 9., 1)
	var far := cam.global_position.distance_to(h.position) if h else 9.
	for m in Game.monsters:
		var d := m.P[Monster.NK] - cam.global_position
		if d.length() < far and d.normalized().dot(-cam.global_basis.z) > .86:
			far = d.length()
	torch.light_energy = lerpf(torch.light_energy, lerpf(3.6, 17., smoothstep(.6, 6.5, far)), 1. - exp(-6. * dt))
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
	b.global_transform = src.global_transform
	b.linear_velocity = velocity + Vector3(randf_range(-.2, .2), -.7, 0)
	b.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	b.contact_monitor = true; b.max_contacts_reported = 1
	b.body_entered.connect(func(_o: Node) -> void:
		if not b.has_meta("hit"):
			b.set_meta("hit", true)
			Game.play("mag_out", b.global_position, -7., .8))
	Game.I.get_tree().create_timer(40.).timeout.connect(b.queue_free)
