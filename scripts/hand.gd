class_name Hand
extends Skeleton3D
## One jointed hand. Give it a palm transform, twenty finger angles and an elbow; every finger follows on its own spring.

static var _data := {}

var left := false
var mesh: MeshInstance3D
var palm := Transform3D()
var ang := PackedFloat32Array() # what the fingers are doing now
var _vel := PackedFloat32Array()
var _tb: Basis # thumb base
var _rest: Array[Vector3] = []


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/mesh/hands.json"))
	return _data


static func fingers(pose: String) -> PackedFloat32Array:
	return PackedFloat32Array(data().poses[pose].ang)


static func grip(pose: String) -> Transform3D:
	var p: Dictionary = data().poses[pose]
	return Transform3D(Basis(Quaternion(p.quat[0], p.quat[1], p.quat[2], p.quat[3]).normalized()), Vector3(p.pos[0], p.pos[1], p.pos[2]))


func setup(is_left: bool, mat: Material) -> void:
	left = is_left
	var rig: Dictionary = data().rig
	var s := -1. if left else 1.
	var v := func(a: Array) -> Vector3: return Vector3(a[0] * s, a[1], a[2])
	var b: Array = rig.thumb_basis
	_tb = Basis(Vector3(b[0][0], b[0][1], b[0][2]), Vector3(b[1][0], b[1][1], b[1][2]), Vector3(b[2][0], b[2][1], b[2][2]))
	if left:
		var m := Basis.from_scale(Vector3(-1, 1, 1))
		_tb = m * _tb * m
	add_bone("arm"); add_bone("palm")
	_rest = [Vector3.ZERO, Vector3.ZERO]
	for f in 5:
		for k in 3:
			add_bone("f%d_%d" % [f, k])
			var len_: Array = rig.thumb_length if f == 4 else rig.length[f]
			_rest.append(v.call(rig.thumb if f == 4 else rig.knuckle[f]) if k == 0 else Vector3(0, 0, -float(len_[k - 1])))
			set_bone_parent(2 + f * 3 + k, 1 if k == 0 else 1 + f * 3 + k)
	var bind := PackedFloat32Array(rig.bind)
	for i in 17:
		set_bone_rest(i, Transform3D(Basis(_joint(bind, i)) if i > 1 else Basis(), _rest[i]))
		set_bone_pose_position(i, _rest[i])
	ang = bind.duplicate()
	_vel.resize(20)
	mesh = MeshInstance3D.new()
	mesh.mesh = Lib.mesh("hand_l" if left else "hand_r")
	mesh.material_override = mat
	mesh.layers = 4
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.custom_aabb = AABB(Vector3(-.6, -.6, -.6), Vector3(1.2, 1.2, 1.2))
	add_child(mesh)
	mesh.skin = create_skin_from_rest_transforms()
	mesh.skeleton = NodePath("..")


func _joint(a: PackedFloat32Array, bone: int) -> Quaternion:
	var f := (bone - 2) / 3
	var k := (bone - 2) % 3
	var bend := Quaternion(Vector3.RIGHT, -a[f * 4 + 1 + k])
	if k > 0:
		return bend
	var q := Quaternion(Vector3.UP, a[f * 4] * (-1. if left else 1.)) * bend
	return _tb.get_rotation_quaternion() * q if f == 4 else q


## want: finger angles to move towards. stiff: how quickly. elbow: point the forearm runs to, in the parent's space
func drive(dt: float, at: Transform3D, want: PackedFloat32Array, elbow: Vector3, stiff := 26.0) -> void:
	palm = at
	for i in 20:
		var f := i / 4
		var w := stiff * (1.0 - .07 * float(f if f < 4 else 0)) * (1.0 if i % 4 < 2 else .86) # little finger and fingertips trail behind
		var x := ang[i] - want[i]
		# critically damped, exact for any frame time
		var e := exp(-w * dt)
		var c := (_vel[i] + w * x) * dt
		_vel[i] = (_vel[i] - w * c) * e
		ang[i] = want[i] + (x + c) * e
	set_bone_pose_position(1, at.origin)
	set_bone_pose_rotation(1, at.basis.get_rotation_quaternion())
	# the forearm points at the elbow and shares half of the hand's twist
	var z := (elbow - at.origin).normalized()
	var x := at.basis.x - z * at.basis.x.dot(z)
	x = x.normalized() if x.length() > .05 else at.basis.y.cross(z).normalized()
	set_bone_pose_position(0, at.origin)
	set_bone_pose_rotation(0, Basis(x, z.cross(x), z).get_rotation_quaternion())
	for i in range(2, 17):
		set_bone_pose_rotation(i, _joint(ang, i))
