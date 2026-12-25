"""Renders .bin meshes for a look. blender -b -P tools/preview.py -- out.png name|yaw|pitch|cx,cy,cz|size ..."""
import bpy, sys, os, math, numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
PAL = np.array([[.62,.50,.42],[.62,.50,.42],[.55,.42,.36],[.9,.9,.8],[.85,.78,.6],[.10,.13,.2],[.12,.1,.09],[.8,.3,.08]], np.float32)
MAN = np.array([[.62,.46,.36],[.62,.46,.36],[.08,.08,.09],[.75,.30,.05],[.06,.08,.14],[.05,.05,.05],[.75,.72,.62],[.35,.45,.5],[.10,.10,.11],[.75,.35,.45],[.12,.12,.12],[.1,.06,.04],[.12,.38,.38],[.45,.62,.72],[.8,.8,.8],[.55,.65,.72],[.80,.62,.06],[.55,.50,.42],[.55,.58,.6],[.07,.07,.07],[.85,.85,.85],[.7,.7,.7],[.9,.9,.9],[.5,.5,.5]], np.float32)
cache = {}
def load(name):
    if name in cache: return cache[name]
    with open(os.path.join(root, "assets/mesh", name + ".bin"), "rb") as f:
        nv, ni, sk = np.fromfile(f, np.int32, 3)
        P = np.fromfile(f, np.float32, nv*3).reshape(-1,3); N = np.fromfile(f, np.float32, nv*3).reshape(-1,3); C = np.fromfile(f, np.float32, nv*4).reshape(-1,4); np.fromfile(f, np.float32, nv*4)
        if sk: np.fromfile(f, np.int32, nv*4); np.fromfile(f, np.float32, nv*4)
        T = np.fromfile(f, np.int32, ni).reshape(-1,3)[:, ::-1]
    me = bpy.data.meshes.new(name); me.vertices.add(nv); me.vertices.foreach_set("co", np.stack([P[:,0], -P[:,2], P[:,1]],1).ravel())
    me.loops.add(ni); me.loops.foreach_set("vertex_index", T.ravel()); me.polygons.add(ni//3); me.polygons.foreach_set("loop_start", np.arange(0,ni,3)); me.update(calc_edges=True)
    me.polygons.foreach_set("use_smooth", np.ones(ni//3, bool))
    col = np.ones((nv,4), np.float32); col[:,:3] = (MAN[np.rint(C[:,1]*32).astype(int)] if name.startswith('man_') else PAL[np.rint(C[:,1]*8).astype(int)]) * C[:,:1] ** 1.3
    ca = me.color_attributes.new("c", "FLOAT_COLOR", "POINT"); ca.data.foreach_set("color", col.ravel())
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); cache[name] = o; return o
sc.render.engine = "BLENDER_WORKBENCH"; sh = sc.display.shading; sh.light = "STUDIO"; sh.color_type = "VERTEX"; sh.show_cavity = True; sh.cavity_type = "BOTH"; sh.show_shadows = True
sc.render.resolution_x = sc.render.resolution_y = 700; sc.render.image_settings.file_format = "PNG"; sc.world = bpy.data.worlds.new("w"); sc.world.color = (.18,.19,.2); sc.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); cam.data.type = "ORTHO"; sc.collection.objects.link(cam); sc.camera = cam; cam.data.clip_end = 50
shots = []
for i, s in enumerate(a[1:]):
    n, yaw, pit, c, size = s.split("|"); names = n.split("+"); [load(q) for q in names]
    for k, o in cache.items(): o.hide_render = k not in names
    c = [float(q) for q in c.split(",")]; c = Vector((c[0], -c[2], c[1])); y, p = math.radians(float(yaw)), math.radians(float(pit))
    d = Vector((math.sin(y)*math.cos(p), -math.cos(y)*math.cos(p), math.sin(p))); cam.location = c + d*8; cam.rotation_euler = (-d).to_track_quat("-Z","Y").to_euler(); cam.data.ortho_scale = float(size)
    f = a[0][:-4] + f"_{i}.png"; sc.render.filepath = f; bpy.ops.render.render(write_still=True); shots.append(f)
ims = []
for f in shots:
    im = bpy.data.images.load(f); q = np.empty(700*700*4, np.float32); im.pixels.foreach_get(q); ims.append(q.reshape(700,700,4)); os.remove(f)
S = np.concatenate(ims, 1); o = bpy.data.images.new("s", S.shape[1], 700); o.pixels.foreach_set(S.ravel()); o.filepath_raw = a[0]; o.file_format = "PNG"; o.save()
