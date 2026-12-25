"""Hard-surface models: blender -b -P tools/models.py -- pistol room . Authored in game axes (x, y up, z), exported as glb."""
import bpy, bmesh, sys, os, math, json
import numpy as np
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "mesh")
TO = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))      # game -> blender
UV = {"wall": 1 / 3.2, "wallt": 1 / 3.2, "wardwall": 1 / 3.2, "floor": 1 / 4, "lino": 1 / 4, "ceiling": 1 / 2.4, "concrete": 1 / 4, "brick": 1 / 3, "walnut": 1 / .34}
rng = np.random.default_rng(3)
U = lambda a, b: float(rng.uniform(a, b))


class Kit:
    """collects bevelled primitives; one object per (group, material)"""
    def __init__(s):
        s.b, s.M, s.group, s.solids = {}, Matrix(), "static", []

    def at(s, x, y, z, ry=0, rx=0, rz=0):
        k = s
        class C:
            def __enter__(c): c.o = k.M.copy(); k.M = k.M @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(rz, 4, "Z")
            def __exit__(c, *a): k.M = c.o
        return C()

    def put(s, t, mat):
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        t.transform(s.M)
        if s.M.determinant() < 0: bmesh.ops.reverse_faces(t, faces=t.faces)
        if mat in UV:
            l, k = t.loops.layers.uv.verify(), UV[mat]
            t.normal_update()
            for f in t.faces:
                n = [abs(q) for q in f.normal]
                for c in f.loops:
                    x, y, z = c.vert.co
                    c[l].uv = (z * k, (x if n[1] == max(n) else y) * k) if mat == "walnut" else (x * k, z * k) if n[1] == max(n) else ((z * k, y * k) if n[0] == max(n) else (x * k, y * k))
        t.transform(TO.to_4x4())
        for f in t.faces: f.smooth = True
        me = bpy.data.meshes.new("t"); t.to_mesh(me); t.free()
        a = s.b.setdefault((s.group, mat), bmesh.new()); a.from_mesh(me); bpy.data.meshes.remove(me)

    def bev(s, t, w, seg):
        if w > 0:
            e = [q for q in t.edges if len(q.link_faces) == 2 and q.calc_face_angle(0) > .5]
            bmesh.ops.bevel(t, geom=e, offset=w, segments=seg, profile=.5, affect="EDGES", clamp_overlap=True)

    def box(s, mat, x, y, z, sx, sy, sz, bev=.004, seg=2):
        t = bmesh.new(); bmesh.ops.create_cube(t, size=1); bmesh.ops.scale(t, vec=(sx, sy, sz), verts=t.verts)
        s.bev(t, min(bev, min(sx, sy, sz) * .45), seg); bmesh.ops.translate(t, vec=(x, y, z), verts=t.verts); s.put(t, mat)

    def cyl(s, mat, a, b, r, seg=20, r2=None, bev=0):
        a, b = Vector(a), Vector(b); d = b - a; t = bmesh.new()
        bmesh.ops.create_cone(t, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
        if bev:
            e = [q for q in t.edges if len(q.link_faces) == 2 and any(len(f.verts) > 4 for f in q.link_faces)]
            bmesh.ops.bevel(t, geom=e, offset=bev, segments=2, profile=.5, affect="EDGES", clamp_overlap=True)
        t.transform(Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()); s.put(t, mat)

    def prof(s, mat, pts, w, bev=.002, x=0., seg=3, cut=()):
        """side outline in (z, y) extruded across x; cut = list of boxes (cx,cy,cz,sx,sy,sz) or cylinders ('c',a,b,r) to subtract"""
        t = bmesh.new(); v = [t.verts.new((x - w / 2, y, z)) for z, y in pts]; f = t.faces.new(v)
        g = bmesh.ops.extrude_face_region(t, geom=[f]); bmesh.ops.translate(t, vec=(w, 0, 0), verts=[q for q in g["geom"] if isinstance(q, bmesh.types.BMVert)])
        bmesh.ops.recalc_face_normals(t, faces=t.faces); s.bev(t, bev, seg)
        if cut:
            me = bpy.data.meshes.new("a"); t.to_mesh(me); t.free(); o = bpy.data.objects.new("a", me); bpy.context.scene.collection.objects.link(o)
            c = bmesh.new()
            for k in cut:
                q = bmesh.new()
                if k[0] == "c":
                    a, b = Vector(k[1]), Vector(k[2]); d = b - a; bmesh.ops.create_cone(q, cap_ends=True, segments=28, radius1=k[3], radius2=k[3], depth=d.length); q.transform(Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4())
                else:
                    bmesh.ops.create_cube(q, size=1); q.transform(Matrix.Translation(k[:3]) @ Matrix.Rotation(k[6] if len(k) > 6 else 0, 4, "X") @ Matrix.Diagonal((*k[3:6], 1)))
                m2 = bpy.data.meshes.new("c"); q.to_mesh(m2); q.free(); c.from_mesh(m2); bpy.data.meshes.remove(m2)
            mc = bpy.data.meshes.new("c"); c.to_mesh(mc); c.free(); oc = bpy.data.objects.new("c", mc); bpy.context.scene.collection.objects.link(oc)
            md = o.modifiers.new("b", "BOOLEAN"); md.object = oc; md.operation = "DIFFERENCE"; md.solver = "EXACT"; md.use_self = True
            ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); t = bmesh.new(); t.from_mesh(ev.to_mesh()); ev.to_mesh_clear(); bpy.data.objects.remove(o); bpy.data.objects.remove(oc)
        s.put(t, mat)

    def tube(s, mat, pts, r, seg=10, smooth=0):
        P = [Vector(p) for p in pts]
        for _ in range(smooth):
            Q = [P[0]]
            for a, b in zip(P, P[1:]): Q += [a.lerp(b, .25), a.lerp(b, .75)]
            P = Q + [P[-1]]
        t = bmesh.new(); rings = []; up = None
        for i, p in enumerate(P):
            d = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            if up is None: up = Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))
            a = up.cross(d).normalized(); up = d.cross(a).normalized()
            rings.append([t.verts.new(p + (a * math.cos(k / seg * math.tau) + up * math.sin(k / seg * math.tau)) * r) for k in range(seg)])
        for A, B in zip(rings, rings[1:]):
            for k in range(seg): t.faces.new((A[k], A[(k + 1) % seg], B[(k + 1) % seg], B[k]))
        t.faces.new(rings[0]); t.faces.new(rings[-1]); s.put(t, mat)

    def lathe(s, mat, pts, seg=32, c=(0, 0, 0), axis="y"):
        t = bmesh.new(); R = []
        for r, h in pts:
            R.append([t.verts.new({"y": (r * math.cos(k / seg * math.tau) + c[0], h + c[1], r * math.sin(k / seg * math.tau) + c[2]), "z": (r * math.cos(k / seg * math.tau) + c[0], r * math.sin(k / seg * math.tau) + c[1], h + c[2])}[axis]) for k in range(seg)])
        for A, B in zip(R, R[1:]):
            for k in range(seg): t.faces.new((A[k], A[(k + 1) % seg], B[(k + 1) % seg], B[k]))
        s.put(t, mat)

    def solid(s, x0, y0, z0, x1, y1, z1):
        c = [s.M @ Vector((a, b, d)) for a in (x0, x1) for b in (y0, y1) for d in (z0, z1)]
        lo, hi = [min(v[i] for v in c) for i in range(3)], [max(v[i] for v in c) for i in range(3)]
        s.solids.append([round(q, 4) for q in lo + hi])

    def export(s, name, pivots={}):
        sc = bpy.context.scene
        for o in list(sc.collection.objects): bpy.data.objects.remove(o)
        roots = {}
        for (g, mat), bm in s.b.items():
            if g not in roots:
                e = roots[g] = bpy.data.objects.new(g, None); sc.collection.objects.link(e); e.location = TO @ Vector(pivots.get(g, (0, 0, 0)))
            me = bpy.data.meshes.new(g + "_" + mat); bmesh.ops.translate(bm, vec=-(TO @ Vector(pivots.get(g, (0, 0, 0)))), verts=bm.verts); bm.to_mesh(me); bm.free()
            me.set_sharp_from_angle(angle=math.radians(38)); me.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
            o = bpy.data.objects.new(g + "_" + mat, me); sc.collection.objects.link(o); o.parent = roots[g]
            w = o.modifiers.new("w", "WEIGHTED_NORMAL"); w.keep_sharp = True; w.weight = 80
        p = os.path.join(OUT, name + ".glb"); bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", export_apply=True, export_yup=True, export_animations=False)
        if s.solids: json.dump(s.solids, open(os.path.join(OUT, name + "_solids.json"), "w"))
        print("model", name, sum(len(o.data.polygons) for o in sc.collection.objects if o.type == "MESH"), "faces", os.path.getsize(p) // 1024, "KB", flush=True)


# ---------------------------------------------------------------- pistol: origin at the trigger, muzzle along -z
def pistol():
    k = Kit(); w = .0285
    k.group = "slide"
    cuts = [(s * (w / 2), .0485, .0105 + i * .0052, .0030, .024, .0022, .22) for i in range(8) for s in (1, -1)]
    cuts += [(s * (w / 2), .0485, -.112 - i * .0052, .0026, .020, .0020, .22) for i in range(5) for s in (1, -1)]
    cuts += [(.0085, .0590, -.0330, .0170, .0170, .0470), ("c", (0, .0475, -.160), (0, .0475, .010), .0086)]
    k.prof("gun", [(.052, .0335), (.0535, .054), (.047, .0628), (-.128, .0628), (-.146, .0590), (-.149, .054), (-.149, .0335)], w, .0024, cut=cuts)
    k.box("gun", 0, .0640, -.030, .0085, .0016, .130, .0005)
    k.prof("gun", [(.0455, .0625), (.0455, .0705), (.0350, .0700), (.0290, .0625)], .0230, .0008, cut=[(0, .0700, .040, .0040, .0060, .030)])
    k.prof("gun", [(-.1270, .0625), (-.1300, .0705), (-.1360, .0705), (-.1395, .0625)], .0040, .0005)
    for x in (-.0062, .0062): k.cyl("glow", (x, .0672, .0452), (x, .0672, .0460), .0011, 12)
    k.cyl("glow", (0, .0676, -.1298), (0, .0676, -.1290), .0011, 12)
    k.box("steel", .0125, .0500, -.0040, .0040, .0052, .0170, .0008)                       # extractor
    k.group = "barrel"
    k.lathe("steel", [(.0048, -.060), (.0048, -.1515), (.0058, -.1535), (.0080, -.1535), (.0082, -.1520), (.0082, .004)], 32, (0, .0475, 0), "z")
    k.box("steel", 0, .0530, -.0330, .0150, .0135, .0450, .0015); k.cyl("black", (0, .0475, -.075), (0, .0475, -.0745), .0048, 20)
    k.cyl("steel", (0, .0385, -.030), (0, .0385, -.1500), .0036, 16)
    k.group = "frame"
    k.prof("gun", [(.0500, .0330), (.0580, .0300), (.0660, .0250), (.0640, .0205), (.0500, .0140), (.0440, .0100), (.0000, .0080), (-.0600, .0120), (-.0660, .0160), (-.1300, .0175), (-.1330, .0200), (-.1330, .0330)], .0262, .0020,
           cut=[(s * .0131, .0225, z, .0030, .0042, .0050) for z in (-.080, -.094, -.108, -.122) for s in (1, -1)])
    k.prof("polymer", [(-.0020, .0140), (.0460, .0160), (.0520, .0060), (.0480, -.0060), (.0530, -.0300), (.0640, -.0620), (.0735, -.0980), (.0720, -.1035), (.0310, -.1070), (.0270, -.1010), (.0200, -.0800), (.0190, -.0700), (.0130, -.0560), (.0130, -.0470), (.0070, -.0340), (.0060, -.0220), (.0000, -.0080)], .0270, .0060, seg=4)
    for sx in (1, -1):
        k.prof("grip", [(.0110, -.0080), (.0400, -.0080), (.0450, -.0320), (.0560, -.0640), (.0650, -.0930), (.0350, -.0980), (.0250, -.0720), (.0170, -.0440), (.0110, -.0240)], .0040, .0014, x=sx * .0142)
        for z, y in ((.0270, -.0180), (.0490, -.0850)): k.cyl("steel", (sx * .0155, y, z), (sx * .0168, y, z), .0032, 16, bev=.0004)
    k.tube("gun", [(0, .0100, .0010), (0, -.0100, .0035), (0, -.0245, -.0030), (0, -.0275, -.0200), (0, -.0265, -.0420), (0, -.0190, -.0560), (0, -.0040, -.0610), (0, .0130, -.0620)], .0032, 10, 2)
    k.box("gun", -.0148, .0260, -.0080, .0032, .0060, .0400, .0010); k.box("gun", -.0150, .0270, .0360, .0034, .0070, .0140, .0012); k.box("gun", .0150, .0270, .0360, .0034, .0070, .0140, .0012)
    k.cyl("gun", (-.0130, .0010, .0030), (-.0168, .0010, .0030), .0046, 18, bev=.0006); k.cyl("steel", (-.0140, .0220, -.0420), (.0140, .0220, -.0420), .0034, 14, bev=.0004)
    k.cyl("steel", (0, -.1020, .0715), (0, -.1100, .0740), .0028, 10)
    k.group = "trigger"
    k.tube("steel", [(0, .0110, -.0290), (0, .0000, -.0330), (0, -.0090, -.0345), (0, -.0170, -.0310)], .0033, 10, 2)
    k.group = "hammer"
    k.prof("steel", [(.0480, .0330), (.0520, .0480), (.0600, .0560), (.0660, .0540), (.0600, .0440), (.0580, .0310)], .0078, .0010, cut=[(0, .0530, .0660 - i * .0022, .012, .0012, .0012) for i in range(3)])
    k.group = "mag"
    k.prof("steel", [(.0040, .0100), (.0400, .0110), (.0660, -.1030), (.0330, -.1070)], .0210, .0020)
    k.prof("polymer", [(.0290, -.1060), (.0745, -.1015), (.0770, -.1100), (.0290, -.1150)], .0290, .0026)
    k.cyl("brass", (0, .0135, .0330), (0, .0145, .0140), .0048, 18, bev=.0005); k.cyl("copper", (0, .0145, .0140), (0, .0152, .0030), .0045, 18, .0016)
    k.export("pistol", {"trigger": (0, .0110, -.0290), "hammer": (0, .0330, .0530)})
    c = Kit(); c.group = "casing"
    c.lathe("brass", [(.0001, .0095), (.0030, .0095), (.0047, .0093), (.0049, .0086), (.0041, .0078), (.0041, .0070), (.0049, .0062), (.0048, -.0095), (.0043, -.0095), (.0042, .0050), (.0001, .0050)], 18, (0, 0, 0), "z")
    c.export("casing")


# ---------------------------------------------------------------- pump shotgun: same origin, same grip, so the right hand holds it the same way
def shotgun():
    k = Kit(); W = .0330; B, T = .0540, .0262                 # heights of the barrel and of the magazine tube
    k.group = "frame"
    port = [(.0170, .0545, -.0560, .0200, .0190, .0740), (0, .0090, -.0640, .0225, .0240, .0880)]
    k.prof("gun", [(.0980, .0360), (.0980, .0600), (.0900, .0700), (.0700, .0735), (-.1180, .0735), (-.1300, .0690), (-.1320, .0560), (-.1320, .0160), (-.1240, .0085), (.0580, .0085), (.0800, .0150)], W, .0030, cut=port + [(0, .0500, -.0560, .0240, .0330, .0900)])
    for z in (-.0180, .0500, .0740): k.cyl("steel", (-.0190, .0200 if z < .06 else .0340, z), (.0190, .0200 if z < .06 else .0340, z), .0032, 16, bev=.0004)
    for s in (1, -1): k.box("gun", s * .0185, .0300, -.0100, .0022, .0060, .0220, .0008)          # maker's panel and release
    k.box("polymer", 0, .0752, .0620, .0110, .0035, .0170, .0010)                                    # safety on the tang
    k.lathe("gun", [(.0093, -.5550), (.0112, -.5560), (.0114, -.5500), (.0114, -.1500), (.0128, -.1400), (.0128, -.1300)], 36, (0, B, 0), "z")
    k.lathe("black", [(.0001, -.4900), (.0092, -.4900), (.0093, -.5560)], 24, (0, B, 0), "z")
    k.lathe("gun", [(.0001, -.5180), (.0090, -.5180), (.0128, -.5120), (.0136, -.5040), (.0136, -.4780), (.0126, -.4760), (.0126, -.1310)], 32, (0, T, 0), "z")
    for i in range(12): k.box("gun", math.sin(i / 12 * math.tau) * .0136, T + math.cos(i / 12 * math.tau) * .0136, -.4920, .0018, .0018, .0220, .0004)
    k.box("gun", 0, (B + T) / 2, -.4600, .0100, .0200, .0160, .0020); k.lathe("gun", [(.0116, -.4520), (.0138, -.4520), (.0138, -.4680), (.0116, -.4680)], 32, (0, B, 0), "z"); k.lathe("gun", [(.0128, -.4520), (.0150, -.4520), (.0150, -.4680), (.0128, -.4680)], 32, (0, T, 0), "z")
    k.cyl("steel", (0, .0650, -.5400), (0, .0690, -.5400), .0016, 10); k.lathe("brass", [(.0001, .0024), (.0017, .0017), (.0024, 0), (.0017, -.0017), (.0001, -.0024)], 16, (0, .0705, -.5400))
    k.prof("gun", [(.0300, .0730), (.0270, .0800), (.0210, .0800), (.0100, .0730)], .0170, .0008, cut=[(0, .0790, .0200, .0050, .0070, .030)])   # rear notch
    # stock: polymer grip like a rifle's, wooden butt
    k.prof("polymer", [(-.0020, .0140), (.0460, .0160), (.0620, .0120), (.0520, .0060), (.0480, -.0060), (.0530, -.0300), (.0640, -.0620), (.0735, -.0980), (.0720, -.1035), (.0310, -.1070), (.0270, -.1010), (.0200, -.0800), (.0190, -.0700), (.0130, -.0560), (.0130, -.0470), (.0070, -.0340), (.0060, -.0220), (.0000, -.0080)], .0275, .0065, seg=4)
    for sx in (1, -1): k.prof("grip", [(.0110, -.0080), (.0400, -.0080), (.0450, -.0320), (.0560, -.0640), (.0650, -.0930), (.0350, -.0980), (.0250, -.0720), (.0170, -.0440), (.0110, -.0240)], .0040, .0014, x=sx * .0144)
    k.prof("walnut", [(.0940, .0340), (.0940, .0610), (.1180, .0560), (.1560, .0420), (.3900, .0230), (.3960, .0150), (.3900, -.1060), (.3800, -.1080), (.2100, -.0200), (.1500, .0100)], .0370, .0110, seg=4)
    k.prof("rubber", [(.3930, .0220), (.4120, .0200), (.4090, -.1080), (.3880, -.1070)], .0370, .0060, seg=3)
    k.tube("gun", [(0, .0110, .0030), (0, -.0100, .0050), (0, -.0255, -.0020), (0, -.0290, -.0200), (0, -.0285, -.0440), (0, -.0210, -.0600), (0, -.0040, -.0660), (0, .0110, -.0670)], .0036, 10, 2)
    k.group = "trigger"; k.tube("steel", [(0, .0110, -.0290), (0, .0000, -.0330), (0, -.0090, -.0345), (0, -.0170, -.0310)], .0036, 10, 2)
    k.group = "pump"                                                                                     # wooden forend with finger grooves, and the two rods that work the bolt
    z0, z1, N = -.2000, -.3700, 17; P = [(.0134, z0), (.0205, z0 - .001), (.0232, z0 - .008)]
    for i in range(N):
        a = z0 - .014 - i * .0090; P += [(.0236, a), (.0236, a - .0050), (.0212, a - .0062), (.0212, a - .0078)]
    P += [(.0232, z1 + .006), (.0205, z1), (.0134, z1)]
    k.lathe("walnut", P, 40, (0, T, 0), "z"); k.lathe("gun", [(.0130, z1 + .004), (.0180, z1 - .001), (.0180, z1 - .006), (.0130, z1 - .006)], 32, (0, T, 0), "z")
    for s in (1, -1): k.box("steel", s * .0142, T + .0075, -.1300, .0024, .0082, .1560, .0006)
    k.group = "bolt"; k.box("steel", .0040, .0545, -.0600, .0250, .0185, .0820, .0030); k.box("gun", .0168, .0560, -.0880, .0030, .0070, .0200, .0008)
    k.group = "lift"; k.prof("steel", [(-.0220, .0125), (-.1050, .0125), (-.1050, .0100), (-.0220, .0095)], .0200, .0008)
    k.group = "shell"                                                                                    # its base towards +z
    k.lathe("shell", [(.0001, -.0350), (.0070, -.0350), (.0096, -.0330), (.0102, -.0300), (.0102, .0190)], 28, (0, 0, 0), "z")
    for i in range(6):
        with k.at(0, 0, -.0352, 0, 0, i / 6 * math.tau): k.box("shell", 0, .0042, 0, .0012, .0076, .0012, .0003)
    k.lathe("brass", [(.0104, .0185), (.0105, .0335), (.0121, .0335), (.0121, .0350), (.0034, .0350), (.0030, .0345), (.0001, .0345)], 28, (0, 0, 0), "z")
    k.export("shotgun", {"trigger": (0, .0110, -.0290)})


# ---------------------------------------------------------------- the mortuary, x -5..5, z -4..4, and the corridor beyond its door
def room():
    k = Kit(); T, H = .3, 3.2; pi = math.pi
    def wall(x0, y0, z0, x1, y1, z1): k.box("wall", (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0, 0); k.solid(x0, y0, z0, x1, y1, z1)
    k.group = "shell"
    wall(-5 - T, 0, -4 - T, -.9, H, -4); wall(.9, 0, -4 - T, 5 + T, H, -4); wall(-.9, 2.3, -4 - T, .9, H, -4)
    wall(-5 - T, 0, 4, 5 + T, H, 4 + T); wall(-5 - T, 0, -4, -5, H, 4); wall(5, 0, -4, 5 + T, H, 4)
    wall(-1.6 - T, 0, -13, -1.6, H, -4.3); wall(1.6, 0, -13, 1.6 + T, H, -4.3)
    k.box("floor", 0, -.15, 0, 10.6, .3, 8.6, 0); k.solid(-5.3, -.3, -4.3, 5.3, 0, 4.3); k.box("floor", 0, -.15, -8.65, 3.8, .3, 8.7, 0); k.solid(-1.9, -.3, -13.0, 1.9, 0, -4.3)
    k.box("ceiling", 0, H + .1, 0, 10.6, .2, 8.6, 0); k.box("ceiling", 0, H + .1, -8.65, 3.8, .2, 8.7, 0); k.solid(-5.3, H, -4.3, 5.3, H + .2, 4.3); k.solid(-1.9, H, -13.0, 1.9, H + .2, -4.3)
    k.group = "static"
    skirt = lambda x0, z0, x1, z1: k.box("polymer", (x0 + x1) / 2, .055, (z0 + z1) / 2, max(abs(x1 - x0), .022), .11, max(abs(z1 - z0), .022), .006)
    for a in ((-5, -3.99, -.98, -3.99), (.98, -3.99, 5, -3.99), (-5, 3.99, 5, 3.99), (-4.99, -4, -4.99, 4), (4.99, -4, 4.99, 4), (-1.59, -13, -1.59, -4.3), (1.59, -13, 1.59, -4.3)): skirt(*a)
    for s in (1, -1): k.box("steel", s * .915, 1.15, -4.15, .07, 2.3, .40, .006); k.box("steel", s * .885, 1.15, -4.15, .02, 2.28, .10, .003)
    k.box("steel", 0, 2.315, -4.15, 1.90, .07, .40, .006); k.box("steel", 0, .004, -4.15, 1.8, .012, .34, .003)

    def handle(x, y, z, w=.13):   # along x, sticks out +z
        k.tube("steel", [(x - w / 2, y, z), (x - w / 2, y, z + .035), (x - w / 2 + .012, y, z + .042), (x + w / 2 - .012, y, z + .042), (x + w / 2, y, z + .035), (x + w / 2, y, z)], .0065, 8, 1)
    # cold chamber: three rows of six doors on the west wall (front faces +x)
    with k.at(-5, 0, -.35, pi / 2):
        k.box("steel", 0, 1.33, .10, 5.70, 2.62, .20, .01); k.solid(-2.86, 0, 0, 2.86, 2.66, .21)
        for r in range(3):
            for c in range(6):
                x, y = -2.32 + c * .928, .46 + r * .85
                if (r, c) == (1, 1):
                    k.box("black", x, y, .19, .80, .74, .035, 0)
                    k.box("steel", x, y - .22, .98, .62, .018, 1.80, .006)
                    for s in (1, -1): k.box("steel", x + s * .31, y - .200, .98, .014, .055, 1.80, .004); k.box("steel", x + s * .36, y - .24, .55, .03, .04, .95, .004)
                    k.solid(x - .33, 0, .1, x + .33, y - .1, 1.90)
                    with k.at(x - .43, y, .215, 1.92): k.box("steel", .42, 0, .03, .84, .78, .06, .010); k.box("polymer", .42, 0, -.004, .78, .72, .016, .004)
                    continue
                k.box("steel", x, y, .222, .855, .785, .045, .012); k.box("polymer", x, y, .204, .875, .805, .012, .003)
                k.box("steel", x + .33, y, .262, .050, .20, .030, .008); k.box("steel", x + .33, y - .02, .295, .030, .15, .018, .006)
                for s in (1, -1): k.box("steel", x - .40, y + s * .27, .250, .055, .085, .022, .005); k.cyl("steel", (x - .425, y + s * .27 - .05, .256), (x - .425, y + s * .27 + .05, .256), .009, 12)
                k.box("steel", x - .02, y + .24, .248, .16, .085, .006, .002); k.box("paper", x - .02, y + .24, .252, .142, .066, .002, 0)
        k.box("polymer", 0, 2.70, .13, 5.72, .10, .26, .012)
        for i in range(24): k.box("black", -2.65 + i * .23, 2.70, .262, .17, .012, .004, 0)
    # dissection tables
    def slab(x, z):
        with k.at(x, 0, z):
            k.box("steel", 0, .855, 0, .78, .020, 2.12, .004)
            for s in (1, -1): k.box("steel", s * .392, .880, 0, .026, .075, 2.16, .010, 3)
            for s in (1, -1): k.box("steel", 0, .880, s * 1.067, .80, .075, .026, .010, 3)
            for i in range(9): k.box("steel", 0, .869, -.86 + i * .20, .66, .008, .020, .003)
            k.cyl("black", (0, .866, .95), (0, .8662, .95), .035, 24); k.lathe("steel", [(.036, .866), (.046, .870), (.050, .866)], 28, (0, 0, .95))
            k.box("steel", 0, .43, .15, .34, .82, .62, .018); k.box("steel", 0, .025, .15, .52, .05, .82, .012); k.box("steel", .172, .5, .15, .006, .5, .4, .003)
            k.tube("steel", [(.30, .88, -.98), (.30, 1.20, -.98), (.29, 1.27, -.95), (.26, 1.28, -.90), (.24, 1.25, -.86), (.24, 1.20, -.86)], .012, 12, 2)
            for s in (1, -1): k.cyl("steel", (.30 + s * .06, .90, -.98), (.30 + s * .06, .965, -.98), .010, 14); k.box("steel", .30 + s * .06, .975, -.98, .05, .012, .012, .003)
            k.tube("polymer", [(-.12, .60, .46), (-.16, .30, .55), (-.10, .12, .60), (.0, .03, .72), (.05, .012, .95), (.02, .01, 1.15)], .016, 10, 2)
            k.solid(-.41, 0, -1.08, .41, .92, 1.08)
    slab(-1.55, .55); slab(1.75, .55)
    # operating lamps on ceiling arms
    def lamp(x, z, tilt, g):
        k.cyl("steel", (x + .5, H, z), (x + .5, H - .10, z), .11, 28, .09, .006); k.cyl("steel", (x + .5, H - .1, z), (x + .5, 2.62, z), .028, 16); k.cyl("steel", (x + .5, 2.66, z), (x + .5, 2.56, z), .048, 20, bev=.006)
        k.tube("steel", [(x + .5, 2.61, z), (x + .25, 2.63, z), (x, 2.60, z), (x, 2.50, z)], .021, 14, 2); k.group = g
        with k.at(x, 2.42, z, 0, tilt):
            k.lathe("paintw", [(.001, .10), (.10, .10), (.24, .07), (.335, .015), (.345, -.02), (.335, -.045), (.315, -.045), (.305, -.030)], 48)
            k.lathe("steel", [(.306, -.030), (.001, -.022)], 48)
            for i in range(7):
                a = i / 6 * math.tau; r = 0 if i == 6 else .195
                k.lathe("steel", [(.078, -.030), (.082, -.040), (.074, -.043), (.070, -.034)], 28, (math.cos(a) * r, 0, math.sin(a) * r)); k.cyl("bulb", (math.cos(a) * r, -.030, math.sin(a) * r), (math.cos(a) * r, -.036, math.sin(a) * r), .070, 28)
            k.cyl("steel", (0, -.03, 0), (0, -.16, 0), .013, 14, .017, .003); k.box("steel", 0, .02, .36, .30, .018, .018, .005)
        k.group = "static"
    lamp(1.75, .45, .12, "lampA"); lamp(-1.55, .35, -.45, "lampB")
    # instrument trolley, right of the start
    def trolley(x, z, ry):
        with k.at(x, 0, z, ry):
            for y in (.30, .90):
                k.box("steel", 0, y, 0, .74, .014, .46, .003)
                for s in (1, -1): k.box("steel", 0, y + .018, s * .228, .74, .046, .008, .003); k.box("steel", s * .368, y + .018, 0, .008, .046, .46, .003)
            for a in (1, -1):
                for b in (1, -1): k.cyl("steel", (a * .35, .09, b * .21), (a * .35, 1.0, b * .21), .0125, 14); k.cyl("polymer", (a * .35 - .012, .045, b * .21), (a * .35 + .012, .045, b * .21), .045, 22, bev=.005); k.box("steel", a * .35, .085, b * .21, .034, .030, .030, .004)
            for i in range(9):
                with k.at(U(-.28, .28), .912, U(-.15, .15), U(0, 6)):
                    q = i % 3
                    if q == 0: k.box("steel", 0, 0, 0, .118, .004, .009, .0015); k.prof("steel", [(-.0045, .000), (.0045, 0), (.0035, .0015), (-.0045, .0015)], .040, 0, x=.078)
                    elif q == 1: k.tube("steel", [(-.07, 0, -.022), (-.02, .001, -.004), (.05, .001, .002), (.085, .001, .001)], .0024, 7, 1); k.tube("steel", [(-.07, 0, .022), (-.02, .001, .004), (.05, .001, -.002), (.085, .001, -.001)], .0024, 7, 1); [k.tube("steel", [(-.085 + .015 * math.cos(t / 8 * math.tau), 0, s * .026 + .012 * math.sin(t / 8 * math.tau)) for t in range(9)], .0022, 6) for s in (1, -1)]
                    else: k.tube("steel", [(-.075, 0, .004), (0, .004, .010), (.075, 0, .001)], .002, 6, 1); k.tube("steel", [(-.075, 0, -.004), (0, .004, -.010), (.075, 0, -.001)], .002, 6, 1)
            k.lathe("steel", [(.001, .905), (.060, .905), (.078, .945), (.084, .948), (.084, .944), (.063, .901), (.001, .901)], 32, (.22, 0, .08))
            k.solid(-.38, 0, -.24, .38, .98, .24)
    trolley(3.05, .85, .18); trolley(-3.1, 2.7, 1.3)
    # sink run on the east wall
    with k.at(5, 0, 1.9, -pi / 2):
        k.box("steel", 0, .43, .29, 2.3, .82, .54, .010); k.box("steel", 0, .875, .31, 2.36, .05, .62, .010); k.box("steel", 0, 1.03, .015, 2.36, .30, .02, .004)
        for s in (1, -1):
            k.box("black", s * .55, .9005, .33, .62, .002, .40, 0); k.box("steel", s * .55, .906, .33, .68, .012, .46, .004); k.box("black", s * .55, .9135, .33, .60, .002, .38, 0)
            k.tube("steel", [(s * .55, .90, .09), (s * .55, 1.20, .09), (s * .55, 1.28, .14), (s * .55, 1.27, .24), (s * .55, 1.20, .27)], .013, 12, 2)
            for q in (.09, -.09): k.cyl("steel", (s * .55 + q, .90, .09), (s * .55 + q, .96, .09), .014, 14, bev=.003); k.box("steel", s * .55 + q, .968, .115, .014, .010, .11, .004)
        for i in range(4): x = -.86 + i * .573; k.box("steel", x, .43, .565, .555, .74, .018, .005); handle(x + .19, .70, .572, .11)
        k.solid(-1.18, 0, 0, 1.18, .92, .62)
        k.box("steel", -.2, 1.75, .13, 1.1, .02, .24, .004); [k.lathe("bottle", [(.001, 0), (.038, 0), (.040, .01), (.040, .12), (.030, .15), (.014, .165), (.014, .19), (.001, .19)], 20, (-.62 + i * .115 + U(-.01, .01), 1.76, .13 + U(-.03, .03))) for i in range(7)]
    # glass cabinets
    def cabinet(x, z, ry, w=1.1):
        with k.at(x, 0, z, ry):
            k.box("paint", 0, .06, .20, w - .04, .12, .36, .004)
            for s in (1, -1): k.box("paint", s * (w / 2 - .012), 1.0, .20, .024, 1.80, .40, .004)
            for y in (.13, 1.89): k.box("paint", 0, y, .20, w, .024, .40, .004)
            k.box("paint", 0, 1.0, .012, w - .03, 1.78, .02, 0)
            for y in (.80, 1.16, 1.52):
                k.box("steel", 0, y, .19, w - .06, .010, .34, .002)
                for i in range(int(w * 9)):
                    if U(0, 1) < .3: continue
                    bx, bz, hh = -w / 2 + .08 + i * .108 + U(-.01, .01), .19 + U(-.09, .09), U(.09, .19)
                    if U(0, 1) < .5: k.lathe("bottle", [(.001, 0), (.030, 0), (.032, .008), (.032, hh * .7), (.012, hh * .85), (.012, hh), (.001, hh)], 16, (bx, y + .005, bz))
                    else: k.box("paper", bx, y + hh * .4, bz, U(.05, .09), hh * .75, U(.05, .10), .002)
            for s in (1, -1):
                X = s * w * .248
                for e in (1, -1): k.box("paint", X + e * (w * .248 - .022), 1.32, .41, .040, 1.10, .020, .003); k.box("paint", X, 1.32 + e * .54, .41, w * .49, .040, .020, .003)
                k.box("glass", X, 1.32, .408, w * .43, 1.04, .004, 0); k.box("paint", X, .46, .41, w * .485, .60, .020, .004); k.cyl("steel", (s * .035, 1.22, .435), (s * .035, 1.36, .435), .006, 10); k.cyl("steel", (s * .035, .60, .435), (s * .035, .70, .435), .006, 10)
            k.solid(-w / 2, 0, 0, w / 2, 1.9, .43)
    cabinet(3.6, -4, 0, 1.2); cabinet(2.3, -4, 0, 1.2)
    # x-ray light box
    with k.at(5, 1.75, -1.2, -pi / 2): k.box("paintw", 0, 0, .05, 1.36, .66, .10, .010); k.box("xray", 0, .0, .102, 1.26, .54, .004, 0); k.box("polymer", 0, .285, .11, 1.30, .022, .02, .003); [k.box("film", -.42 + i * .42, 0, .106, .34, .44, .002, 0) for i in range(3)]
    # services
    def pipe(pts, r, mat="paint"):
        k.tube(mat, pts, r, 16)
        for a, b in zip(pts, pts[1:]):
            a, b = Vector(a), Vector(b); L = (b - a).length; d = (b - a).normalized(); q = .6
            while q < L - .2: k.cyl(mat, a + d * q, a + d * (q + .05), r * 1.32, 18, bev=.004); q += 2.1
    pipe([(-4.7, 3.03, -4), (-4.7, 3.03, 4)], .060); pipe([(-4.52, 3.08, -4), (-4.52, 3.08, 4)], .028, "steel"); pipe([(4.86, 0, 3.6), (4.86, 3.2, 3.6)], .055); pipe([(4.90, 0, 3.42), (4.90, 3.2, 3.42)], .026, "steel")
    pipe([(-1.38, 3.02, -4.3), (-1.38, 3.02, -13)], .070); pipe([(-1.16, 3.08, -4.3), (-1.16, 3.08, -13)], .032, "steel"); pipe([(1.42, 3.06, -4.3), (1.42, 3.06, -13)], .048)
    def tubelight(x, z, ry=0, y=H, rx=0, rz=0):
        with k.at(x, y, z, ry, rx, rz):
            k.box("paintw", 0, -.03, 0, 1.28, .06, .20, .008)
            for s in (1, -1): k.cyl("tube", (-.60, -.085, s * .05), (.60, -.085, s * .05), .013, 14); [k.box("paintw", e * .615, -.08, s * .05, .03, .05, .04, .004) for e in (1, -1)]
    tubelight(-1.6, -2.4); tubelight(2.4, -2.4); tubelight(2.6, 3.0); tubelight(-2.4, 3.0, .12, 2.55, 0, -.36); tubelight(0, -6.6, pi / 2); tubelight(0, -11, pi / 2)
    for i in range(5):
        x, y, z = -1.85 + U(-.06, .06), H, 3.0 + U(-.06, .06); P = [(x, y, z)]
        for j in range(6): x, y, z = x + U(-.05, .05), y - U(.08, .17), z + U(-.05, .05); P.append((x, y, z))
        k.tube("polymer", P, U(.003, .007), 7, 2)
    k.box("black", -1.9, 3.196, 2.95, .58, .004, .58, 0)
    for x, z, a, t in ((-1.7, 2.6, .5, .10), (3.9, -1.9, 2.1, .02)):
        with k.at(x, .035, z, a, t, t * .5): k.box("tile", 0, .012, 0, .59, .018, .59, .003)
        for i in range(16):
            with k.at(x + U(-.6, .6), .008, z + U(-.6, .6), U(0, 6), U(-.3, .3)): k.box("tile", 0, 0, 0, U(.02, .13), .016, U(.02, .10), .003)
    for i in range(22):
        with k.at(U(-3.6, 4.4), .0035 + i * .0001, U(-3.6, 3.6), U(0, 6), U(-.008, .008)): k.box("paper", 0, 0, 0, .210, .0008, .297, 0)
    for i in range(14):
        with k.at(U(-1.4, 1.4), .0035 + i * .0001, U(-12.6, -4.8), U(0, 6)): k.box("paper", 0, 0, 0, .210, .0008, .297, 0)
    k.lathe("steel", [(.001, .004), (.105, .004), (.118, .007), (.125, .002)], 40, (.1, 0, 1.5)); [k.box("black", .1, .0062, 1.42 + i * .026, .15 - abs(i - 3) * .018, .002, .010, 0) for i in range(7)]
    pass
    # corridor: gurney, bumper rails, side doors, wheelchair-height clutter
    for s in (1, -1): k.box("door", s * 1.565, .95, -8.7, .05, .13, 8.2, .014, 3)
    for s, z in ((-1, -6.4), (1, -9.6), (-1, -10.6)):
        with k.at(s * 1.6, 0, z, -s * pi / 2):
            k.box("steel", 0, 1.13, .010, 1.08, 2.26, .06, .006); k.box("door", 0, 1.10, .034, .94, 2.16, .05, .005); k.box("steel", 0, .16, .062, .88, .26, .004, .001); k.box("black", 0, 1.62, .060, .28, .50, .004, 0); k.box("steel", .37, 1.06, .064, .05, .20, .008, .002); k.tube("steel", [(.37, 1.08, .066), (.37, 1.08, .105), (.27, 1.08, .110)], .009, 10, 1)
    # draped body on the open tray: a cloth height field relaxed over a figure
    k.group = "shroud"; n, m = 150, 62; gx, gz = np.meshgrid(np.linspace(-.44, .44, m), np.linspace(-1.02, 1.02, n)); h = np.full(gx.shape, .004)
    def lump(x0, z0, x1, z1, r0, r1, y=0.):
        global_t = np.clip(((gx - x0) * (x1 - x0) + (gz - z0) * (z1 - z0)) / ((x1 - x0) ** 2 + (z1 - z0) ** 2 + 1e-9), 0, 1); r = r0 + (r1 - r0) * global_t
        d2 = (gx - x0 - (x1 - x0) * global_t) ** 2 + (gz - z0 - (z1 - z0) * global_t) ** 2; return y + np.sqrt(np.clip(r * r - d2, 0, None)) + r * .6
    for q in ((0, -.86, 0, -.78, .095, .090), (-.10, -.55, .10, -.55, .10, .10), (0, -.50, 0, -.05, .135, .125), (-.09, 0, -.10, .42, .085, .062), (.09, 0, .10, .42, .085, .062), (-.10, .42, -.11, .82, .062, .045), (.10, .42, .11, .82, .062, .045), (-.12, .86, -.13, .90, .045, .04, .06), (.12, .86, .13, .90, .045, .04, .06), (-.22, -.52, -.25, -.08, .05, .04), (.22, -.52, .25, -.08, .05, .04)): h = np.maximum(h, lump(*q))
    pin = h.copy()
    for _ in range(420): a = (np.roll(h, 1, 0) + np.roll(h, -1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 1)) / 4 - .0011; h = np.maximum(a, pin); h[[0, -1]] = pin[[0, -1]]; h[:, [0, -1]] = .004
    r2 = np.random.default_rng(9); wr = sum(np.sin(gx * r2.uniform(-60, 60) + gz * r2.uniform(-30, 30) + r2.uniform(0, 6)) for _ in range(7)) * .0011; h += wr * np.clip((h - .004) * 30, .2, 1); over = np.clip((np.abs(gx) - .315) / .125, 0, 1); h = np.where(over > 0, .004 - over * .24 + wr * 2, h); X = np.where(over > 0, np.sign(gx) * (.325 + .018 * np.sin(gz * 31) * over), gx)
    with k.at(-5, 0, -.35, pi / 2):
        with k.at(-2.32 + .928, .46 + .85 - .205, .99):
            t = bmesh.new(); V = [[t.verts.new((X[i, j], h[i, j], gz[i, j] * .90)) for j in range(m)] for i in range(n)]
            for i in range(n - 1):
                for j in range(m - 1): t.faces.new((V[i][j], V[i + 1][j], V[i + 1][j + 1], V[i][j + 1]))
            k.put(t, "cloth")
    k.export("room", {"lampA": (1.75, 2.42, .45), "lampB": (-1.55, 2.42, .35)})


def begin():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="io_scene_gltf2")


if __name__ == "__main__":
    begin()
    for w in sys.argv[sys.argv.index("--") + 1:]: globals()[w]()
    print("MODELS DONE", flush=True)
