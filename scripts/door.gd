class_name SwingDoor
extends Node3D
## A pair of swing doors. Each leaf is a sprung hinge that gives way to whoever leans on it and flaps back behind them.

const W := .868
var locked := false
var heavy := false
var ang := [0., 0.] # right leaf, left leaf
var vel := [0., 0.]
var leaf: Array[Node3D] = []
var opened := false # has anybody been through
var block: StaticBody3D
var _solid: Array[AnimatableBody3D] = []
var _busy := 0.
var _creak := 0.
var _rattle := 0.


func setup(model: String, at: Vector3, ry: float, lock := false) -> void:
	heavy = model == "door2"
	locked = lock
	position = at
	rotation.y = ry
	var g: Node3D = load("res://assets/mesh/%s.glb" % model).instantiate()
	add_child(g)
	for m in Lib.dress(g):
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		body.collision_layer = 1; body.collision_mask = 0
		body.set_meta("surf", Level.surf(String(m.name)))
		body.set_meta("door", self)
		var c := CollisionShape3D.new()
		c.shape = m.mesh.create_trimesh_shape()
		body.add_child(c)
		m.add_child(body)
	for i in 2:
		var l: Node3D = g.find_child("leafR" if i == 0 else "leafL", true, false)
		leaf.append(l)
		var s := -1. if i == 0 else 1.
		# the glass
		var p := Glass.new()
		l.add_child(p)
		p.setup(Transform3D(Basis(), Vector3(s * .46, 1.56, 0)), .33, .57, "glass")
		# what a falling body leans on
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.collision_layer = 64; b.collision_mask = 0
		var c := CollisionShape3D.new()
		var q := BoxShape3D.new(); q.size = Vector3(W, 2.2, .05)
		c.shape = q; c.position = Vector3(s * W * .5, 1.13, 0)
		b.add_child(c)
		l.add_child(b)
		_solid.append(b)
	if locked:
		block = StaticBody3D.new()
		block.collision_layer = 2; block.collision_mask = 0
		var c := CollisionShape3D.new()
		var q := BoxShape3D.new(); q.size = Vector3(1.8, 2.3, .12)
		c.shape = q; c.position = Vector3(0, 1.15, 0)
		block.add_child(c)
		add_child(block)


func unlock() -> void:
	locked = false
	if block:
		block.queue_free()
		block = null


## thrown open from one side: way is the direction the leaves fly in the world
func slam(way: Vector3, speed := 9.) -> void:
	if locked:
		return
	var z := signf((global_basis.inverse() * way).z)
	vel[0] = z * speed; vel[1] = -z * speed
	opened = true
	_busy = 3.
	Game.play("door_slam", global_position + Vector3.UP * 1.2, 2., randf_range(.92, 1.02))


func rattle() -> void: # somebody is on the other side
	_rattle = .30
	Game.play("door_slam", global_position + Vector3.UP * 1.2, -7., randf_range(1.1, 1.25))


func openness() -> float:
	return maxf(absf(ang[0]), absf(ang[1]))


func shot(at: Vector3, dir: Vector3) -> void:
	if locked:
		return
	var l := to_local(at)
	var i := 0 if l.x > 0 else 1
	var z := (global_basis.inverse() * dir).z
	vel[i] += z * (1. if i == 0 else -1.) * .8 * absf(l.x - (.875 if i == 0 else -.875))
	_busy = maxf(_busy, 2.)


func _physics_process(dt: float) -> void:
	_rattle = maxf(0., _rattle - dt)
	if locked:
		for i in 2:
			leaf[i].rotation.y = sin(Game.now * 71. + i) * .022 * _rattle / .3
		return
	var near: Array = []
	var pp := to_local(Game.player.global_position)
	if absf(pp.z) < 2.2 and absf(pp.x) < 2.2 and Game.player.control:
		near.append([pp, .43])
	for m: Monster in Game.monsters:
		if m.global_position.distance_squared_to(global_position) > 12.: continue
		if m.dead:
			for b: Vector3 in m.floor_points(): near.append([to_local(b), .13])
		else:
			near.append([to_local(m.global_position), .40])
			var h := to_local((m.P[Monster.WL] as Vector3)); near.append([h, .10])
			h = to_local((m.P[Monster.WR] as Vector3)); near.append([h, .10])
	if near.is_empty() and _busy <= 0. and absf(ang[0]) + absf(ang[1]) < .002 and _rattle <= 0.:
		return
	_busy = maxf(0., _busy - dt)
	var spring := 5.2 if heavy else 7.5
	for i in 2:
		var s := 1. if i == 0 else -1. # both leaves worked out as if they were the right-hand one
		var a: float = ang[i] * s
		var v: float = vel[i] * s
		v += (-spring * a - (1.25 if absf(a) > .3 else 2.1) * v) * dt
		var was := a
		a += v * dt
		for n: Array in near:
			var q: Vector3 = n[0]
			if q.y > 2.2: continue
			var x: float = .875 - q.x * s # distance in from the hinge
			var z: float = q.z
			var d := Vector2(x, z).length()
			var r: float = n[1]
			if x < -.05 or d > W + r: continue
			if d < r * 1.02: r = d * .98
			var th := atan2(z, x)
			var gap := d * sin(th - was) # signed distance to the leaf, on the side the body is on
			if absf(gap) < r:
				var side := signf(gap) if absf(gap) > .002 else (signf(z) if absf(z) > .01 else 1.)
				var to := th - side * asin(clampf(r / d, 0., 1.))
				if (to - a) * -side > 0.:
					if absf(to - a) > .004: _busy = 1.5
					v = clampf((to - was) / dt, -7., 7.)
					a = to
		if absf(a) > 1.62:
			a = signf(a) * 1.62; v *= -.25
		if absf(a) > .25 and not opened:
			opened = true
		_creak -= dt
		if absf(v) > 1.1 and _creak < 0. and i == 0:
			_creak = randf_range(.9, 1.6)
			Game.play("creak%d" % (randi() % 3), global_position + Vector3.UP * 1.2, -13. + minf(absf(v), 6.), randf_range(.85, 1.1))
		if was * a < 0. and absf(v) > 1.4:
			Game.play("flap", global_position + Vector3.UP, -14. + minf(absf(v) * 1.6, 9.), randf_range(.9, 1.1))
		ang[i] = a * s; vel[i] = v * s
		leaf[i].rotation.y = ang[i] + sin(Game.now * 71. + i) * .03 * _rattle / .3
