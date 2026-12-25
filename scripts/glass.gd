class_name Glass
extends StaticBody3D
## A pane that takes a bullet hole, cracks, and finally drops out of its frame in pieces.

var w := 1.
var h := 1.
var broken := false
var kind := "glass"
var _hits := 0
var _mesh: MeshInstance3D
var _marks: Array[Node3D] = []
var _mat: Material


static func material(k: String) -> StandardMaterial3D:
	var m := Lib.flat(Color(.42, .55, .53, .10) if k == "glass" else Color(.20, .23, .22, .52), .04 if k == "glass" else .16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic_specular = .8; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static var _shared := {}


## at: centre, x right, y up, z out of the pane
func setup(at: Transform3D, wide: float, high: float, k: String) -> void:
	transform = at
	w = wide; h = high; kind = k
	collision_layer = 16; collision_mask = 0
	set_meta("glass", self)
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new(); b.size = Vector3(w, h, .008)
	c.shape = b
	add_child(c)
	if not _shared.has(k): _shared[k] = material(k)
	_mat = _shared[k]
	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(w, h, .004)
	_mesh.mesh = bm; _mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_mesh)


func hit(at: Vector3, dir: Vector3, power := 1.) -> void:
	if broken:
		return
	_hits += 1
	var l := to_local(at)
	if power > 1.5 or _hits >= 3 or w * h < .12 and _hits >= 2:
		shatter(l, dir, power)
		return
	var q := MeshInstance3D.new() # one crack flower
	var qm := QuadMesh.new(); var s := minf(.44, maxf(w, h) * 1.1)
	qm.size = Vector2(s, s)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = Lib.tex("crack%d_a" % (randi() % 2)); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = .3
	m.albedo_color = Color(.8, .9, .9)
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(l.x, l.y, .004)
	q.rotation.z = randf() * TAU
	add_child(q)
	_marks.append(q)
	Game.fx.shards(Transform3D(global_basis, at), .05, .05, dir, 7)
	Game.play("glass_hit", at, -3., randf_range(.95, 1.15))


func shatter(l: Vector3, dir: Vector3, power := 1.) -> void:
	broken = true
	collision_layer = 0
	for m in _marks: m.queue_free()
	_marks.clear()
	Game.fx.shards(global_transform, w, h, dir * (.6 + power * .5), int(clampf(w * h * 170., 16, 110)))
	Game.play("glass_break%d" % (randi() % 2), global_position, 1., randf_range(.92, 1.08))
	Game.noise(global_position, 9.)
	# jagged teeth stay in the frame
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim: Array[Vector2] = []
	var n := maxi(5, int(w / .055)); var k := maxi(5, int(h / .055))
	for i in n: rim.append(Vector2(-w / 2 + w * i / n, -h / 2))
	for i in k: rim.append(Vector2(w / 2, -h / 2 + h * i / k))
	for i in n: rim.append(Vector2(w / 2 - w * i / n, h / 2))
	for i in k: rim.append(Vector2(-w / 2, h / 2 - h * i / k))
	var i := 0
	while i < rim.size():
		var step := randi_range(1, 3)
		if randf() < .72:
			var a := rim[i]
			var b := rim[(i + step) % rim.size()]
			if (a - b).length() < .4:
				var mid := (a + b) * .5
				var tip := mid.lerp(Vector2(l.x, l.y), 0.) + (Vector2(l.x, l.y) - mid).limit_length(1.).normalized() * randf_range(.012, .085) + Vector2(randfn(0, .01), randfn(0, .01))
				for v in [a, b, tip]:
					st.set_normal(Vector3.BACK)
					st.add_vertex(Vector3(v.x, v.y, 0))
		i += step
	_mesh.mesh = st.commit()
