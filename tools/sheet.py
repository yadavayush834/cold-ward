"""Contact sheet for eyeballing textures: blender -b -P tools/sheet.py -- out.png cell a.png b.png ..."""
import sys, os, bpy, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
out, cell, files = a[0], int(a[1]), a[2:]
cols = min(4, len(files)); rows = -(-len(files) // cols)
S = np.ones((rows * cell, cols * cell, 4), np.float32) * .55
for i, f in enumerate(files):
    im = bpy.data.images.load(os.path.abspath(f)); w, h = im.size
    px = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    k = w // cell; px = px[:cell * k, :cell * k].reshape(cell, k, cell, k, 4).mean((1, 3))
    y = (rows - 1 - i // cols) * cell; x = (i % cols) * cell
    al = px[..., 3:]; S[y:y + cell, x:x + cell, :3] = S[y:y + cell, x:x + cell, :3] * (1 - al) + px[..., :3] * al
S[..., 3] = 1
o = bpy.data.images.new("s", S.shape[1], S.shape[0]); o.pixels.foreach_set(S.ravel()); o.filepath_raw = os.path.abspath(out); o.file_format = "PNG"; o.save()
