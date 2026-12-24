class_name Game
extends Node3D
## Room one: the mortuary. Builds the level, lights, sound, interface and the opening scene.

static var I: Game
static var player: Player
static var fx: Fx
static var monsters: Array[Monster] = []
static var now := 0.0

var kills := 0
var env: Environment
var post: ShaderMaterial
var testing := false
var slowmo := false
var story := false # the self test plays the story too
var _skip := false
static var _seen := false
var _doors: Array[Node3D] = []
var _door_block: StaticBody3D
var _door_open := false
var _door_t := 0.0
var _lamp_a: SpotLight3D
var _lamp_b: SpotLight3D
var _hall: OmniLight3D
var _bulbs := {}
var _voices: Array[AudioStreamPlayer] = []
var _voices3: Array[AudioStreamPlayer3D] = []
var _vi := 0
var _v3 := 0
var _sub: Label
var _ammo: Label
var _prompt: Label
var _dot: Control
var _pause: Label
var _black := 1.0
var _black_to := 1.0
var _pickup: Node3D
var _wave := 0
var _queue := 0
var _spawn_t := -1.0
var _over := false
var _said := {}
var _line := 0


static func ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	if a.is_equal_approx(b):
		return {}
	return I.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


## at = null plays flat in the ears, otherwise at a point in the room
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
		p.stream = Lib.snd(n); p.volume_db = db; p.pitch_scale = pitch; p.global_position = at; p.play()


static var _slow_until := 0


## a moment of slow motion when something comes apart (real seconds)
static func slow(sec: float) -> void:
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(sec * 1000.))


static func noise() -> void:
	for m in monsters:
		m.wake()


static func killed(_m: Monster) -> void:
	I.kills += 1
	if I._black < .99: I._after_kill()


func _enter_tree() -> void:
	I = self
	monsters.clear()
	now = 0.0
	Engine.time_scale = 1.


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	testing = args.size() > 0 and args[0] == "--test"
	_inputs()
	_audio()
	_level()
	_lights()
	fx = Fx.new()
	add_child(fx)
	player = Player.new()
	add_child(player)
	_interface()
	player.global_position = Vector3(-.62, 0, 1.0)
	if testing:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
		DisplayServer.window_set_position(Vector2i(-6000, 0)) # out of the way of whoever is using the computer
		var t := Node.new()
		t.set_script(load("res://scripts/selftest.gd"))
		add_child(t)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_opening()


func _inputs() -> void:
	var keys := {forward = [KEY_W, KEY_UP], back = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT], run = [KEY_SHIFT], reload = [KEY_R], torch = [KEY_F], use = [KEY_E], more = [KEY_N], skip = [KEY_SPACE]}
	for a: String in keys:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for k: Key in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a: Array in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
			var e := InputEventMouseButton.new()
			e.button_index = a[1]
			InputMap.action_add_event(a[0], e)


func _audio() -> void:
	if AudioServer.get_bus_index("Room") < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, "Room")
		var r := AudioEffectReverb.new()
		r.room_size = .62; r.damping = .45; r.wet = .20; r.dry = .92; r.hipass = .12
		AudioServer.add_bus_effect(b, r)
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for i in 26:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Room"; p.unit_size = 4.5; p.max_db = 5.
		add_child(p)
		_voices3.append(p)
	var d := AudioStreamPlayer.new()
	d.stream = Lib.looped("drone"); d.volume_db = -13.
	add_child(d)
	d.play()


# ------------------------------------------------------------------ level
func _level() -> void:
	var room: Node3D = load("res://assets/mesh/room.glb").instantiate()
	add_child(room)
	for m in Lib.dress(room):
		var g := String(m.get_parent().name)
		var n := String(m.name)
		m.layers = 1
		if g.begins_with("lamp") and n.contains("bulb"):
			var b := Lib.mat("bulb").duplicate() as StandardMaterial3D
			m.set_surface_override_material(0, b)
			_bulbs[g] = b
		if n.contains("glow") or n.contains("bulb") or n.contains("xray") or n.contains("tube") or n.contains("glass"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n.contains("glass"):
			continue
		var body := StaticBody3D.new()
		body.collision_layer = 1; body.collision_mask = 0
		body.set_meta("metal", n.contains("steel") or n.contains("paint"))
		var c := CollisionShape3D.new()
		c.shape = m.mesh.create_trimesh_shape()
		body.add_child(c)
		m.add_child(body)
	for n in ["doorL", "doorR"]:
		_doors.append(room.find_child(n, true, false))
	# plain boxes for walking, ragdolls and the navigation mesh
	var solids: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/mesh/room_solids.json"))
	var walk := StaticBody3D.new()
	walk.collision_layer = 2; walk.collision_mask = 0
	var pm := PhysicsMaterial.new(); pm.friction = 1.0
	walk.physics_material_override = pm
	add_child(walk)
	var geo := NavigationMeshSourceGeometryData3D.new()
	for s: Array in solids:
		var lo := Vector3(s[0], s[1], s[2])
		var hi := Vector3(s[3], s[4], s[5])
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new(); b.size = hi - lo
		c.shape = b; c.position = (lo + hi) * .5
		walk.add_child(c)
		var bm := BoxMesh.new(); bm.size = hi - lo
		geo.add_faces(bm.get_faces(), Transform3D(Basis(), (lo + hi) * .5))
	_door_block = StaticBody3D.new()
	_door_block.collision_layer = 2
	var dc := CollisionShape3D.new()
	var db := BoxShape3D.new(); db.size = Vector3(1.8, 2.3, .1)
	dc.shape = db; dc.position = Vector3(0, 1.15, -4.15)
	_door_block.add_child(dc)
	add_child(_door_block)
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, .1)
	NavigationServer3D.map_set_cell_height(map, .1)
	var nav := NavigationMesh.new()
	nav.cell_size = .1; nav.cell_height = .1; nav.agent_radius = .3; nav.agent_height = 1.6; nav.agent_max_climb = .1
	NavigationServer3D.bake_from_source_geometry_data(nav, geo)
	var reg := NavigationRegion3D.new()
	reg.navigation_mesh = nav
	add_child(reg)
	# old blood: something happened here before you woke up
	seed(11)
	var f := func(n: String, p: Vector3, nr: Vector3, s: float, up := Vector3.ZERO) -> void: _old.append([n, p, nr, s, up])
	f.call("smear", Vector3(.1, 0, -2.6), Vector3.UP, 1.3, Vector3(.1, 0, 1)); f.call("smear", Vector3(.25, 0, -3.7), Vector3.UP, 1.3, Vector3(0, 0, 1)); f.call("smear", Vector3(.1, 0, -5.4), Vector3.UP, 1.4, Vector3(-.1, 0, 1)); f.call("smear", Vector3(-.2, 0, -6.9), Vector3.UP, 1.4, Vector3(-.2, 0, 1))
	f.call("pool0", Vector3(-3.55, 0, -1.6), Vector3.UP, 1.5); f.call("splat1", Vector3(-2.9, 0, -.9), Vector3.UP, .9); f.call("drip1", Vector3(1.35, 1.25, -4.0), Vector3.BACK, 1.5, Vector3.UP); f.call("spray0", Vector3(-1.9, 1.7, -4.0), Vector3.BACK, 1.6, Vector3(.6, 1, 0)); f.call("drip0", Vector3(5.0, 1.55, .1), Vector3.LEFT, 1.4, Vector3.UP); f.call("splat2", Vector3(.75, 0, 2.3), Vector3.UP, 1.1); f.call("drip2", Vector3(-1.6, 1.4, -8.1), Vector3.RIGHT, 1.7, Vector3.UP); f.call("pool1", Vector3(-.7, 0, -9.0), Vector3.UP, 1.4)
	randomize()


var _old: Array = []
var _dressed := false


func _dress_blood() -> void:
	_dressed = true
	for o: Array in _old:
		fx.decal(o[0], o[1], o[2], o[3], o[4]).modulate = Color(.42, .38, .36)


func _lights() -> void:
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
	_lamp_a = _spot(Vector3(1.75, 2.34, .45), Vector3(.12, -1, .02), 48., 5.2, 4.6, Color(1, .90, .72))
	_lamp_b = _spot(Vector3(-1.55, 2.34, .35), Vector3(-.1, -1, -.48), 44., 5.0, 1.2, Color(.92, .96, 1))
	var x := OmniLight3D.new() # x-ray viewer glow
	x.position = Vector3(4.62, 1.75, -1.2); x.light_color = Color(.62, .84, 1); x.light_energy = .55; x.omni_range = 4.2; x.shadow_enabled = true; x.light_specular = 0.
	add_child(x)
	_hall = OmniLight3D.new()
	_hall.position = Vector3(0, 2.75, -10.6); _hall.light_color = Color(.70, .92, .84); _hall.light_energy = 1.7; _hall.omni_range = 9.; _hall.shadow_enabled = true; _hall.light_volumetric_fog_energy = 1.2; _hall.light_specular = .4
	add_child(_hall)
	var hum := AudioStreamPlayer3D.new()
	hum.stream = Lib.looped("buzz"); hum.volume_db = -20.; hum.unit_size = 1.6; hum.position = _lamp_a.position
	add_child(hum)
	hum.play()


func _spot(at: Vector3, dir: Vector3, angle: float, rng: float, e: float, c: Color) -> SpotLight3D:
	var s := SpotLight3D.new()
	add_child(s)
	s.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.RIGHT), at)
	s.spot_angle = angle; s.spot_range = rng; s.light_energy = e; s.light_color = c; s.shadow_enabled = true; s.light_size = .16; s.light_specular = .12; s.spot_angle_attenuation = .55; s.light_volumetric_fog_energy = .22; s.light_indirect_energy = 1.5
	s.shadow_bias = .03
	return s


# ------------------------------------------------------------------ interface
func _interface() -> void:
	var l := CanvasLayer.new()
	add_child(l)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = Lib.shader_mat("post", {noise = Lib.tex("flesh"), drops = Lib.tex("splat1_a")})
	r.material = post
	l.add_child(r)
	var l2 := CanvasLayer.new()
	l2.layer = 2
	add_child(l2)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"])
	font.font_weight = 500
	var mk := func(size: int, preset: int, al: int) -> Label:
		var t := Label.new()
		t.add_theme_font_override("font", font); t.add_theme_font_size_override("font_size", size)
		t.add_theme_color_override("font_color", Color(.92, .90, .84)); t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .9)); t.add_theme_constant_override("shadow_offset_y", 2); t.add_theme_constant_override("shadow_outline_size", 5)
		t.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 0)
		t.horizontal_alignment = al
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l2.add_child(t)
		return t
	_sub = mk.call(27, Control.PRESET_BOTTOM_WIDE, HORIZONTAL_ALIGNMENT_CENTER)
	_sub.offset_top = -170; _sub.offset_bottom = -90; _sub.offset_left = 120; _sub.offset_right = -120
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt = mk.call(22, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.offset_left = -300; _prompt.offset_right = 300; _prompt.offset_top = 60; _prompt.offset_bottom = 100
	_ammo = mk.call(34, Control.PRESET_BOTTOM_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo.offset_left = -240; _ammo.offset_right = -46; _ammo.offset_top = -86; _ammo.offset_bottom = -36
	_pause = mk.call(24, Control.PRESET_FULL_RECT, HORIZONTAL_ALIGNMENT_CENTER)
	_pause.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.visible = false
	_dot = Control.new()
	_dot.set_anchors_preset(Control.PRESET_CENTER); _dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.draw.connect(func() -> void: _dot.draw_circle(Vector2.ZERO, 1.8, Color(1, 1, 1, .55), true, -1., true))
	l2.add_child(_dot)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in get_children():
		if n is Player or n is Fx or n is AudioStreamPlayer3D:
			n.process_mode = Node.PROCESS_MODE_PAUSABLE


func say(text: String, hold := 0.0) -> void:
	_line += 1
	var id := _line
	_sub.text = text
	_sub.modulate.a = 1.
	var left := hold if hold > 0 else 1.6 + text.length() * .052
	while left > 0. and not _skip:
		await get_tree().process_frame
		if not get_tree().paused:
			left -= get_process_delta_time()
	if id == _line:
		_sub.text = ""


func radio(text: String) -> void:
	if _skip:
		return
	play("radio", null, -15., randf_range(.9, 1.1))
	await say("MARA:  " + text)
	if _skip:
		return
	await get_tree().create_timer(.35, false).timeout


func _input(e: InputEvent) -> void:
	if testing:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE: _set_pause(not get_tree().paused)
			KEY_F11: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_Q:
				if get_tree().paused: get_tree().quit()
			KEY_BRACKETLEFT: player.sens = maxf(.0005, player.sens * .87); _set_pause(get_tree().paused)
			KEY_BRACKETRIGHT: player.sens = minf(.009, player.sens * 1.15); _set_pause(get_tree().paused)
	elif e is InputEventMouseButton and e.pressed and get_tree().paused:
		_set_pause(false)
		get_viewport().set_input_as_handled()


func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and not testing and _pause:
		_set_pause(true)


func _set_pause(on: bool) -> void:
	get_tree().paused = on
	_pause.visible = on
	_pause.text = "PAUSED\n\nClick to carry on\n\nW A S D  move      Shift  run      Mouse  look\nLeft click  shoot      Right click  aim      R  reload\nF  torch      E  pick up      N  bring another one\n\n[  ]  mouse speed  %.1f      F11  window      Q  quit" % (player.sens * 1000.)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ the scene
func _opening() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_put_pistol()
	var c := player.cam
	var bed := Vector3(-1.55, 1.02, 1.28)
	c.global_transform = Transform3D(Basis.from_euler(Vector3(1.25, 0, .10)), bed)
	await warm()
	_skip = _seen # the second time you wake up, you know where you are
	await radio("...hello? Is that breathing? Oh, thank God.")
	_black_to = 0.
	await radio("You are in the mortuary. You're not dead. Not yet.")
	var up := Vector3(-1.45, 1.36, .95)
	var stand := Vector3(-.62, 1.62, 1.0)
	if not _skip:
		var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_method(func(k: float) -> void: c.global_transform = Transform3D(Basis(Quaternion.from_euler(Vector3(1.25, 0, .10)).slerp(Quaternion.from_euler(Vector3(-.12, -.35, .05)), k)), bed.lerp(up, k)), 0., 1., 1.9)
		t.tween_interval(.3)
		t.tween_method(func(k: float) -> void: c.global_transform = Transform3D(Basis(Quaternion.from_euler(Vector3(-.12, -.35, .05)).slerp(Quaternion.from_euler(Vector3(-.10, -.95, 0)), k)), up.lerp(stand, k) + Vector3(0, -sin(k * PI) * .10, 0)), 0., 1., 1.5)
		await t.finished
	_black_to = 0.
	_skip = false
	_seen = true
	player.yaw = -.95
	player.pitch = -.10
	player.control = true
	player.torch.visible = true
	play("torch", null, -8.)
	await radio("The gas took everyone else. What is left of them still walks.")
	if not player.armed:
		await radio("There's a pistol on the other table, under the lamp. Take it.")


## draws every effect once behind the black screen, so nothing stutters the first time it is seen
func warm() -> void:
	var began := Time.get_ticks_msec()
	AudioServer.set_bus_mute(0, true)
	var c := player.cam
	var was := c.global_transform
	var held := player.control
	player.control = false
	c.global_transform = Transform3D(Basis(), Vector3(0, 1.5, 1.4))
	player.arms.visible = true
	var m := spawn(Vector3(0, 0, -1.2))
	m.set_physics_process(false)
	Lib.split_mesh("monster", 1.115)
	Lib.split_mesh("monster_lo", 1.115)
	await get_tree().process_frame
	var at := Vector3(0, 1.2, -.4)
	for i in 5:
		fx.jet(at, Vector3(i - 2, 1, 0)); fx.spatter(at, Vector3.UP); fx.wound(at, Vector3.FORWARD, at, 1.); fx.impact(Vector3(i * .1, 1.9, -4.), Vector3.BACK, Vector3.FORWARD, i % 2 == 0); fx.muzzle_smoke(at, Vector3.UP)
		await get_tree().process_frame
	fx.gibs(at, Vector3.UP, 4, 3); fx.casing(at, Vector3.UP); fx.pool(Vector3(0, 0, -.5), .5)
	player.arms._flash.visible = true
	m.sever("faL", Vector3.FORWARD, 1.); m._pop(Vector3.FORWARD); m.sever("head", Vector3.FORWARD, 1.); m.die(Vector3.FORWARD, 1., 2); m.halve(Vector3.FORWARD, 1.)
	for i in 24:
		player.arms._flash.visible = i < 6
		await get_tree().process_frame
	monsters.erase(m)
	m.queue_free()
	kills = 0
	await get_tree().process_frame
	fx.clear()
	_dress_blood()
	player.arms.visible = player.armed
	c.global_transform = was
	player.control = held
	_slow_until = 0
	Engine.time_scale = 1.
	AudioServer.set_bus_mute(0, false)
	if testing: print("  warm-up took %d ms, %d ms after launch" % [Time.get_ticks_msec() - began, Time.get_ticks_msec()])


func _put_pistol() -> void:
	_pickup = load("res://assets/mesh/pistol.glb").instantiate()
	add_child(_pickup)
	Lib.dress(_pickup)
	_pickup.global_transform = Transform3D(Basis.from_euler(Vector3(0, .9, PI / 2)), Vector3(1.62, .892, .30))


func _take() -> void:
	_pickup.queue_free()
	_pickup = null
	_prompt.text = ""
	player.arm()
	radio("Good. Anything that comes through that door is not a person. Remember that.")
	await get_tree().create_timer(2.4, false).timeout
	for i in 3:
		play("door_slam", Vector3(0, 1.2, -4.2), -8. + i * 2., randf_range(1.1, 1.25))
		for d in _doors:
			d.rotation.y = .05 * (1 if d.name == "doorR" else -1)
		await get_tree().create_timer(.07, false).timeout
		for d in _doors:
			d.rotation.y = 0.
		await get_tree().create_timer(randf_range(.45, .8), false).timeout
	open_doors()
	spawn(Vector3(0, 0, -5.4)).wake()
	radio("Shoot it!")


func open_doors() -> void:
	if _door_open:
		return
	_door_open = true
	_door_block.queue_free()
	play("door_slam", Vector3(0, 1.2, -4.2), 4., .95)


func spawn(at: Vector3) -> Monster:
	var m := Monster.new()
	m.position = at
	m.yaw = atan2(player.global_position.x - at.x, player.global_position.z - at.z)
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	monsters.append(m)
	while monsters.size() > 14: # the oldest body goes once it is out of the way
		var i := monsters.find_custom(func(q: Monster) -> bool: return q.dead)
		if i < 0:
			break
		monsters[i].queue_free()
		monsters.remove_at(i)
	return m


func _after_kill() -> void:
	if testing and not story:
		return
	if monsters.any(func(m: Monster) -> bool: return not m.dead) or _queue > 0:
		return
	_wave += 1
	match _wave:
		1: radio("Clean. See? Nothing behind the eyes.")
		2: radio("They were wearing something orange. Did you notice? ...Never mind.")
		4: radio("Don't listen to the sounds they make. It isn't words.")
	_queue = mini(1 + _wave / 2, 4)
	_spawn_t = 5.5


func player_died() -> void:
	_over = true
	_black_to = .72
	play("death1", null, -8.)
	await get_tree().create_timer(1.6, false).timeout
	_line += 1
	_sub.text = "They held you down.\nClick to wake up again."


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("skip") and not player.control and not _seen:
		_skip = true
		_line += 1
		_sub.text = ""
		_said.skip = true
	if _over and _sub.text != "" and e.is_action_pressed("fire"):
		get_tree().reload_current_scene()
	elif e.is_action_pressed("use") and _pickup and _near_pistol():
		_take()
	elif e.is_action_pressed("more") and _door_open and not _over:
		_queue += 1
		if _spawn_t < 0:
			_spawn_t = .1


func _near_pistol() -> bool:
	var d := _pickup.global_position - player.cam.global_position
	return player.control and d.length() < 1.75 and d.normalized().dot(-player.cam.global_basis.z) > .80


func _process(dt: float) -> void:
	if not _dressed: _dress_blood()
	if get_tree().paused:
		return
	var tight := Time.get_ticks_msec() < _slow_until
	if not testing or slowmo:
		var ts := move_toward(Engine.time_scale, .20 if tight else 1., (dt / maxf(Engine.time_scale, .01)) * (30. if tight else 3.2))
		Engine.time_scale = ts
		Engine.physics_ticks_per_second = 120 if ts > .6 else 360 # finer steps, so slow motion stays smooth
	now += dt
	_black = move_toward(_black, _black_to, dt * .55)
	post.set_shader_parameter("t", now); post.set_shader_parameter("black", _black); post.set_shader_parameter("hurt", player.hurt_flash); post.set_shader_parameter("low", clampf(1. - player.health / 45., 0, 1)); post.set_shader_parameter("lens", player.blood_lens); post.set_shader_parameter("ads", player.ads)
	_ammo.text = ("%d" % player.ammo) if player.armed and not player.dead else ""
	_ammo.modulate = Color(1, .35, .25) if player.ammo <= 3 else Color.WHITE
	_dot.visible = player.control and player.armed and player.ads < .4 and not player.dead
	_dot.queue_redraw()
	if _pickup:
		_prompt.text = "E   take the pistol" if _near_pistol() else ""
	elif player.armed and player.ammo == 0 and not player.arms.busy():
		_prompt.text = "R   reload"
	elif _prompt.text != "":
		_prompt.text = ""
	if _door_open and _door_t < 1.:
		_door_t = minf(1., _door_t + dt * 3.2)
		var k := 1. - pow(1. - _door_t, 3.)
		for d in _doors:
			d.rotation.y = (1.62 if d.name == "doorR" else -1.62) * (k + sin(_door_t * PI * 2.) * .03)
	if _spawn_t >= 0:
		_spawn_t -= dt
		if _spawn_t < 0 and _queue > 0:
			_queue -= 1
			spawn(Vector3(randf_range(-.8, .4), 0, randf_range(-12.2, -10.8))).wake()
			_spawn_t = randf_range(1.2, 3.) if _queue > 0 else -1.
	# tired lamps
	var a := .84 + .10 * sin(now * 1.3) * sin(now * .7) - (.62 if sin(now * 43.) * sin(now * 3.1) > .82 else 0.)
	_lamp_a.light_energy = 4.6 * a
	var b := 1. if sin(now * 29.) * sin(now * 5.3) + sin(now * 1.9) * .5 > .1 else .08
	_lamp_b.light_energy = 1.2 * b
	if _bulbs.has("lampA"): _bulbs.lampA.emission_energy_multiplier = 3.4 * a
	if _bulbs.has("lampB"): _bulbs.lampB.emission_energy_multiplier = 1.1 * b
	_hall.light_energy = 1.7 * (1. if sin(now * 23.) + sin(now * 2.3) * 1.6 > -1.7 else .15) # a dying tube in the corridor; pale, so blood stands out against it
