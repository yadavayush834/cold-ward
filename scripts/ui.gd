class_name Ui
extends CanvasLayer
## Everything flat on the screen: subtitles, prompts, ammunition, notes, menus, the end.

const PAPER := Color(.92, .90, .84)
var post: ShaderMaterial
var font: SystemFont
var hand: SystemFont
var _top: CanvasLayer
var _sub: Label
var _who: Label
var _ammo: Label
var _prompt: Label
var _goal: Label
var _hint: Label
var _dot: Control
var _load: Label
var _menu: Control
var _note: Control
var _note_text: Label
var _end: Control
var _ammo_t := 0.
var _ammo_was := ""
var _goal_t := 0.
var _hint_t := 0.
var _line := 0
var cfg := ConfigFile.new()
var sens := 2.1
var volume := .9
var gamma := 1.
var blur := .5 ## 0 none, 1 a lot
var eased := 0 ## steps below that while the graphics card cannot keep up
var sharp := 1. ## how much of the full picture is really drawn, the rest is worked out from the frames before
var best := 0
var skip := false
var marker := 0. # hit feedback in survival


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cfg.load("user://settings.cfg")
	sens = cfg.get_value("s", "sens", 2.1); volume = cfg.get_value("s", "volume", .9); gamma = cfg.get_value("s", "gamma", 1.); blur = cfg.get_value("s", "blur", .5); sharp = cfg.get_value("s", "sharp", 1.); best = cfg.get_value("s", "best", 0)
	if sharp <= .97: quality()
	font = SystemFont.new(); font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Arial"]); font.font_weight = 500
	hand = SystemFont.new(); hand.font_names = PackedStringArray(["Ink Free", "Segoe Print", "Comic Sans MS"]); hand.font_weight = 600
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = Lib.shader_mat("post", {noise = Lib.tex("flesh"), drops = Lib.tex("splat1_a")})
	r.material = post
	add_child(r)
	_top = CanvasLayer.new(); _top.layer = 2
	add_child(_top)
	_sub = _text(27, Control.PRESET_BOTTOM_WIDE, HORIZONTAL_ALIGNMENT_CENTER)
	_sub.offset_top = -178; _sub.offset_bottom = -92; _sub.offset_left = 180; _sub.offset_right = -180
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_who = _text(17, Control.PRESET_BOTTOM_WIDE, HORIZONTAL_ALIGNMENT_CENTER)
	_who.offset_top = -204; _who.offset_bottom = -180; _who.modulate = Color(.75, .86, .82, .9)
	_prompt = _text(22, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.offset_left = -400; _prompt.offset_right = 400; _prompt.offset_top = 60; _prompt.offset_bottom = 100
	_ammo = _text(32, Control.PRESET_BOTTOM_RIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo.offset_left = -420; _ammo.offset_right = -46; _ammo.offset_top = -86; _ammo.offset_bottom = -36
	_goal = _text(21, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT)
	_goal.offset_left = 46; _goal.offset_top = 40; _goal.offset_right = 900; _goal.offset_bottom = 80
	_hint = _text(20, Control.PRESET_BOTTOM_LEFT, HORIZONTAL_ALIGNMENT_LEFT)
	_hint.offset_left = 46; _hint.offset_top = -86; _hint.offset_right = 700; _hint.offset_bottom = -36
	_dot = Control.new()
	_dot.set_anchors_preset(Control.PRESET_CENTER); _dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.draw.connect(func() -> void:
		_dot.draw_circle(Vector2.ZERO, 1.8, Color(1, 1, 1, .55), true, -1., true)
		if marker > 0.:
			for a in 4:
				var d := Vector2.RIGHT.rotated(PI / 4 + a * PI / 2)
				_dot.draw_line(d * 7., d * 14., Color(1, .25, .18, marker), 2., true))
	_top.add_child(_dot)
	_load = _text(20, Control.PRESET_FULL_RECT, HORIZONTAL_ALIGNMENT_CENTER)
	_load.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _load.visible = false
	apply()


func _text(size: int, preset: int, al: int, parent: Node = null, f: Font = null) -> Label:
	var t := Label.new()
	t.add_theme_font_override("font", f if f else font); t.add_theme_font_size_override("font_size", size)
	t.add_theme_color_override("font_color", PAPER); t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .9)); t.add_theme_constant_override("shadow_offset_y", 2); t.add_theme_constant_override("shadow_outline_size", 5)
	t.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 0)
	t.horizontal_alignment = al
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else _top).add_child(t)
	return t


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(.0001, volume)))
	if Game.player: Game.player.sens = sens * .001
	post.set_shader_parameter("gamma", gamma)
	cfg.set_value("s", "sens", sens); cfg.set_value("s", "volume", volume); cfg.set_value("s", "gamma", gamma); cfg.set_value("s", "blur", blur); cfg.set_value("s", "sharp", sharp); cfg.set_value("s", "best", best)
	if Game.I and not Game.I.testing: cfg.save("user://settings.cfg")


func loading(on: bool) -> void:
	_load.visible = on
	_load.text = "COLD WARD\n\nloading" if on else ""


# ------------------------------------------------------------------ words
## who may be empty. Waits as long as the line takes to say
func say(who: String, text: String, hold := 0.) -> void:
	_line += 1
	var id := _line
	_sub.text = text
	_who.text = who
	var left := hold if hold > 0. else 1.5 + text.length() * .052
	while left > 0. and not skip:
		await get_tree().process_frame
		if not get_tree().paused: left -= get_process_delta_time() / maxf(Engine.time_scale, .05) if Engine.time_scale < .9 else get_process_delta_time()
	if id == _line:
		_sub.text = ""; _who.text = ""


func hush() -> void:
	_line += 1
	_sub.text = ""; _who.text = ""


func prompt(t: String) -> void:
	_prompt.text = t


func goal(t: String) -> void:
	_goal.text = t
	_goal_t = 9.


func hint(t: String, sec := 7.) -> void:
	_hint.text = t
	_hint_t = sec


func note(text: String) -> void:
	if _note == null:
		_note = Control.new(); _note.set_anchors_preset(Control.PRESET_FULL_RECT); _note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_top.add_child(_note)
		var shade := ColorRect.new(); shade.color = Color(0, 0, 0, .55); shade.set_anchors_preset(Control.PRESET_FULL_RECT); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_note.add_child(shade)
		var p := ColorRect.new(); p.color = Color(.80, .77, .67); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.set_anchors_preset(Control.PRESET_CENTER); p.offset_left = -270; p.offset_right = 270; p.offset_top = -330; p.offset_bottom = 330; p.rotation = -.02; p.pivot_offset = Vector2(270, 330)
		_note.add_child(p)
		for i in 15:
			var l := ColorRect.new(); l.color = Color(.35, .45, .60, .22); l.position = Vector2(34, 92 + i * 35); l.size = Vector2(472, 1); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(l)
		_note_text = _text(26, Control.PRESET_FULL_RECT, HORIZONTAL_ALIGNMENT_LEFT, p, hand)
		_note_text.add_theme_color_override("font_color", Color(.07, .08, .16)); _note_text.add_theme_constant_override("shadow_outline_size", 0); _note_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _note_text.offset_left = 38; _note_text.offset_right = -34; _note_text.offset_top = 44; _note_text.offset_bottom = -30
		var k := _text(18, Control.PRESET_BOTTOM_WIDE, HORIZONTAL_ALIGNMENT_CENTER, _note); k.offset_top = -54; k.offset_bottom = -24; k.text = "E   put it down"
	_note_text.text = text
	_note.visible = text != ""


func reading() -> bool:
	return _note != null and _note.visible


# ------------------------------------------------------------------ menus
func _button(t: String, f: Callable, size := 30) -> Button:
	var b := Button.new()
	b.text = t; b.flat = true; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font); b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(.80, .78, .72)); b.add_theme_color_override("font_hover_color", Color(1, .30, .22)); b.add_theme_color_override("font_pressed_color", Color(1, .5, .4))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8)); b.add_theme_constant_override("outline_size", 6)
	b.pressed.connect(func() -> void:
		Game.play("torch", null, -10.)
		f.call())
	b.mouse_entered.connect(func() -> void: Game.play("dry", null, -26., 1.5))
	return b


func _slider(t: String, lo: float, hi: float, v: float, f: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	var l := _text(22, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, h); l.text = t; l.custom_minimum_size = Vector2(190, 30)
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = (hi - lo) / 100.; s.value = v; s.custom_minimum_size = Vector2(300, 30); s.focus_mode = Control.FOCUS_NONE; s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	s.value_changed.connect(func(x: float) -> void:
		f.call(x)
		apply())
	return h


func close_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null


func _panel(title: String, dark: float) -> VBoxContainer:
	close_menu()
	_menu = Control.new(); _menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top.add_child(_menu)
	var g := ColorRect.new(); g.color = Color(0, 0, 0, dark); g.set_anchors_preset(Control.PRESET_FULL_RECT); g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(g)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_LEFT_WIDE); v.offset_left = 120; v.offset_top = 130; v.offset_right = 900; v.offset_bottom = -60
	v.add_theme_constant_override("separation", 8)
	_menu.add_child(v)
	var t := _text(74 if title == "COLD WARD" else 40, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, v); t.text = title
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 26); v.add_child(gap)
	return v


func menu() -> void:
	var v := _panel("COLD WARD", .10)
	v.add_child(_button("Story", func() -> void: close_menu(); Game.story.begin()))
	v.add_child(_button("Survival" + ("     best: %d" % best if best > 0 else ""), func() -> void: close_menu(); Game.story.survive()))
	v.add_child(_button("Controls and settings", func() -> void: settings(menu)))
	v.add_child(_button("Quit", func() -> void: get_tree().quit()))
	var w := _text(17, Control.PRESET_BOTTOM_LEFT, HORIZONTAL_ALIGNMENT_LEFT, _menu); w.offset_left = 122; w.offset_top = -62; w.offset_bottom = -34; w.text = "Very bloody. Best with headphones, in the dark."; w.modulate.a = .6


## less is faster
func quality() -> void:
	var v := get_viewport()
	var k := clampf(sharp * float([1., .85, .72, .60][eased]), .5, 1.)
	if k <= .97: v.use_taa = false # the other way smooths by itself
	v.scaling_3d_scale = k if k <= .97 else 1.
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if k <= .97 else Viewport.SCALING_3D_MODE_BILINEAR
	if k > .97: v.use_taa = true
	v.fsr_sharpness = .35


func settings(back: Callable) -> void:
	var v := _panel("Controls and settings", .72)
	v.add_child(_slider("Mouse speed", .5, 7., sens, func(x: float) -> void: sens = x))
	v.add_child(_slider("Volume", 0., 1., volume, func(x: float) -> void: volume = x))
	v.add_child(_slider("Brightness", .7, 1.6, gamma, func(x: float) -> void: gamma = x))
	v.add_child(_slider("Motion blur", 0., 1., blur, func(x: float) -> void: blur = x))
	v.add_child(_slider("Picture quality", .5, 1., sharp, func(x: float) -> void: sharp = x; quality()))
	var k := _text(20, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, v)
	k.text = "\nW A S D   move          Shift   run          C   crouch\nLeft click   shoot          Right click   aim          R   reload\n1  2  or wheel   change gun          V   shove them off\nE   use, pick up, read          F   torch          H   bandage yourself\nTab   what to do next          Esc   pause          F11   window\n"
	k.modulate.a = .85
	v.add_child(_button("Back", back, 26))


func pause(on: bool) -> void:
	if not on:
		close_menu()
		return
	var v := _panel("Paused", .60)
	v.add_child(_button("Carry on", func() -> void: Game.I.pause(false)))
	v.add_child(_button("Controls and settings", func() -> void: settings(func() -> void: pause(true))))
	v.add_child(_button("Back to the menu", func() -> void: Game.I.restart()))
	v.add_child(_button("Quit", func() -> void: get_tree().quit()))


## the last page: a slow column of text, then buttons
func ending(title: String, lines: Array) -> void:
	_end = Control.new(); _end.set_anchors_preset(Control.PRESET_FULL_RECT); _end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_end)
	var t := _text(38, Control.PRESET_TOP_WIDE, HORIZONTAL_ALIGNMENT_CENTER, _end); t.offset_top = 90; t.offset_bottom = 150; t.text = title; t.modulate.a = 0.
	create_tween().tween_property(t, "modulate:a", 1., 2.)
	await get_tree().create_timer(2.6).timeout
	var y := 190.
	var step := clampf(560. / maxf(lines.size(), 1.), 17., 34.)
	for l: String in lines:
		var q := _text(int(step * .66), Control.PRESET_TOP_WIDE, HORIZONTAL_ALIGNMENT_CENTER, _end); q.offset_top = y; q.offset_bottom = y + step; q.text = l; q.modulate.a = 0.
		create_tween().tween_property(q, "modulate:a", .92, 1.1)
		y += step
		await get_tree().create_timer(.62 if l != "" else .3).timeout
	await get_tree().create_timer(1.2).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var h := HBoxContainer.new(); h.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); h.offset_top = -80; h.offset_bottom = -34; h.alignment = BoxContainer.ALIGNMENT_CENTER; h.add_theme_constant_override("separation", 70)
	_end.add_child(h)
	h.add_child(_button("Menu", func() -> void: Game.I.restart(), 26))
	h.add_child(_button("Quit", func() -> void: get_tree().quit(), 26))


func _process(dt: float) -> void:
	var p: Player = Game.player
	if p == null: return
	marker = maxf(0., marker - dt * 5.)
	_dot.visible = p.control and p.armed and p.ads < .4 and not p.dead and not reading()
	_dot.queue_redraw()
	var a := p.ammo_text() if p.armed and not p.dead and not p.arms.bare and not Game.story.over and Game.I.black < .9 else ""
	if a != _ammo_was:
		_ammo_was = a; _ammo_t = 4.5
	_ammo_t -= dt
	_ammo.text = a
	_ammo.modulate = Color(1, .35, .25) if p.low() else Color.WHITE
	_ammo.modulate.a = 1. if p.low() else clampf(_ammo_t, .28, 1.)
	_goal_t -= dt; _hint_t -= dt
	if Input.is_action_pressed("goal") and p.control: _goal_t = maxf(_goal_t, 1.5)
	_goal.modulate.a = clampf(_goal_t, 0., 1.); _hint.modulate.a = clampf(_hint_t, 0., 1.)
