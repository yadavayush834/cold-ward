class_name Prop
extends RigidBody3D
## Loose furniture. Rolls, falls over, clatters, and can be shoved by a shoulder, a body or a bullet.

## mass, friction, height of the centre of mass, sound, boxes [centre, size]
const KIND := {
	gurney = [38., .16, .45, "clang", [[Vector3(0, .84, 0), Vector3(.66, .16, 1.94)], [Vector3(0, .15, .72), Vector3(.62, .30, .16)], [Vector3(0, .15, -.72), Vector3(.62, .30, .16)]]],
	wheelchair = [17., .14, .36, "clang", [[Vector3(0, .30, -.06), Vector3(.64, .58, .58)], [Vector3(0, .30, .32), Vector3(.52, .58, .30)], [Vector3(0, .74, -.24), Vector3(.52, .46, .10)]]],
	stool = [5., .5, .22, "clang", [[Vector3(0, .47, 0), Vector3(.30, .07, .30)], [Vector3(0, .24, 0), Vector3(.06, .40, .06)], [Vector3(0, .035, 0), Vector3(.44, .07, .44)]]],
	bucket = [1.6, .5, .12, "clang", [[Vector3(0, .155, 0), Vector3(.24, .31, .24)]]],
	iv = [4.2, .22, .30, "clang", [[Vector3(0, .05, 0), Vector3(.50, .10, .50)], [Vector3(0, 1.0, 0), Vector3(.05, 1.84, .05)], [Vector3(.10, 1.74, 0), Vector3(.14, .26, .05)]]],
	drum = [26., .5, .42, "drumhit", [[Vector3(0, .435, 0), Vector3(.42, .87, .42)], [Vector3(0, .435, 0), Vector3(.56, .87, .24)], [Vector3(0, .435, 0), Vector3(.24, .87, .56)]]],
	bin = [5., .5, .25, "clang", [[Vector3(0, .30, 0), Vector3(.27, .60, .27)]]],
	oxygen = [24., .4, .48, "drumhit", [[Vector3(0, .55, 0), Vector3(.18, 1.10, .18)], [Vector3(0, 1.17, .02), Vector3(.08, .12, .12)]]],
	chair = [6., .5, .42, "clang", [[Vector3(0, .24, 0), Vector3(.42, .48, .42)], [Vector3(0, .68, -.22), Vector3(.42, .34, .06)]]],
}
var kind := ""
var _last := 0.
var _surf := "metal"


func setup(k: String, at: Vector3, ry: float, lying := false) -> void:
	kind = k
	var d: Array = KIND[k]
	mass = d[0]
	collision_layer = 1 | 128
	collision_mask = 2 | 64 | 128
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, d[2], 0)
	linear_damp = .5; angular_damp = .7
	var pm := PhysicsMaterial.new(); pm.friction = d[1]; pm.bounce = .12
	physics_material_override = pm
	for b: Array in d[4]:
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new(); s.size = b[1]
		c.shape = s; c.position = b[0]
		add_child(c)
	var g := Level.prop_mesh(k)
	add_child(g)
	for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		m.layers = 1 # blood sticks to it and travels with it
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_meta("surf", _surf)
	set_meta("prop", self)
	transform = Transform3D(Basis(Vector3.UP, ry) * (Basis(Vector3.RIGHT, PI / 2) if lying else Basis()), at + (Vector3.UP * .30 if lying else Vector3.UP * .004))
	contact_monitor = true; max_contacts_reported = 2
	body_entered.connect(_bang)
	sleeping = true
	can_sleep = true


func shove(at: Vector3, push: Vector3) -> void:
	sleeping = false
	apply_impulse(push, at - global_position)


## somebody (an upright body of radius r) walks into it. Gives way, and returns how far they must step back
func leaned_on(p: Vector3, r: float, v: Vector3, dt: float) -> Vector3:
	if absf(global_position.x - p.x) > 1.5 or absf(global_position.z - p.z) > 1.5: return Vector3.ZERO
	var inv := global_transform.affine_inverse()
	var best := r
	var spot := Vector3.ZERO
	var way := Vector3.ZERO
	for y: float in [.12, .45, .85, 1.3]:
		var w := Vector3(p.x, p.y + y, p.z)
		var l := inv * w
		for b: Array in KIND[kind][4]:
			var c: Vector3 = b[0]
			var h: Vector3 = b[1] * .5
			var q := (l - c).clamp(-h, h) + c
			var d := global_basis * (l - q)
			d.y = 0.
			if d.length() < best and absf((global_transform * q).y - w.y) < .22:
				best = d.length()
				spot = global_transform * q
				way = d.normalized() if best > .002 else (w - global_position).normalized() * Vector3(1, 0, 1)
	if best >= r: return Vector3.ZERO
	var into := maxf(0., -v.dot(way))
	shove(Vector3(spot.x, maxf(spot.y, .10), spot.z), -way * (into * 5.5 + (r - best) * 26.) * minf(mass, 16.) * dt)
	return way * (r - best) * clampf(mass / 60., .12, .7)


func _bang(_o: Node) -> void:
	if Game.now - _last < .13 or Game.now < 1.:
		return
	var v := linear_velocity.length() + angular_velocity.length() * .25
	if v < .55:
		return
	_last = Game.now
	Game.play("%s%d" % [KIND[kind][3], randi() % 3], global_position, clampf(-22. + v * 6., -22., -2.), randf_range(.88, 1.12) * clampf(1.5 - mass * .014, .75, 1.35))
	if v > 1.6: Game.noise(global_position, 7.)
