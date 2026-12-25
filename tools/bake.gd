extends SceneTree
## Turns the sculpted .bin meshes into .res files that load fast and get simpler with distance.
## Godot --path . --resolution 320x180 -s res://tools/bake.gd -- monster nurse ...   (needs a real window: the headless renderer keeps no meshes)

func _init() -> void:
	for n in OS.get_cmdline_user_args():
		var t := Time.get_ticks_msec()
		var q: Array = Lib.read(n)
		var skinned: bool = q[0][Mesh.ARRAY_BONES] != null
		var near: bool = n.begins_with("hand")
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, q[0], [], {}, null, n, q[1])
		if not near: im.generate_lods(60., 25., [])
		var m := im.get_mesh()
		if skinned and not near:
			var p: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
			# the version for a body torn in two
			var d := RenderingServer.mesh_get_surface(m.get_rid(), 0)
			var s: PackedByteArray = d.skin_data
			assert(s.size() == p.size() * 16)
			for i in p.size():
				if absf(p[i].x) < .30 and p[i].y > .85:
					for k in 4:
						if s.decode_u16(i * 16 + k * 2) <= 2: s.encode_u16(i * 16 + k * 2, 2 if p[i].y > Lib.WAIST else 0)
			m.set_meta("split", s)
			# a thinned skin, to pin wounds to the surface
			var tv := PackedVector3Array(); var tn := PackedVector3Array()
			for i in range(0, p.size(), maxi(1, p.size() / 4400)):
				tv.append(p[i]); tn.append(nn[i])
			m.set_meta("pins", [tv, tn])
		var err := ResourceSaver.save(m, "res://assets/mesh/%s.res" % n, ResourceSaver.FLAG_COMPRESS)
		var lods: Array = RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", [])
		print("baked %s: %d verts, %d tris, lods %s, %.1f MB, error %d, %d ms" % [n, m.surface_get_array_len(0), m.surface_get_array_index_len(0) / 3, lods.map(func(l: Dictionary) -> int: return l.index_data.size() / (4 if m.surface_get_array_len(0) > 65535 else 2) / 3), FileAccess.get_file_as_bytes("res://assets/mesh/%s.res" % n).size() / 1e6, err, Time.get_ticks_msec() - t])
	quit()
