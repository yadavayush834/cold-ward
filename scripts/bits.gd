class_name Bits
extends MultiMeshInstance3D
## Hundreds of small flat pieces, glass or rubble: thrown, bounce once, then lie where they land.

var cap := 400
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _b: Array[Basis] = []
var _w := PackedVector3Array()
var _s := PackedVector3Array()
var _st := PackedInt32Array() # 0 unused, 1 flying, 2 lying
var _i := 0
var _fly := 0


func setup(n: int, mesh: Mesh, mat: Material, coloured := false) -> void:
	cap = n
	mesh.surface_set_material(0, mat)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = coloured
	multimesh.mesh = mesh
	multimesh.instance_count = n
	custom_aabb = AABB(Vector3(-14, -1, -70), Vector3(28, 6, 78))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	layers = 2
	_p.resize(n); _v.resize(n); _w.resize(n); _s.resize(n); _st.resize(n); _b.resize(n)
	for i in n: multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func throw(at: Vector3, v: Vector3, size: Vector3, col := Color.WHITE) -> void:
	var i := _i
	_i = (_i + 1) % cap
	if _st[i] != 1: _fly += 1
	_p[i] = at; _v[i] = v; _s[i] = size; _st[i] = 1
	_b[i] = Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
	_w[i] = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 9.
	if multimesh.use_colors: multimesh.set_instance_color(i, col)


func near(p: Vector3, r: float) -> bool:
	for i in cap:
		if _st[i] == 2 and absf(_p[i].x - p.x) < r and absf(_p[i].z - p.z) < r: return true
	return false


func clear() -> void:
	for i in cap:
		_st[i] = 0
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_fly = 0; _i = 0


func _process(dt: float) -> void:
	if _fly == 0: return
	dt = minf(dt, .04)
	for i in cap:
		if _st[i] != 1: continue
		_v[i].y -= 9.8 * dt
		_v[i] *= 1. - .5 * dt
		_p[i] += _v[i] * dt
		var w := _w[i].length()
		if w > .01: _b[i] = Basis(_w[i] / w, w * dt) * _b[i]
		if _p[i].y < .004:
			_p[i].y = .003 + randf() * .003
			if _v[i].y < -1.3:
				_v[i] = Vector3(_v[i].x * .5 + randfn(0, .2), -_v[i].y * .22, _v[i].z * .5 + randfn(0, .2)); _w[i] *= .6
			else:
				_st[i] = 2; _fly -= 1
				_b[i] = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI / 2 + randfn(0, .05))
		multimesh.set_instance_transform(i, Transform3D(_b[i] * Basis.from_scale(_s[i]), _p[i]))
