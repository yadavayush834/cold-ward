class_name Level
extends Node3D
## The hospital: every room's geometry, walking boxes, doors, glass, loose things, lamps, water and curtains.

## walking area x0, z0, x1, z1; what the floor sounds like; reverb: size, damping, wet
const ROOMS := {
	mortuary = [-5., -4., 5., 4., "tile", .62, .45, .20], corridor = [-1.6, -13.15, 1.6, -4., "tile", .50, .35, .24], hall = [-7., -23.15, 7., -13.15, "tile", .80, .40, .26], lift = [-9.3, -18.1, -7., -15.9, "metal", .15, .2, .14],
	ward = [-7.5, -41.15, 2.5, -23.15, "lino", .66, .62, .15], theatre = [2.5, -39., 10.3, -31., "lino", .46, .25, .20], link = [-5.6, -53.15, -1.1, -41.15, "water", .58, .12, .34], plant = [-9.5, -67., 4.5, -53.15, "concrete", .94, .30, .33]}
const LINKS := [["mortuary", "corridor"], ["corridor", "hall"], ["hall", "lift"], ["hall", "ward"], ["ward", "theatre"], ["ward", "link"], ["link", "plant"]]
const DOORS := [["d1", "door", Vector3(0, 0, -4.15), 0.], ["d2", "door", Vector3(0, 0, -13.15), 0.], ["d3", "door", Vector3(-2.5, 0, -23.15), 0.], ["d4", "door", Vector3(-2.5, 0, -41.15), 0.], ["d5", "door", Vector3(2.65, 0, -34), PI / 2], ["d6", "door2", Vector3(-2.5, 0, -53.15), 0.]]
const LOOSE := [
	["bucket", Vector3(-.72, 0, 1.45), .4, false], ["stool", Vector3(.55, 0, -.9), .7, true], ["gurney", Vector3(1.08, 0, -7.2), .07, false], ["bin", Vector3(-1.35, 0, -11.9), 0., false],
	["wheelchair", Vector3(-1.1, 0, -16.9), 2.5, false], ["wheelchair", Vector3(1.0, 0, -19.6), .6, true], ["gurney", Vector3(-5.9, 0, -18.95), .32, false], ["bin", Vector3(-3.3, 0, -17.6), 0., false], ["chair", Vector3(2.35, 0, -15.6), 1.1, true], ["iv", Vector3(-4.6, 0, -18.7), 0., true],
	["iv", Vector3(-5.35, 0, -26.45), .3, false], ["iv", Vector3(-6.9, 0, -29.55), 1.2, false], ["iv", Vector3(.75, 0, -31.75), 2., false], ["iv", Vector3(-3.4, 0, -36.9), .5, true], ["wheelchair", Vector3(-3.5, 0, -27.4), -.7, false], ["wheelchair", Vector3(-1.2, 0, -38.3), 2.2, true], ["chair", Vector3(-4.2, 0, -34.2), .9, true], ["bin", Vector3(-4.0, 0, -31.9), 0., false], ["gurney", Vector3(-1.15, 0, -35.3), .15, false], ["bin", Vector3(1.75, 0, -23.75), 0., true], ["oxygen", Vector3(-7.15, 0, -31.0), 0., false],
	["stool", Vector3(5.75, 0, -35.9), 0., false], ["bucket", Vector3(6.1, 0, -34.1), 0., true], ["iv", Vector3(7.9, 0, -36.3), .2, false], ["oxygen", Vector3(9.9, 0, -38.5), 0., false], ["oxygen", Vector3(9.55, 0, -38.6), 0., false], ["bin", Vector3(3.2, 0, -31.5), 0., false], ["stool", Vector3(8.3, 0, -33.2), 1., true],
	["chair", Vector3(-3.3, 0, -52.2), .4, true], ["bucket", Vector3(-1.6, 0, -43.2), 0., true],
	["drum", Vector3(2.9, 0, -58.4), 0., false], ["drum", Vector3(3.6, 0, -58.8), 0., false], ["drum", Vector3(3.2, 0, -57.8), 0., false], ["drum", Vector3(-8.8, 0, -59.6), 0., false], ["drum", Vector3(-.3, 0, -62.9), .8, true], ["oxygen", Vector3(4.15, 0, -62.5), 0., false], ["bucket", Vector3(-7.9, 0, -64.2), 0., false], ["chair", Vector3(-7.4, 0, -65.6), 2.4, false]]

var doors := {}
var lamps: Array[Dictionary] = []
var props: Array[Prop] = []
var panes: Array[Glass] = []
var power := false
var thrown := false ## the big handle is down
var lever: Node3D
var lift := 0.  ## 0 shut, 1 open
var lift_to := 0.
var lift_block: StaticBody3D
var curtain: ShaderMaterial
var water: ShaderMaterial
var screens: Array[ShaderMaterial] = []
var nodes := {} # named groups inside the rooms
var _hops := {}
var _rings: Array[Vector4] = []
var _ri := 0
var _clouds: Array[Vector4] = []
var _shots: Array[Vector4] = []
var _si := 0
var _arc := 3.
var _drip := 2.
static var _props: Node3D
static var _pm := {}


static func surf(mesh_name: String) -> String:
	var m := mesh_name.get_slice("_", mesh_name.get_slice_count("_") - 1)
	match m:
		"steel", "paint", "duct", "genset", "switch", "drum", "rust", "brass", "gun", "red", "green", "yellow", "jacket": return "metal"
		"wood", "door", "crate", "bark", "cork": return "wood"
		"cloth", "linen", "mattress", "scrub", "vinyl", "curtain", "paper", "folder", "folderblue", "leaf": return "cloth"
		"tile", "wall", "wallt", "floor", "terracotta": return "tile"
		"tube", "bulb", "bulk", "bottle", "glass", "xray", "tv", "ecg", "screenoff", "exit": return "glass"
		"polymer", "paintw", "rubber", "grip", "black", "signblue": return "plastic"
	return "stone"


## one named thing out of props.glb
static func prop_mesh(k: String) -> Node3D:
	if _props == null:
		_props = load("res://assets/mesh/props.glb").instantiate()
		Lib.dress(_props)
	var n: Node3D = _props.find_child(k, true, false).duplicate()
	n.transform = Transform3D()
	return n


func _ready() -> void:
	for a: String in ROOMS:
		_hops[a] = {a: 0}
		var q := [a]
		while not q.is_empty():
			var c: String = q.pop_front()
			for l: Array in LINKS:
				for i in 2:
					if l[i] == c and not _hops[a].has(l[1 - i]):
						_hops[a][l[1 - i]] = _hops[a][c] + 1
						q.append(l[1 - i])
	curtain = Lib.mat("curtain"); screens = [Lib.mat("tv"), Lib.mat("ecg")]
	for i in 16: _rings.append(Vector4(0, 0, 99, 0))
	for i in 12: _clouds.append(Vector4(0, 0, .01, 0))
	for i in 4: _shots.append(Vector4(0, 0, 0, 99))
	for n in ["room", "hall", "ward", "theatre", "link", "plant", "curtains"]: _add(n)
	_walk()
	for d: Array in DOORS:
		var s := SwingDoor.new()
		add_child(s)
		s.setup(d[1], d[2], d[3], d[0] == "d6" or d[0] == "d1")
		doors[d[0]] = s
	for p: Array in LOOSE:
		var r := Prop.new()
		add_child(r)
		r.setup(p[0], p[1], p[2], p[3])
		props.append(r)
	_wet()
	_lamps()
	_signs()


func _add(n: String) -> void:
	var root: Node3D = load("res://assets/mesh/%s.glb" % n).instantiate()
	add_child(root)
	for m in Lib.dress(root):
		var g := String(m.get_parent().name)
		var mt := String(m.name).get_slice("_", String(m.name).get_slice_count("_") - 1)
		m.layers = 1
		if not nodes.has(g): nodes[g] = m.get_parent()
		if mt in ["glow", "glowr", "bulb", "bulk", "xray", "tube", "glass", "exit", "fire", "tv", "ecg", "sky", "curtain"]:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		elif n != "room" and g != "shell":
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if mt == "sky":
			continue
		if n == "curtains":
			m.extra_cull_margin = 1.
		var body := StaticBody3D.new() if not g in ["liftL", "liftR", "lever", "fan"] else AnimatableBody3D.new()
		body.collision_layer = 1; body.collision_mask = 0
		body.set_meta("surf", "ext" if g == "ext" else surf(String(m.name)))
		if n == "curtains": body.set_meta("soft", true)
		var c := CollisionShape3D.new()
		c.shape = m.mesh.create_trimesh_shape()
		body.add_child(c)
		m.add_child(body)
	var meta := "res://assets/mesh/%s_meta.json" % n
	if FileAccess.file_exists(meta):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(meta))
		for p: Array in d.panes:
			var z := Vector3(p[3], p[4], p[5]); var y := Vector3(p[6], p[7], p[8])
			var s := Glass.new()
			add_child(s)
			s.setup(Transform3D(Basis(y.cross(z), y, z), Vector3(p[0], p[1], p[2])), p[9], p[10], p[11])
			panes.append(s)
		for t: Array in d.tubes:
			_tube(t[0], Vector3(t[1], t[2], t[3]), Vector3(t[4], t[5], t[6]))


func _walk() -> void: # plain boxes for walking, ragdolls and the navigation mesh
	var walk := StaticBody3D.new()
	walk.collision_layer = 2; walk.collision_mask = 0
	var pm := PhysicsMaterial.new(); pm.friction = 1.0
	walk.physics_material_override = pm
	add_child(walk)
	var geo := NavigationMeshSourceGeometryData3D.new()
	var occ := PackedVector3Array(); var oi := PackedInt32Array()
	for n in ["room", "hall", "ward", "theatre", "link", "plant"]:
		for s: Array in JSON.parse_string(FileAccess.get_file_as_string("res://assets/mesh/%s_solids.json" % n)):
			var lo := Vector3(s[0], s[1], s[2]); var hi := Vector3(s[3], s[4], s[5]); var sz := hi - lo
			var c := CollisionShape3D.new()
			var b := BoxShape3D.new(); b.size = sz
			c.shape = b; c.position = (lo + hi) * .5
			walk.add_child(c)
			var bm := BoxMesh.new(); bm.size = sz
			geo.add_faces(bm.get_faces(), Transform3D(Basis(), (lo + hi) * .5))
			if hi.y > 2.2 and maxf(sz.x, sz.z) > .8 and minf(sz.x, sz.z) > .1: # walls hide what is behind them
				var o := occ.size()
				for i in 8: occ.append(Vector3(hi.x - .02 if i & 1 else lo.x + .02, hi.y if i & 2 else lo.y, hi.z - .02 if i & 4 else lo.z + .02))
				for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
					oi.append_array([o + f[0], o + f[1], o + f[2], o + f[0], o + f[2], o + f[3]])
	var occluder := OccluderInstance3D.new()
	var ao := ArrayOccluder3D.new(); ao.set_arrays(occ, oi)
	occluder.occluder = ao
	add_child(occluder)
	lift_block = StaticBody3D.new()
	lift_block.collision_layer = 2; lift_block.collision_mask = 0
	var lc := CollisionShape3D.new(); var lb := BoxShape3D.new(); lb.size = Vector3(.2, 2.3, 1.6); lc.shape = lb; lc.position = Vector3(-7.12, 1.15, -17)
	lift_block.add_child(lc)
	add_child(lift_block)
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, .1)
	NavigationServer3D.map_set_cell_height(map, .1)
	var nav := NavigationMesh.new()
	nav.cell_size = .1; nav.cell_height = .1; nav.agent_radius = .3; nav.agent_height = 1.6; nav.agent_max_climb = .1
	NavigationServer3D.bake_from_source_geometry_data(nav, geo)
	var reg := NavigationRegion3D.new()
	reg.navigation_mesh = nav
	add_child(reg)


func _wet() -> void:
	water = Lib.shader_mat("water", {noise = Lib.tex("flesh")})
	for r: Array in [[-2.5, -47.15, 2.8, 11.7], [-4.75, -47.3, 1.7, 2.6]]:
		var m := MeshInstance3D.new()
		var p := PlaneMesh.new(); p.size = Vector2(r[2], r[3])
		m.mesh = p; m.material_override = water; m.position = Vector3(r[0], .048, r[1]); m.layers = 2
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(m)


# ------------------------------------------------------------------ rooms
static func room_at(p: Vector3) -> String:
	for r: String in ROOMS:
		var a: Array = ROOMS[r]
		if p.x >= a[0] and p.z >= a[1] and p.x < a[2] and p.z < a[3]:
			return r
	return ""


func hops(a: String, b: String) -> int:
	return _hops[a].get(b, 9) if _hops.has(a) and _hops.has(b) else (0 if a == b else 2)


## somewhere to come from: one or two rooms away, never in sight
const DENS := [Vector3(3.4, 0, 2.6), Vector3(-3.6, 0, -2.4), Vector3(0, 0, -8.6), Vector3(5.6, 0, -14.4), Vector3(-5.4, 0, -21.9), Vector3(.6, 0, -24.4), Vector3(-5.6, 0, -39.9), Vector3(1.6, 0, -34.2), Vector3(8.9, 0, -37.6), Vector3(-2.6, 0, -45.), Vector3(-4.9, 0, -47.3), Vector3(3.2, 0, -65.2), Vector3(-8.6, 0, -55.2)]


func away_from(p: Vector3) -> Vector3:
	var here := room_at(p)
	var l: Array = DENS.filter(func(q: Vector3) -> bool: return hops(here, room_at(q)) in [1, 2] and q.distance_to(p) > 6.)
	return l.pick_random() if not l.is_empty() else DENS[0]


func floor_at(p: Vector3) -> String:
	var r := room_at(p)
	return ROOMS[r][4] if r != "" else "tile"


## a ring on the water, and blood that spreads in it
func ripple(p: Vector3, strength := 1.) -> void:
	if room_at(p) != "link": return
	_rings[_ri] = Vector4(p.x, p.z, 0., strength)
	_ri = (_ri + 1) % 16


func cloud(p: Vector3, amount := 1.) -> void:
	if room_at(p) != "link": return
	var best := 0
	for i in 12:
		if _clouds[i].w < _clouds[best].w: best = i
		if Vector2(_clouds[i].x, _clouds[i].y).distance_to(Vector2(p.x, p.z)) < .35 and _clouds[i].w > .1:
			_clouds[i].w = minf(1., _clouds[i].w + amount * .3); _clouds[i].z = minf(1.8, _clouds[i].z + .1)
			return
	_clouds[best] = Vector4(p.x, p.z, .25, minf(1., amount))


func curtain_shot(p: Vector3) -> void:
	_shots[_si] = Vector4(p.x, p.y, p.z, 0.)
	_si = (_si + 1) % 4


# ------------------------------------------------------------------ lamps
func _lamp(room: String, l: Light3D, at: Vector3, e: float, c: Color, flick := 0, bulbs := "", glow := 1., mains := false) -> Dictionary:
	add_child(l)
	l.position = at
	l.light_color = c; l.light_energy = e if not mains else 0.
	l.light_specular = 0. if l.has_meta("panel") else .4 # what a panel mirrors in a wet floor is its own picture, not a round spot
	l.light_volumetric_fog_energy = .5
	l.distance_fade_enabled = l.shadow_enabled; l.distance_fade_begin = 60.; l.distance_fade_shadow = 11.; l.distance_fade_length = 2.5 # far lamps stop casting shadows
	var d := {l = l, room = room, e = e, flick = flick, glow = glow, alive = true, mains = mains, seed = lamps.size() * 7.3, k = 1., mats = [], shadow = l.shadow_enabled, at = at, small = bulbs in ["desklamp", "nurselamp", "readlamp"]}
	if bulbs != "" and nodes.has(bulbs):
		for m: MeshInstance3D in (nodes[bulbs] as Node).find_children("*", "MeshInstance3D", true, false):
			var mt := String(m.name).get_slice("_", String(m.name).get_slice_count("_") - 1)
			if mt in ["bulb", "tube", "bulk", "xray", "exit", "fire", "glowr"]:
				var b: StandardMaterial3D = Lib.mat(mt).duplicate()
				b.emission_enabled = true; b.emission = c if mt == "tube" else b.emission
				m.set_surface_override_material(0, b)
				d.mats.append([b, 2.6 if mt == "tube" else b.emission_energy_multiplier])
				for body in m.find_children("*", "CollisionObject3D", true, false): body.set_meta("lamp", lamps.size())
		# the glass of a lamp can only be hit where it is
	lamps.append(d)
	return d


func _omni(r: float, shadow := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.omni_range = r; l.shadow_enabled = shadow; l.shadow_bias = .04
	return l


func _spot(dir: Vector3, angle: float, r: float, size := .12) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.basis = Basis.looking_at(dir.normalized(), Vector3.RIGHT if absf(dir.normalized().y) > .9 else Vector3.UP)
	l.spot_angle = angle; l.spot_range = r; l.shadow_enabled = true; l.light_size = size; l.shadow_bias = .03; l.spot_angle_attenuation = .55
	return l


## light out of a flat panel. Real panel lights cost ten times as much as a wide soft spot, and there are thirty of them
func _panel(dir: Vector3, size: Vector2, r: float, shadow := false) -> Light3D:
	var l := _spot(dir, 84., r, minf(size.x, size.y) * .5)
	l.spot_angle_attenuation = .35; l.shadow_enabled = shadow; l.set_meta("panel", true)
	return l


func _tube(g: String, at: Vector3, _along: Vector3) -> void: # a ceiling fitting: dead until the power is back
	var l := _panel(Vector3.DOWN, Vector2(1.2, .30), 7.5, true)
	_lamp(room_at(at), l, at + Vector3.DOWN * .02, 3.8, Color(.93, .97, 1.), 8, g, 1., true)


func _lamps() -> void:
	var warm := Color(1, .80, .52)
	var a := _lamp("mortuary", _spot(Vector3(.12, -1, .02), 48., 5.2, .16), Vector3(1.774, 2.221, .454), 4.4, Color(1, .90, .72), 1, "lampA")
	var b := _lamp("mortuary", _spot(Vector3(-.1, -1, -.48), 44., 5.0, .16), Vector3(-1.568, 2.24, .264), 1.2, Color(.92, .96, 1), 2, "lampB")
	for d: Dictionary in [a, b]:
		d.l.light_specular = .03; d.l.light_volumetric_fog_energy = .22; d.l.light_indirect_energy = 1.5
	var x := _lamp("mortuary", _omni(4.2), Vector3(4.62, 1.75, -1.2), .55, Color(.62, .84, 1)) # x-ray viewer glow
	x.l.light_specular = 0.
	_lamp("corridor", _omni(9.), Vector3(0, 2.75, -10.6), 1.7, Color(.70, .92, .84), 3).l.light_volumetric_fog_energy = 1.2
	# hall
	_lamp("hall", _spot(Vector3(.25, -1, .05), 66., 3.6), Vector3(4.60, 1.20, -18.1), 2.6, warm, 0, "desklamp", 1.)
	_lamp("hall", _omni(3.2), Vector3(4.66, 1.13, -18.1), .30, warm)
	_lamp("hall", _panel(Vector3(0, -.35, 1), Vector2(.56, .20), 7.), Vector3(1.7, 2.55, -22.92), 3.2, Color(.10, 1, .42), 0, "exit")
	_lamp("hall", _panel(Vector3(1, -.16, 0), Vector2(.92, .53), 9., true), Vector3(-6.66, 2.20, -14.5), 2.3, Color(.62, .78, 1), 5)
	_lamp("hall", _panel(Vector3.RIGHT, Vector2(.60, 1.1), 7., true), Vector3(-6.20, 1.1, -21.5), 1.35, Color(.80, .95, 1), 4, "vend")
	_lamp("hall", _omni(1.6, false), Vector3(-6.85, 1.2, -18.0), .12, Color(1, .08, .03), 0, "liftcall")
	# ward: the moon in the light well, a reading lamp behind a curtain, the nurses' lamp
	for z: float in [-28.6, -35.0]:
		var m := _lamp("ward", _spot(Vector3(4.9, -5.1, .5), 27., 17., .05), Vector3(-12.4, 7.2, z - .4), 13., Color(.50, .68, 1))
		m.l.light_volumetric_fog_energy = .75; m.l.spot_attenuation = .35; m.l.light_indirect_energy = 1.4
	_lamp("ward", _omni(5.5), Vector3(-6.95, 1.74, -35.3), 1.5, warm, 1, "readlamp").l.light_volumetric_fog_energy = .8
	_lamp("ward", _omni(4.6), Vector3(-1.86, .99, -31.66), .95, Color(.95, .92, .60), 0, "nurselamp")
	_lamp("ward", _panel(Vector3(0, 0, 1), Vector2(.4, .24), 2.6), Vector3(-3.05, 1.02, -31.58), 1.0, Color(.25, 1, .45))
	# theatre
	var o := _lamp("theatre", _spot(Vector3(.05, -1, .02), 52., 5.4, .22), Vector3(6.561, 2.08, -34.996), 7.8, Color(.93, .97, 1), 1, "lampC")
	o.l.light_volumetric_fog_energy = .7; o.l.light_indirect_energy = 1.4; o.l.light_specular = .03
	_lamp("theatre", _spot(Vector3(-.45, -1, -.35), 40., 5.), Vector3(8.164, 1.909, -34.267), .8, Color(.93, .97, 1), 2, "lampD").l.light_specular = .03
	_lamp("theatre", _panel(Vector3(0, 0, 1), Vector2(1.26, .54), 4.5), Vector3(7.4, 1.75, -38.86), 1.5, Color(.62, .84, 1), 0, "xray2")
	# link: red bulkheads, and a live cable
	for i in 3: _lamp("link", _omni(5.2, i != 1), [Vector3(-3.70, 1.95, -43.4), Vector3(-3.70, 1.95, -50.0), Vector3(-1.30, 1.95, -46.6)][i], 1.5, Color(1, .16, .05), 6, "bulk%d" % i).l.light_volumetric_fog_energy = 1.4
	var s := _lamp("link", _omni(9.), Vector3(-2.64, 1.24, -48.76), 0., Color(.62, .80, 1), 7)
	s.l.light_volumetric_fog_energy = 1.6
	# plant room
	_lamp("plant", _spot(Vector3(0, -1, 0), 64., 6.4), Vector3(-2.5, 3.62, -64.6), 5.5, Color(1, .62, .24), 1, "bay_25_646")
	_lamp("plant", _spot(Vector3(0, -1, 0), 62., 6.4), Vector3(-2.5, 3.62, -55.2), 3.0, Color(1, .62, .24), 3, "bay_25_552")
	for i in 2: _lamp("plant", _omni(3.6, false), Vector3(-4.9, 1.52, [-57.6, -61.6][i]), .75, Color(1, .36, .08), 4, "eye%d" % i)
	var f := _lamp("plant", _spot(Vector3(-5.6, -2.4, 0), 24., 14., .04), Vector3(8.6, 4.75, -60.5), 15., Color(1, .74, .46)) # street light through the fan
	f.l.light_volumetric_fog_energy = .55; f.l.spot_attenuation = .3
	for q: Array in [["bay_25_552", Vector3(-2.5, 3.62, -55.2)], ["bay_25_600", Vector3(-2.5, 3.62, -60.0)], ["bay_26_602", Vector3(2.6, 3.62, -60.2)], ["bay_25_646", Vector3(-2.5, 3.62, -64.6)]]:
		_lamp("plant", _spot(Vector3.DOWN, 72., 8.), q[1], 9., Color(1, .93, .82), 8, q[0], 1., true)
	_lamp("lift", _panel(Vector3.DOWN, Vector2(1.1, .9), 4.5, true), Vector3(-8.3, 2.37, -17), 1.9, Color(1, .97, .90), 8, "carlight", 1., true)
	# the two old rooms have fittings without their own glass
	for p: Array in [[Vector3(-1.6, 3.08, -2.4), Vector3.RIGHT], [Vector3(2.4, 3.08, -2.4), Vector3.RIGHT], [Vector3(2.6, 3.08, 3.0), Vector3.RIGHT], [Vector3(0, 3.08, -6.6), Vector3.BACK], [Vector3(0, 3.08, -11.), Vector3.BACK]]:
		_tube("", p[0], p[1])


func _label(text: String, at: Vector3, ry: float, high: float, col := Color(.86, .88, .86), hand := false, glow := false) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font_size = 96; l.pixel_size = high / 96.; l.outline_size = 0
	l.font = Game.ui.hand if hand else Game.ui.font
	l.modulate = col; l.shaded = not glow; l.double_sided = false; l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.position = at; l.rotation.y = ry; l.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(l)
	return l


func _plate(at: Vector3, ry: float, size: Vector2, c: Color, rough := .5) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = Vector3(size.x, size.y, .008)
	m.mesh = b; m.material_override = Lib.flat(c, rough); m.position = at; m.rotation.y = ry; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(m)


func _signs() -> void:
	var W := Color(.86, .88, .86)
	_label("◄  LIFTS       WARD 3  ▲       RECEPTION  ►", Vector3(-1., 2.68, -18.178), 0., .095, W)
	_label("◄  RECEPTION       MORTUARY  ▲       LIFTS  ►", Vector3(-1., 2.68, -18.222), PI, .095, W)
	_label("EXIT", Vector3(1.7, 2.545, -22.925), 0., .17, Color(.0, .05, .02), false, true)
	for a: Array in [["WARD 3", Vector3(-2.5, 2.56, -22.985), 0.], ["MAIN HALL", Vector3(0, 2.56, -12.985), 0.], ["MORTUARY", Vector3(0, 2.56, -4.315), PI], ["SERVICE TUNNEL\nNO PATIENTS", Vector3(-2.5, 2.60, -40.985), 0.], ["OPERATING THEATRE", Vector3(2.485, 2.60, -34.), -PI / 2], ["PLANT ROOM\nKEEP LOCKED", Vector3(-2.5, 2.52, -52.985), 0.]]:
		_plate(a[1] - Basis(Vector3.UP, a[2]).z * .006, a[2], Vector2(1.0 if a[0].length() < 12 else 1.25, .22), Color(.012, .055, .135), .35)
		_label(a[0], a[1], a[2], .085 if not "\n" in a[0] else .062, W)
	# the same advice in every room. Nobody reads posters
	for a: Array in [[Vector3(-1.592, 1.55, -10.4), PI / 2], [Vector3(-6.992, 1.62, -15.95), PI / 2], [Vector3(-4.35, 1.6, -23.315), PI], [Vector3(2.492, 1.62, -36.0), -PI / 2], [Vector3(-3.892, 1.45, -42.2), PI / 2]]:
		var p: Vector3 = a[0]; var b := Basis(Vector3.UP, a[1])
		_plate(p, a[1], Vector2(.42, .60), Color(.62, .60, .50), .8)
		_plate(p + b.z * .002 + Vector3.UP * .22, a[1], Vector2(.42, .16), Color(.45, .10, .015), .7)
		_label("MAJOR INCIDENT", p + b.z * .009 + Vector3.UP * .22, a[1], .046, Color(.9, .88, .8))
		_label("Seeing things that\ncannot be real?", p + b.z * .009 + Vector3.UP * .075, a[1], .034, Color(.05, .05, .05))
		_label("SIT DOWN\nHANDS EMPTY\nWAIT FOR US", p + b.z * .009 - Vector3.UP * .10, a[1], .054, Color(.05, .05, .05))
	for i in 10: _label(str(i + 1), Vector3(-7.44 if i < 5 else 2.44, 1.98, [-25.4, -28.6, -31.8, -35., -38.2, -25.2, -28.2, -31.2, -37., -39.7][i]), PI / 2 if i < 5 else -PI / 2, .16, Color(.02, .05, .10))
	_label("Swabs   10 / 10\nNeedles   4 / 3 !\nBlood   2 l\n\n02:40  he is awake.\nHE IS AWAKE", Vector3(10.268, 1.62, -33.2), -PI / 2, .075, Color(.03, .06, .28), true)


## a bullet found the bulb
func smash(i: int, at: Vector3, dir: Vector3) -> void:
	var d := lamps[i]
	if not d.alive: return
	for e: Dictionary in lamps: # everything fed by the same bulb
		if e == d or (e.at as Vector3).distance_to(d.at) < .3 and e.room == d.room:
			e.alive = false
			for m: Array in e.mats: m[0].emission_energy_multiplier = 0.
	Game.fx.sparks(at, -dir, 1.)
	Game.fx.shards(Transform3D(Basis(), at), .12, .06, Vector3.DOWN, 12)
	Game.play("lamp_pop", at, 0., randf_range(.92, 1.1))


## the shade of a small lamp is thin: what hits it hits the bulb
func near_lamp(at: Vector3, dir: Vector3) -> void:
	for i in lamps.size():
		if lamps[i].small and lamps[i].alive and at.distance_to(lamps[i].at) < .15: smash(i, at, dir); return


var spent: Array[Vector3] = [] # extinguishers that are empty


## a fire extinguisher is hit: a few seconds of blinding powder
func burst(at: Vector3, normal: Vector3) -> void:
	if spent.any(func(p: Vector3) -> bool: return p.distance_to(at) < .8): return
	spent.append(at)
	var p := Game.fx.cloud_from(at, normal, Color(.50, .50, .49, .09), 44, 2.6, 4.2, 1.5, .10)
	Game.play("hiss", at, 2.)
	var t := 0.
	while t < 5.:
		t += .25
		await get_tree().create_timer(.25, false).timeout
		for m in Game.monsters:
			if not m.dead and m.P[Monster.HD].distance_to(at + normal * 1.1) < 1.6: m.stun = maxf(m.stun, .8)
	p.emitting = false
	await get_tree().create_timer(3., false).timeout
	p.queue_free()


func power_on() -> void:
	power = true; thrown = true
	for d in lamps:
		d.l.distance_fade_shadow = 4.4 if d.mains else 3.2 # forty lamps at once: only the near ones cast shadows
		if d.mains: d.t0 = Game.now + randf_range(.2, 1.6)


static func _n(t: float) -> float: # cheap smooth noise 0..1
	var i := floorf(t); var f := t - i
	f = f * f * (3. - 2. * f)
	return lerpf(fposmod(sin(i * 127.1) * 43758.5, 1.), fposmod(sin((i + 1.) * 127.1) * 43758.5, 1.), f)


func _flick(d: Dictionary) -> float:
	var t := Game.now + float(d.seed)
	match d.flick:
		1: return .84 + .10 * sin(t * 1.3) * sin(t * .7) - (.62 if sin(t * 43.) * sin(t * 3.1) > .82 else 0.)
		2: return 1. if sin(t * 29.) * sin(t * 5.3) + sin(t * 1.9) * .5 > .1 else .08
		3: return 1. if sin(t * 23.) + sin(t * 2.3) * 1.6 > -1.7 else .15 # a dying tube; pale, so blood stands out against it
		4: return .90 + .10 * _n(t * 9.) - (.55 if _n(t * .7) > .86 and _n(t * 31.) > .45 else 0.)
		5: return .45 + .9 * _n(t * 11.) * _n(t * 3.7 + 4.)
		6: return .16 + .84 * pow(maxf(0., sin(t * 2.1)), 2.) if not power else 1.
		8:
			if not power: return 0.
			var k: float = Game.now - float(d.get("t0", 0.))
			return 0. if k < 0. else (1. if k > .9 else (1. if _n(k * 19. + float(d.seed)) > .55 else .05))
	return 1.


func lights(dt: float) -> void:
	var here := room_at(Game.player.cam.global_position)
	if here == "": here = "corridor"
	for d in lamps:
		var h := hops(here, d.room)
		var l: Light3D = d.l
		if h > 2 or not d.alive or d.mains and not power:
			l.visible = false
			if d.mains and not power and d.k != 0.:
				d.k = 0.
				for m: Array in d.mats: m[0].emission_energy_multiplier = 0.
			continue
		if power and d.flick == 6 and not d.has("white"): # the emergency lamps go over to the mains
			d.white = true; d.e = 3.4; l.light_color = Color(1, .86, .68)
			for m: Array in d.mats: m[0].emission = Color(1, .86, .68)
		var k: float = d.k if d.flick == 7 else _flick(d)
		d.k = k
		l.visible = k > .01 and float(d.e) > .01 and (not power or (h == 0 if not d.mains else h == 0 or Game.player.cam.global_position.distance_to(d.at) < 9.))
		l.light_energy = float(d.e) * k * (1. if not power or d.mains else .6)
		l.shadow_enabled = d.shadow and h <= 1 and not (power and l is OmniLight3D)
		for m: Array in d.mats: m[0].emission_energy_multiplier = float(m[1]) * float(d.glow) * k
	# the live cable in the water
	if hops(here, "link") <= 1 and not power:
		_arc -= dt
		var s: Dictionary = lamps.filter(func(q: Dictionary) -> bool: return q.flick == 7)[0]
		if _arc < 0.:
			if _arc < -randf_range(.15, .5):
				_arc = randf_range(1.5, 7.); s.e = 0.
			elif randf() < dt * 22.:
				s.e = randf_range(4., 16.)
				Game.fx.sparks(Vector3(-2.64, 1.25, -48.76), Vector3(randfn(0, .5), -.6, randfn(0, .5)), randf_range(.4, 1.))
				if randf() < .5: Game.play("zap%d" % (randi() % 3), Vector3(-2.64, 1.25, -48.76), -3., randf_range(.85, 1.2))
				ripple(Vector3(-2.64 + randfn(0, .2), 0, -48.76 + randfn(0, .2)), .5)
			else: s.e = move_toward(s.e, 0., dt * 90.)
		else: s.e = 0.
		_drip -= dt
		if _drip < 0.:
			_drip = randf_range(.25, 1.4)
			var p := Vector3(randf_range(-3.6, -1.4), 0, randf_range(-52, -42))
			ripple(p, .35); Game.play("drip%d" % (randi() % 4), p, -14., randf_range(1.2, 1.7))


func _process(dt: float) -> void:
	lights(dt)
	var t := Game.now
	for i in 16: _rings[i].z += dt
	for i in 12:
		if _clouds[i].w > .01: _clouds[i].z = minf(1.7, _clouds[i].z + dt * .07)
	for i in 4: _shots[i].w += dt
	water.set_shader_parameter("ring", _rings); water.set_shader_parameter("blood", _clouds); water.set_shader_parameter("t", t)
	var push: Array[Vector4] = []
	if Game.player.control: push.append(Vector4(Game.player.global_position.x, 1., Game.player.global_position.z, .46))
	for m: Monster in Game.monsters:
		if push.size() < 6 and not m.dead and m.global_position.distance_to(Game.player.global_position) < 14.: push.append(Vector4(m.global_position.x, 1., m.global_position.z, .44))
	while push.size() < 6: push.append(Vector4(0, 0, 0, 0))
	curtain.set_shader_parameter("push", push); curtain.set_shader_parameter("shot", _shots); curtain.set_shader_parameter("t", t)
	for s in screens: s.set_shader_parameter("t", t)
	if nodes.has("fan"): (nodes.fan as Node3D).rotation.x = t * (.55 if not power else 7.)
	if lever: lever.rotation.x = lerpf(lever.rotation.x, 0. if not thrown else -1.6, 1. - exp(-9. * dt))
	if lift != lift_to:
		lift = move_toward(lift, lift_to, dt / 1.9)
		var k := lift * lift * (3. - 2. * lift)
		(nodes.liftR as Node3D).position.z = -17. - k * .72
		(nodes.liftL as Node3D).position.z = -17. + k * .72
		if lift > .8 and lift_block:
			lift_block.queue_free(); lift_block = null
