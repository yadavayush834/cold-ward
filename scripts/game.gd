class_name Game
extends Node3D
## Holds everything together: loading, sound, picture, pausing and the clock. The hospital is in level.gd, what happens in it in story.gd.

static var I: Game
static var player: Player
static var fx: Fx
static var level: Level
static var ui: Ui
static var story: Story
static var monsters: Array[Monster] = []
static var now := 0.0

var kills := 0
var env: Environment
var post: ShaderMaterial
var testing := false
var slowmo := false
var black := 1.0
var black_to := 1.0
var ready_to_play := false
var ring := 0.0 # ears after a shot in a closed room
var _voices: Array[AudioStreamPlayer] = []
var _voices3: Array[AudioStreamPlayer3D] = []
var _vi := 0
var _v3 := 0
var _reverb: AudioEffectReverb
var _muffle: AudioEffectLowPassFilter
var _drone: AudioStreamPlayer
var _tense: AudioStreamPlayer
var _tinnitus: AudioStreamPlayer
var _here := ""
var _load: Label
static var tension := 0.0
var steam: Array[GPUParticles3D] = []
var _fan: AudioStreamPlayer3D
var _mb: MeshInstance3D
var _view_was := Projection()
var _cam_was := Vector3.ZERO


static func ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	if a.is_equal_approx(b):
		return {}
	return I.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


## at = null plays flat in the ears, otherwise at a point in the hospital: walls in between make it duller and quieter
static func play(n: String, at: Variant = null, db := 0.0, pitch := 1.0, wait := 0.0) -> void:
	if wait > 0.0:
		await I.get_tree().create_timer(wait).timeout
	if at == null:
		var p := I._voices[I._vi]
		I._vi = (I._vi + 1) % I._voices.size()
		p.stream = Lib.snd(n); p.volume_db = db; p.pitch_scale = pitch; p.play()
	else:
		var p := I._voices3[I._v3]
		I._v3 = (I._v3 + 1) % I._voices3.size()
		p.stream = Lib.snd(n); p.pitch_scale = pitch; p.global_position = at
		dull(p, at, db)
		p.play()


static func dull(p: AudioStreamPlayer3D, at: Vector3, db: float) -> void:
	var h := level.hops(Level.room_at(at), I._here) if level and I._here != "" else 0
	p.attenuation_filter_cutoff_hz = [9000., 2100., 700., 400.][mini(h, 3)]
	p.attenuation_filter_db = [-14., -30., -40., -50.][mini(h, 3)]
	p.volume_db = db - [0., 4., 12., 24.][mini(h, 3)]


static var _slow_until := 0


## a moment of slow motion when something comes apart (real seconds)
static func slow(sec: float) -> void:
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(sec * 1000.))


## something loud: whoever is near enough comes to look
static func noise(at: Vector3, reach := 16.) -> void:
	var r := Level.room_at(at)
	for m in monsters:
		if m.dead: continue
		var d := m.global_position.distance_to(at)
		var h := level.hops(Level.room_at(m.global_position), r)
		if d < reach and h <= 1 and (h == 0 or d < reach * .65):
			m.hear(at)


static func killed(m: Monster) -> void:
	I.kills += 1
	if story: story.killed(m)


func _enter_tree() -> void:
	I = self
	monsters.clear()
	story = null
	now = 0.0
	tension = 0.
	Engine.time_scale = 1.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	testing = args.size() > 0 and args[0] == "--test"
	_inputs()
	if not testing: RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true) # see _keep_up
	if not testing and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN and not get_tree().root.has_meta("shown"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	get_tree().root.set_meta("shown", true)
	ui = Ui.new()
	add_child(ui)
	if testing:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, 0)) # out of the way of whoever is using the computer
	else:
		ui.loading(true)
		for i in 3: await get_tree().process_frame
	var began := Time.get_ticks_msec()
	_audio()
	level = Level.new()
	level.process_mode = Node.PROCESS_MODE_PAUSABLE
	_picture()
	fx = Fx.new(); fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	player = Player.new(); player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(fx)
	add_child(level)
	add_child(player)
	post = ui.post
	_blur()
	_rooms()
	player.global_position = Vector3(-.62, 0, 1.0)
	story = Story.new(); story.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(story)
	if testing:
		print("  loaded in %d ms, %d ms after launch" % [Time.get_ticks_msec() - began, Time.get_ticks_msec()])
		ready_to_play = true
		var t := Node.new()
		var test: GDScript = load("res://scripts/selftest.gd")
		if test == null or not test.can_instantiate(): # do not sit there until somebody gives up
			get_tree().quit(3)
			return
		t.set_script(test)
		add_child(t)
		return
	await warm()
	ui.loading(false)
	ready_to_play = true
	story.menu()


func _inputs() -> void:
	var keys := {forward = [KEY_W, KEY_UP], back = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT], run = [KEY_SHIFT], reload = [KEY_R], torch = [KEY_F], use = [KEY_E], skip = [KEY_SPACE], crouch = [KEY_C, KEY_CTRL], shove = [KEY_V], gun1 = [KEY_1], gun2 = [KEY_2], heal = [KEY_H], goal = [KEY_TAB]}
	for a: String in keys:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k: Key in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a: Array in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT], ["shove", MOUSE_BUTTON_MIDDLE], ["next", MOUSE_BUTTON_WHEEL_DOWN], ["next", MOUSE_BUTTON_WHEEL_UP]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
		if InputMap.action_get_events(a[0]).any(func(q: InputEvent) -> bool: return q is InputEventMouseButton and q.button_index == a[1]):
			continue
		var e := InputEventMouseButton.new()
		e.button_index = a[1]
		InputMap.action_add_event(a[0], e)


# ------------------------------------------------------------------ sound
func _audio() -> void:
	if AudioServer.get_bus_index("Room") < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, "Room")
		AudioServer.add_bus_effect(b, AudioEffectReverb.new())
		AudioServer.add_bus_effect(0, AudioEffectLowPassFilter.new())
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_reverb = AudioServer.get_bus_effect(AudioServer.get_bus_index("Room"), 0)
	_reverb.room_size = .62; _reverb.damping = .45; _reverb.wet = .20; _reverb.dry = .92; _reverb.hipass = .12
	_muffle = AudioServer.get_bus_effect(0, 0)
	_muffle.cutoff_hz = 20500.
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for i in 34:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Room"; p.unit_size = 4.5; p.max_db = 5.
		add_child(p)
		_voices3.append(p)
	_drone = _bed("drone", -13.); _tense = _bed("tense", -60.); _tinnitus = _bed("tinnitus", -70.)


func _bed(n: String, db: float) -> AudioStreamPlayer:
	var d := AudioStreamPlayer.new()
	d.stream = Lib.looped(n); d.volume_db = db
	add_child(d)
	d.play()
	return d


## a sound that stays in one place: a humming lamp, a leaking pipe
func hum(n: String, at: Vector3, db: float, unit := 1.6) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Lib.looped(n); p.volume_db = db; p.unit_size = unit; p.position = at; p.bus = "Room"; p.max_distance = 16.
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	p.play(randf() * p.stream.get_length())
	return p


## what never stops: machines, leaks, dripping
func _rooms() -> void:
	_fan = hum("fan", Vector3(4.3, 3., -60.5), -9., 2.4)
	for z: float in [-57.6, -61.6]: hum("boiler", Vector3(-6.4, 1.4, z), -8., 2.2)
	hum("generator", Vector3(1.7, .9, -57.6), -13., 2.2)
	hum("dripping", Vector3(-2.5, 1.2, -44.6), -10., 2.4)
	hum("dripping", Vector3(-7.2, 1.0, -21.4), -22., 1.6)
	hum("buzz", Vector3(-6.2, 1.2, -21.5), -20., 1.2)
	hum("buzz", Vector3(0, 2.75, -10.6), -21., 1.4)
	for a: Array in [[Vector3(-1.30, 1.80, -49.24), Vector3(-1, -.45, .25), .8], [Vector3(-3.60, 2.36, -51.2), Vector3(.8, -1, .1), .7], [Vector3(-9.05, 2.98, -60.0), Vector3(1, -.55, .1), 1.], [Vector3(-3.92, 1.06, -57.25), Vector3(.8, .25, .5), .8], [Vector3(-7.36, 3.02, -30.6), Vector3(.5, -1, 0), .55]]:
		var k: float = a[2]
		var p := fx.cloud_from(a[0], a[1], Color(.78, .80, .82, .030 * k), int(30 * k), 1.9, 3.4 * k, 1.05 * k, .75)
		hum("steam", a[0], linear_to_db(k) - 11., 1.3)
		steam.append(p)


# ------------------------------------------------------------------ sharp only while you hold still
func _blur() -> void:
	_mb = MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	_mb.mesh = q; _mb.extra_cull_margin = 16384.; _mb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _mb.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mb.material_override = Lib.shader_mat("blur", {}); _mb.material_override.render_priority = -128
	player.cam.add_child(_mb)
	_mb.position.z = -1.


func _blur_step(dt: float) -> void:
	var c := player.cam
	var now_ := c.get_camera_projection() * Projection(c.global_transform.affine_inverse())
	var m: ShaderMaterial = _mb.material_override
	var jump := c.global_position.distance_to(_cam_was) > .6
	m.set_shader_parameter("seen", now_); m.set_shader_parameter("was", _view_was)
	m.set_shader_parameter("shutter", 0. if jump or ui.blur < .02 else clampf(ui.blur * .022 * maxf(Engine.time_scale, .01) / maxf(dt, .001), 0., 1.6))
	_view_was = now_; _cam_was = c.global_position


func _listen(dt: float) -> void:
	var r := Level.room_at(player.cam.global_position)
	if r != "":
		_here = r
		var a: Array = Level.ROOMS[r]
		var k := 1. - exp(-2.5 * dt)
		_reverb.room_size = lerpf(_reverb.room_size, a[5], k); _reverb.damping = lerpf(_reverb.damping, a[6], k); _reverb.wet = lerpf(_reverb.wet, a[7], k)
	ring = maxf(0., ring - dt * .20)
	var close := 99. # whoever is after you, and how near
	for m in monsters:
		if not m.dead and m.state == "hunt": close = minf(close, m.global_position.distance_to(player.global_position))
	var fear := clampf(1.05 - close * .085, 0., .85)
	tension = lerpf(tension, fear, 1. - exp(-.9 * dt)) if fear > tension else maxf(fear, tension - dt * .10)
	_tense.volume_db = lerpf(_tense.volume_db, linear_to_db(maxf(.001, tension * .55)), 1. - exp(-1.6 * dt))
	_tinnitus.volume_db = linear_to_db(maxf(.0003, pow(clampf(ring - .25, 0., 1.), 2.) * .10))
	_muffle.cutoff_hz = lerpf(_muffle.cutoff_hz, (20500. - 16500. * smoothstep(.3, 1.2, ring)) * (1. if player.health > 25. or player.dead else .35) * (.12 if get_tree().paused else 1.), 1. - exp(-5. * dt))


# ------------------------------------------------------------------ picture
func _picture() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.42, .52, .62)
	env.ambient_light_energy = .034
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 5.0
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = .10
	env.sdfgi_bounce_feedback = .35
	env.sdfgi_read_sky_light = false
	env.sdfgi_energy = 1.0
	env.ssao_enabled = true; env.ssao_radius = .55; env.ssao_intensity = 2.6; env.ssao_power = 1.6
	env.ssil_enabled = true; env.ssil_radius = 2.2; env.ssil_intensity = .8
	env.ssr_enabled = true; env.ssr_max_steps = 56; env.ssr_fade_in = .1; env.ssr_fade_out = 1.6
	env.glow_enabled = true; env.glow_intensity = .55; env.glow_bloom = .04; env.glow_hdr_threshold = 1.0; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = .020; env.volumetric_fog_albedo = Color(.82, .86, .88); env.volumetric_fog_length = 20.; env.volumetric_fog_anisotropy = .45; env.volumetric_fog_gi_inject = .4; env.volumetric_fog_ambient_inject = 0.
	env.adjustment_enabled = true; env.adjustment_contrast = 1.06; env.adjustment_saturation = .95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ------------------------------------------------------------------ pausing
func _input(e: InputEvent) -> void:
	if testing or not ready_to_play:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE: if story.mode != "menu": pause(not get_tree().paused)
			KEY_F11: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and not testing and ready_to_play and story and story.mode != "menu" and not story.over:
		pause(true)


func pause(on: bool) -> void:
	get_tree().paused = on
	ui.pause(on)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or story.mode == "menu" else Input.MOUSE_MODE_CAPTURED


func restart() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.
	get_tree().reload_current_scene()


func spawn(at: Vector3, kind := "crew", state := "idle", face := INF) -> Monster:
	var m := Monster.new()
	m.kind = kind
	m.position = at
	m.yaw = face if face != INF else atan2(player.global_position.x - at.x, player.global_position.z - at.z)
	m.state = state
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	monsters.append(m)
	if story and story.truth: # once the lights are on, nobody is a monster any more
		m.reveal(true); m.plead()
	return m


## draws every effect once behind the black screen, so nothing stutters the first time it is seen
func warm() -> void:
	var began := Time.get_ticks_msec()
	if testing: print("  warm-up starts %d ms after launch" % began)
	AudioServer.set_bus_mute(0, true)
	var c := player.cam
	var was := c.global_transform
	var held := player.control
	player.control = false
	c.global_transform = Transform3D(Basis(), Vector3(0, 1.5, 1.4))
	player.arms.visible = true
	var ms: Array[Monster] = []
	for i in Monster.KINDS.size():
		var m := spawn(Vector3(-1.2 + i * .8, 0, -1.2), Monster.KINDS.keys()[i])
		m.set_physics_process(false)
		ms.append(m)
	await get_tree().process_frame
	var at := Vector3(0, 1.2, -.4)
	for i in 6:
		fx.jet(at, Vector3(i - 2, 1, 0)); fx.spatter(at, Vector3.UP); fx.wound(at, Vector3.FORWARD, at, 1.); fx.impact(Vector3(i * .1, 1.9, -4.), Vector3.BACK, Vector3.FORWARD, ["metal", "stone", "wood", "glass", "cloth", "plastic"][i]); fx.muzzle_smoke(at, Vector3.UP); fx.splash(at)
		await get_tree().process_frame
	fx.gibs(at, Vector3.UP, 4, 3); fx.casing(at, Vector3.UP); fx.casing(at, Vector3.UP, true); fx.pool(Vector3(0, 0, -.5), .5); fx.footprint(Vector3(.3, 0, -.5), Vector3.FORWARD, true, 1.)
	player.arms.flash(true)
	player.arms.show_all(true)
	for m in ms:
		Lib.split_mesh(m.mesh_name()); Lib.split_mesh(m.mesh_name() + "_lo")
	ms[0].sever("faL", Vector3.FORWARD, 1.); ms[0].pop(Vector3.FORWARD); ms[0].sever("head", Vector3.FORWARD, 1.); ms[0].die(Vector3.FORWARD, 1., 2); ms[0].halve(Vector3.FORWARD, 1.)
	for i in 26:
		player.arms.flash(i < 6)
		if i == 10:
			for m in ms: m.reveal(true)
		if ui.sharp > .97 and (i == 19 or i == 23): ui.eased = 1 if i == 19 else 0; ui.quality() # the other way of smoothing, too
		c.global_transform.origin = Vector3(0, 1.5, 1.4) if i < 18 else Vector3(-2.5, 1.5, [-15, -25, -44, -55][i % 4])
		await get_tree().process_frame
	for m in ms:
		monsters.erase(m)
		m.queue_free()
	kills = 0; story.names.clear(); story.begged = 0; story._flags.clear(); story.hush_all()
	await get_tree().process_frame
	fx.clear()
	story.dress()
	player.arms.show_all(false)
	player.arms.visible = player.armed
	c.global_transform = was
	player.control = held
	_slow_until = 0
	Engine.time_scale = 1.
	AudioServer.set_bus_mute(0, false)
	if testing: print("  warm-up took %d ms, %d ms after launch" % [Time.get_ticks_msec() - began, Time.get_ticks_msec()])


var _gpu := 8.
var _settle := 4.
var _light := 0.
var _patience := 9.
var _raised := -99.


## draws a little less while the graphics card cannot keep up with 60 a second, and everything again when it can
func _keep_up(dt: float, ms: float) -> void:
	_gpu = lerpf(_gpu, ms, 1. - exp(-dt * 2.))
	_settle -= dt; _raised += dt
	if _settle > 0.: return
	if _gpu > 15.6 and ui.eased < 3:
		if _raised < 25.: _patience = minf(_patience * 2., 150.) # it was too early to go up
		ui.eased += 1; ui.quality(); _settle = 2.; _light = 0.
	elif _gpu < 10.4 and ui.eased > 0:
		_light += dt
		if _light > _patience: ui.eased -= 1; ui.quality(); _settle = 2.; _light = 0.; _raised = 0.
	else: _light = 0.


func _process(dt: float) -> void:
	if not ready_to_play or player == null:
		return
	_listen(dt)
	if get_tree().paused:
		return
	if not testing: _keep_up(minf(dt / maxf(Engine.time_scale, .01), .1), RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	var tight := Time.get_ticks_msec() < _slow_until
	if not testing or slowmo:
		var ts := move_toward(Engine.time_scale, .20 if tight else 1., (dt / maxf(Engine.time_scale, .01)) * (30. if tight else 3.2))
		Engine.time_scale = ts
		Engine.physics_ticks_per_second = 120 if ts > .6 else 360 # finer steps, so slow motion stays smooth
	now += dt
	black = move_toward(black, black_to, dt * .55)
	post.set_shader_parameter("t", now); post.set_shader_parameter("black", black); post.set_shader_parameter("hurt", player.hurt_flash); post.set_shader_parameter("low", clampf(1. - player.health / 45., 0, 1)); post.set_shader_parameter("lens", player.blood_lens); post.set_shader_parameter("ads", player.ads)
	post.set_shader_parameter("ring", ring); post.set_shader_parameter("sick", story.sick)
	_blur_step(dt)
	_fan.pitch_scale = lerpf(_fan.pitch_scale, 1. if level.power else .45, 1. - exp(-.6 * dt))
	var c := player.cam.global_position
	fx.motes.global_position = c - player.cam.global_basis.z * 2.
