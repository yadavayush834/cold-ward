"""Sculpts organic meshes from signed distance fields. blender -b -P tools/sculpt.py -- monster hands gore
Output: assets/mesh/<name>.bin = int32 nverts, nindex, skinned; float32 pos[3] nor[3] col[4]; if skinned int32 bones[4], float32 weights[4]; int32 index.
Vertex colour: r = ambient occlusion, g = region / 8, b = convexity, a = 1. Units metres, y up, facing +z."""
import os, sys, time
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "mesh")
os.makedirs(OUT, exist_ok=True)
F = np.float32
SKIN, HEAD, HAND, EYE, TOOTH, CLOTH, CLAW, RAG = range(8)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * .25


def smax(a, b, k):
    return -smin(-a, -b, k)


LO = 0      # 1 while building the simple copy that only casts shadows


class Grid:
    def __init__(s, lo, hi, h):
        h = max(h * 2.4, .0075) if LO else h
        s.lo, s.h = np.array(lo, F), h
        s.n = np.ceil((np.array(hi) - lo) / h).astype(int) + 1
        ax = [s.lo[i] + np.arange(s.n[i], dtype=F) * h for i in range(3)]
        s.x, s.y, s.z = np.meshgrid(*ax, indexing="ij", sparse=True)
        s.ax = np.abs(s.x)
        s.d = np.full(tuple(s.n), 9., F)

    def cap(s, a, b, ra, rb, sz=1., mirror=False):
        x = s.ax if mirror else s.x
        a, b = np.array(a, F), np.array(b, F)
        u = b - a
        L = float(u @ u)
        px, py, pz = x - a[0], s.y - a[1], s.z - a[2]
        t = np.clip((px * u[0] + py * u[1] + pz * u[2]) / L, 0, 1) if L > 1e-10 else 0.
        return (np.sqrt((px - u[0] * t) ** 2 + (py - u[1] * t) ** 2 + ((pz - u[2] * t) / sz) ** 2) - (ra + (rb - ra) * t)) * min(1, sz)

    def ell(s, c, r, mirror=False):
        x = s.ax if mirror else s.x
        px, py, pz = x - c[0], s.y - c[1], s.z - c[2]
        k0 = np.sqrt((px / r[0]) ** 2 + (py / r[1]) ** 2 + (pz / r[2]) ** 2)
        k1 = np.sqrt((px / r[0] ** 2) ** 2 + (py / r[1] ** 2) ** 2 + (pz / r[2] ** 2) ** 2)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-6)

    def add(s, e, k=.012):
        s.d = smin(s.d, e.astype(F), k)

    def sub(s, e, k=.010):
        s.d = smax(s.d, -e.astype(F), k)

    def noise(s, beta, seed, lo_wave=.2, hi_wave=.0):
        """3d spectral noise on this grid; waves in metres"""
        r = np.random.default_rng(seed)
        f = np.fft.rfftn(r.standard_normal(tuple(s.n)).astype(F))
        k = np.sqrt(np.fft.fftfreq(s.n[0], s.h)[:, None, None] ** 2 + np.fft.fftfreq(s.n[1], s.h)[None, :, None] ** 2 + np.fft.rfftfreq(s.n[2], s.h)[None, None, :] ** 2)
        k[0, 0, 0] = 1
        a = k ** (-beta / 2) * (k >= 1 / lo_wave)
        if hi_wave:
            a = a * (k <= 1 / hi_wave)
        q = np.fft.irfftn(f * a, s=tuple(s.n), axes=(0, 1, 2))
        return (q / q.std()).astype(F)

    def sample(s, g, p):
        q = np.clip((p - s.lo) / s.h, 0, s.n - 1.001)
        i = q.astype(int)
        f = (q - i).astype(F)
        o = 0
        for a in range(8):
            c = [(a >> b) & 1 for b in range(3)]
            w = np.prod([f[:, b] if c[b] else 1 - f[:, b] for b in range(3)], axis=0)
            o = o + g[i[:, 0] + c[0], i[:, 1] + c[1], i[:, 2] + c[2]] * w
        return o

    def mesh(s):
        """naive surface nets, vectorised"""
        if LO: s.d = s.d + F(.0035)
        d, n = s.d, s.n
        neg = d < 0
        C = [(a & 1, a >> 1 & 1, a >> 2 & 1) for a in range(8)]
        sl = lambda c: tuple(slice(c[i], n[i] - 1 + c[i]) for i in range(3))
        cnt = sum(neg[sl(c)].astype(np.int8) for c in C)
        act = np.argwhere((cnt > 0) & (cnt < 8))
        v = np.stack([d[act[:, 0] + c[0], act[:, 1] + c[1], act[:, 2] + c[2]] for c in C], 1)
        P, m = np.zeros((len(act), 3), F), np.zeros(len(act), F)
        for a in range(8):
            for b in range(3):
                if a >> b & 1:
                    continue
                e = a | 1 << b
                x = (v[:, a] < 0) != (v[:, e] < 0)
                t = np.where(x, v[:, a] / np.where(x, v[:, a] - v[:, e], 1), 0)
                for q in range(3):
                    P[:, q] += x * (C[a][q] + (t if q == b else 0))
                m += x
        P = s.lo + (act + P / m[:, None]) * s.h
        cid = np.full(tuple(n), -1, np.int32)
        cid[act[:, 0], act[:, 1], act[:, 2]] = np.arange(len(act))
        tris = []
        for ax in range(3):
            u, w = (ax + 1) % 3, (ax + 2) % 3
            A = [slice(None)] * 3
            B = [slice(None)] * 3
            A[ax], B[ax] = slice(0, n[ax] - 1), slice(1, n[ax])
            e = np.argwhere(neg[tuple(A)] != neg[tuple(B)])
            e = e[(e[:, u] > 0) & (e[:, w] > 0)]
            inside = neg[e[:, 0], e[:, 1], e[:, 2]]
            q = []
            for du, dw in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
                c = e.copy()
                c[:, u] += du
                c[:, w] += dw
                q.append(cid[c[:, 0], c[:, 1], c[:, 2]])
            q = np.stack(q, 1)
            ok = (q >= 0).all(1)
            q, inside = q[ok], inside[ok]
            q = np.where(inside[:, None], q, q[:, ::-1])
            tris += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
        T = np.concatenate(tris)
        g = np.gradient(d, s.h)
        N = np.stack([s.sample(c, P) for c in g], 1)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
        ao = np.ones(len(P), F)
        for r, w in ((.008, .30), (.02, .40), (.045, .45)):
            ao -= w * np.clip(1 - s.sample(d, P + N * r) / r, 0, 1)
        lap = sum(np.gradient(g[i], s.h, axis=i) for i in range(3))
        cv = np.clip(s.sample(lap, P) / 220 + .5, 0, 1)
        return Mesh(P, N, T, np.clip(ao, .06, 1), cv)


class Mesh:
    def __init__(s, P, N, T, ao=None, cv=None, reg=SKIN):
        s.P, s.N, s.T = P.astype(F), N.astype(F), T.astype(np.int32)
        k = len(P)
        s.ao = np.ones(k, F) if ao is None else ao
        s.cv = np.full(k, .5, F) if cv is None else cv
        s.reg = np.full(k, reg, F)
        s.B, s.W = np.zeros((k, 4), np.int32), np.tile(np.array([1, 0, 0, 0], F), (k, 1))

    def xf(s, R, t, flip=False):
        o = Mesh(s.P @ R.T + t, s.N @ R.T, s.T[:, ::-1] if flip else s.T, s.ao, s.cv)
        o.reg, o.B, o.W = s.reg.copy(), s.B.copy(), s.W.copy()
        return o

    def rig(s, bones, w):
        """bones: list, w: list of arrays -> top four"""
        w = np.stack(w, 1)
        b = np.array(bones)
        i = np.argsort(-w, 1)[:, :4]
        q = np.take_along_axis(w, i, 1)
        if q.shape[1] < 4:
            pad = 4 - q.shape[1]
            q, i = np.pad(q, ((0, 0), (0, pad))), np.pad(i, ((0, 0), (0, pad)))
        s.B, s.W = b[i].astype(np.int32), (q / np.maximum(q.sum(1, keepdims=True), 1e-9)).astype(F)
        return s


def write(name, parts, skinned=False):
    o, T = 0, []
    for p in parts:
        T.append(p.T + o)
        o += len(p.P)
    c = lambda k: np.concatenate([getattr(p, k) for p in parts])
    T = np.concatenate(T)[:, ::-1]   # Godot winds clockwise
    col = np.stack([c("ao"), c("reg") / 8, c("cv"), np.ones(o)], 1).astype(F)
    with open(os.path.join(OUT, name + ".bin"), "wb") as f:
        np.array([o, T.size, int(skinned)], np.int32).tofile(f)
        P, N = c("P"), c("N")
        A = np.where(np.abs(N[:, :1]) < .8, np.array([[1, 0, 0]], F), np.array([[0, 0, 1]], F))
        tn = A - N * (A * N).sum(1, keepdims=True)
        tn /= np.maximum(np.linalg.norm(tn, axis=1, keepdims=True), 1e-6)
        P.tofile(f); N.tofile(f); col.tofile(f); np.concatenate([tn, np.ones((o, 1), F)], 1).astype(F).tofile(f)
        if skinned:
            c("B").astype(np.int32).tofile(f); c("W").astype(F).tofile(f)
        T.astype(np.int32).tofile(f)
    print("mesh", name, o, "verts", len(T), "tris", flush=True)


def caps(items, h, k, pad=.012, fine=None):
    """smooth union of round cones: (a, b, ra, rb[, sz])"""
    A = np.array([c[0] for c in items] + [c[1] for c in items], F)
    r = max(max(c[2], c[3]) for c in items) + pad
    g = Grid(A.min(0) - r, A.max(0) + r, h)
    for c in items:
        g.add(g.cap(c[0], c[1], c[2], c[3], c[4] if len(c) > 4 else 1.), k)
    if fine:
        fine(g)
    return g.mesh()


# ------------------------------------------------------------------ the monster
DS, DC = np.sin(np.radians(40)), np.cos(np.radians(40))
SH, EL, WR = np.array([.185, 1.41, 0]), np.array([.371, 1.188, 0]), np.array([.538, .989, 0])


def seg(P, a, b, r):
    a, b = np.array(a, F), np.array(b, F)
    u = b - a
    t = np.clip(((P - a) @ u) / (u @ u), 0, 1)
    return np.maximum(np.linalg.norm(P - a - t[:, None] * u, axis=1) / r, .2) ** -7


def rig_body(m):
    P = m.P
    b, w = [0, 1, 2, 3], [seg(P, (-.05, .93, 0), (.05, .93, 0), .13), seg(P, (0, 1.06, 0), (0, 1.15, 0), .12),
                          np.maximum(seg(P, (0, 1.28, 0), (0, 1.43, 0), .15), seg(P, (-.12, 1.41, 0), (.12, 1.41, 0), .08)), seg(P, (0, 1.545, 0), (0, 1.62, 0), .055)]
    for s, o in ((1, 0), (-1, 3)):
        side = ss(-.012, .012, P[:, 0] * s)
        for bone, a, c, r in ((5, (.215, 1.375, 0), (.355, 1.207, 0), .05), (6, (.388, 1.168, 0), (.525, 1.004, 0), .04), (7, (.55, .975, 0), (.6, .92, 0), .035),
                              (11, (.10, .82, 0), (.104, .55, .01), .075), (12, (.105, .45, .01), (.11, .14, 0), .05), (13, (.11, .06, .01), (.115, .045, .15), .045)):
            b.append(bone + o)
            w.append(seg(P, (a[0] * s, a[1], a[2]), (c[0] * s, c[1], c[2]), r) * side)
    return m.rig(b, w)


def wasted(g):
    """a starved body: what every one of them has under its rags"""
    M = dict(mirror=True)
    c, e = g.cap, g.ell
    # trunk
    g.add(e((0, 1.292, -.002), (.142, .188, .102)), .02)
    g.add(c((-.115, 1.392, -.012), (.115, 1.392, -.012), .062, .062), .03)
    g.add(c((0, .985, -.016), (0, 1.16, -.012), .082, .090, .80), .045)
    g.add(e((0, .945, -.004), (.132, .082, .088)), .03)
    g.add(c((.045, .985, .058), (.132, 1.018, .004), .015, .017, **M), .022)          # iliac crest
    g.add(e((.064, .895, -.050), (.070, .078, .062), **M), .025)
    g.add(c((.018, 1.432, .058), (.168, 1.436, .012), .0098, .0105, **M), .010)        # collar bones
    g.sub(e((.085, 1.462, .040), (.050, .016, .024), **M), .016)                       # hollow above them
    g.add(e((.072, 1.350, .066), (.066, .046, .026), **M), .018)                       # wasted pecs
    g.add(e((.086, 1.335, -.082), (.056, .084, .022), **M), .014)                      # shoulder blades
    g.sub(c((0, 1.40, .118), (0, 1.20, .126), .020, .018), .022)
    g.sub(c((0, 1.44, -.128), (0, 1.0, -.118), .016, .018), .026)
    for i in range(15):
        y = 1.47 - i * .0335
        g.add(e((0, y, -.094 - .012 * np.sin((y - 1.0) * 6.2)), (.0105, .0118, .0125)), .009)      # vertebrae
    # ribs: slanted ridges over the cage, breaking off below the arch
    sl = g.y + g.z * .42 - g.ax * .10
    arch = 1.135 + g.ax * .10 + ss(.0, .11, g.z) * (.075 - g.ax * .75)
    rib = np.sin(sl * 2 * np.pi / .0315) * ss(1.36, 1.31, g.y) * ss(arch - .004, arch + .012, g.y) * ss(.16, .10, np.maximum(g.ax - .06, 0) * 1.2) * ss(.012, .035, g.ax)
    g.d = g.d - (rib * .0058).astype(F) * ss(.03, .0, np.abs(g.d))
    g.sub(e((0, 1.075, .092), (.085, .060, .030)), .03)                                 # sunken belly
    for y in (1.03, 1.075, 1.12):
        g.add(e((.024, y, .058), (.022, .018, .007), **M), .014)
    # neck
    g.add(c((0, 1.43, -.020), (0, 1.60, -.010), .043, .043), .03)
    g.add(c((.014, 1.432, .050), (.050, 1.590, -.012), .0085, .0125, **M), .010)
    g.add(c((0, 1.45, .026), (0, 1.555, .034), .0135, .0145), .010)
    g.add(c((.135, 1.425, -.024), (.022, 1.530, -.026), .025, .030, **M), .028)
    # arms: wasted muscle on long bones
    g.add(e((.187, 1.388, 0), (.045, .062, .046), **M), .022)
    g.add(c(SH - (0, .01, 0), EL, .032, .0245, **M), .018)
    g.add(c((.236, 1.352, .017), (.322, 1.250, .016), .0225, .0205, **M), .012)
    g.add(c((.238, 1.345, -.020), (.315, 1.252, -.020), .0225, .0180, **M), .012)
    g.add(e((.373, 1.184, -.010), (.027, .028, .027), **M), .012)
    g.add(c(EL, WR, .0235, .0175, **M), .012)
    g.add(c((.386, 1.178, .013), (.452, 1.094, .010), .0205, .0125, **M), .011)
    g.add(c((.392, 1.158, -.014), (.446, 1.090, -.010), .0190, .0120, **M), .011)
    g.add(c((.455, 1.092, .011), (.536, .994, .008), .0048, .0044, **M), .006)
    g.add(c((.455, 1.082, -.004), (.532, .990, -.006), .0046, .0042, **M), .006)
    # legs
    g.add(c((.098, .905, 0), (.105, .50, .008), .066, .036, **M), .024)
    g.add(c((.120, .82, .026), (.112, .60, .030), .040, .030, **M), .018)
    g.add(c((.082, .80, .030), (.094, .585, .028), .034, .026, **M), .014)
    g.add(c((.102, .80, -.030), (.104, .585, -.020), .040, .026, **M), .018)
    g.add(e((.105, .505, .040), (.029, .035, .020), **M), .010)
    g.add(c((.105, .49, .010), (.110, .09, -.008), .034, .0225, **M), .014)
    g.add(c((.094, .415, -.026), (.102, .315, -.022), .028, .020, **M), .012)
    g.add(c((.122, .400, -.024), (.117, .300, -.020), .026, .018, **M), .012)
    g.add(c((.105, .455, .036), (.109, .135, .014), .0105, .0095, **M), .010)
    g.add(e((.131, .098, -.008), (.0105, .014, .013), **M), .008)
    g.add(e((.089, .104, -.004), (.0105, .014, .013), **M), .008)
    g.add(c((.110, .20, -.034), (.110, .06, -.044), .0095, .0120, **M), .010)
    g.add(e((.110, .040, -.040), (.029, .038, .032), **M), .014)
    g.add(c((.110, .066, .002), (.117, .034, .100), .029, .0185, **M), .016)
    for i, (x, z, r) in enumerate(((.094, .158, .0125), (.108, .160, .0095), (.119, .154, .0088), (.129, .146, .0082), (.138, .134, .0078))):
        g.add(c((x + .002, .024, .090), (x, .0135, z), .0125, r, **M), .006)
        g.add(e((x, .019, z - .022), (r * 1.1, r * .9, r), **M), .005)


def torso():
    g = Grid((-.60, -.012, -.185), (.60, 1.56, .215), .0066)
    wasted(g)
    skin = g.d - g.noise(3.4, 1, .09, .012) * .0011 - g.noise(2.2, 2, .03, .013) * .00055
    # what is left of the clothes
    nz = g.noise(3.6, 3, .30, .04)
    hem = .27 + nz * .075 + ss(0, .1, g.x) * .16
    loose = ss(.62, .30, g.y) * .011
    trousers = np.maximum(np.abs(g.d - .0135 - loose - nz * .0014) - .0058, np.maximum(g.y - (1.0 + nz * .006), np.maximum(hem - g.y, g.ax - .24)))
    trousers = np.maximum(trousers, (nz - 1.75) * .02)
    folds = np.sin(g.y * 95 + g.z * 34 + nz * 2.4) * .0018
    jz = g.noise(3.5, 4, .34, .035)
    coat = np.maximum(np.abs(g.d - .0130 - jz * .0014) - .0056, np.maximum(1.02 + jz * .06 - g.y, g.y - 1.475))
    coat = np.maximum(coat, (.35 - jz - ss(-.05, .16, g.x) * 1.7 - ss(.02, -.06, g.z) * .5) * .03)
    coat = np.maximum(coat, np.abs(g.x) - (.285 + jz * .02))
    g.d = skin.astype(F) if LO else np.minimum(np.minimum(skin, trousers - folds), coat - folds)
    m = g.mesh()
    ds, dt, dc = g.sample(skin, m.P), g.sample(trousers, m.P), g.sample(coat, m.P)
    m.reg = np.where((dt < ds) & (dt < dc), CLOTH, np.where(dc < ds, RAG, SKIN)).astype(F)
    return rig_body(m)


def head():
    g = Grid((-.098, 1.485, -.122), (.098, 1.790, .122), .0031)
    M = dict(mirror=True)
    c, e = g.cap, g.ell
    g.add(e((0, 1.690, -.012), (.0735, .084, .093)), .02)
    g.add(e((0, 1.632, .026), (.055, .062, .056)), .025)
    g.add(c((.013, 1.668, .0815), (.043, 1.664, .066), .0100, .0095, **M), .010)          # brow
    g.sub(e((.084, 1.676, .040), (.018, .030, .032), **M), .016)                          # temples
    g.add(c((.040, 1.628, .068), (.068, 1.640, .012), .0095, .0080, **M), .010)            # cheekbone to ear
    g.add(c((.056, 1.632, .004), (.053, 1.578, .012), .0125, .0125, **M), .012)            # ramus
    g.add(c((.053, 1.574, .014), (.018, 1.540, .074), .0120, .0135, **M), .012)            # jaw line
    g.add(e((0, 1.538, .078), (.021, .0145, .0145)), .012)
    g.add(e((0, 1.560, .030), (.044, .026, .046)), .014)
    g.add(c((0, 1.60, .066), (0, 1.612, .070), .030, .028, .8), .014)
    g.sub(e((.058, 1.594, .046), (.0170, .026, .028), **M), .013)                          # hollow cheeks
    g.sub(e((.0315, 1.648, .0870), (.0195, .0165, .0215), **M), .008)                      # eye sockets
    lid = np.abs(e((.0315, 1.648, .0745), (.0172, .0168, .0168), **M)) - .0012
    g.add(np.maximum(lid, .0062 - np.abs(g.y - 1.6475) + (g.z < .07) * .1), .004)
    g.add(c((0, 1.660, .083), (0, 1.640, .094), .0068, .0075), .009)                       # what is left of the nose
    g.sub(np.maximum(c((.0055, 1.620, .098), (.0030, 1.637, .100), .0052, .0026, **M), -g.z + .06), .004)
    g.add(e((.0755, 1.642, -.010), (.0068, .025, .014), **M), .007)
    g.sub(e((.0800, 1.644, -.006), (.0045, .013, .007), **M), .004)
    g.add(c((0, 1.46, -.018), (0, 1.60, -.008), .044, .044), .02)
    g.add(c((.030, 1.50, .020), (.052, 1.592, -.012), .0100, .0125, **M), .010)
    # torn mouth: wide opening with a real cavity behind it
    n1 = g.noise(3.0, 11, .05, .008)
    mouth = np.maximum(e((0, 1.582 + 0, .064), (.0385, .0150, .050)) + n1 * .0007, -(g.z - .012))
    corner = np.maximum(c((.026, 1.584, .070), (.049, 1.592, .040), .0062, .0030, **M) + n1 * .0008, -(g.z - .020))
    g.sub(np.minimum(mouth, corner), .0035)
    a = np.arctan2(g.x, g.z - .040)
    R = np.sqrt((g.x / .031) ** 2 + ((g.z - .040) / .041) ** 2)
    for y, s in ((1.5965, 1), (1.5665, -1)):                                               # gums, scalloped between teeth
        gum = np.maximum(np.sqrt(((R - 1) * .034) ** 2 + (g.y - y) ** 2) - .0062 - np.cos(a * 17) * .0008, .042 - g.z)
        g.add(gum, .004)
    g.add(e((.002, 1.566, .052), (.0165, .0060, .030)), .005)                              # tongue
    for s in (1, -1):                                                                       # skin still bridging the split
        for x, y0, y1, z in ((.034, 1.598, 1.568, .066), (.040, 1.597, 1.573, .056), (.0445, 1.597, 1.578, .046)):
            g.add(c((s * x, y0, z), (s * (x - .002), y1, z + .003), .0024, .0021), .004)
    wr = np.sin(g.y * 720 + n1 * 1.6 + g.ax * 60) * ss(1.690, 1.715, g.y) * ss(.02, .06, g.z)
    g.d = g.d - (wr * .0006 + n1 * .0007 + g.noise(2.0, 12, .016, .0065) * .00035).astype(F)
    m = g.mesh()
    P = m.P
    j = ss(1.5835, 1.5795, P[:, 1]) * ss(-.030, .030, P[:, 2]) * ss(1.495, 1.530, P[:, 1])
    n = ss(1.55, 1.485, P[:, 1])
    m.rig([3, 4, 2], [(1 - j) * (1 - n), j * (1 - n), n])
    m.reg[:] = HEAD
    out = [m]
    r = np.random.default_rng(5)
    for y, bone, d in ((1.5945, 3, -1), (1.5690, 4, 1)):                                   # teeth
        for i in range(11):
            t = (i - 5) * .245 + r.normal(0, .03)
            if r.random() < .10:
                continue
            x, z = .0300 * np.sin(t), .040 + .0400 * np.cos(t)
            L = r.uniform(.0085, .0125) * (1.35 if abs(i - 5) in (2, 3) else 1)
            tip = np.array([x * 1.02 + r.normal(0, .0012), y + d * L, z + .002 + r.normal(0, .001)])
            q = caps([((x, y - d * .003, z), (x, y + d * L * .35, z + .0008), .0027, .0029), ((x, y + d * L * .35, z + .0008), tip, .0029, .0008)], .0014, .001, .004)
            q.reg[:] = TOOTH
            out.append(q.rig([bone], [np.ones(len(q.P))]))
    for s in (1, -1):
        q = caps([((s * .0315, 1.648, .0725), (s * .0315, 1.648, .0726), .0124, .0124)], .0026, .001, .006)
        q.reg[:] = EYE
        out.append(q.rig([3], [np.ones(len(q.P))]))
    return out


def hand_items(long=1.22):
    it = [((0, -.022, 0), (0, .02, 0), .019, .024, .66), ((-.016, .045, 0), (.018, .047, 0), .0205, .0215, .56)]
    claws = []
    for i, (x, y, L) in enumerate(((.030, .078, .070), (.010, .085, .079), (-.011, .081, .073), (-.030, .071, .058))):
        L *= long
        e = x * 1.42
        p1, p2, p3 = (x, y, 0), (e, y + L * .48, -.013 - i * .002), (e * 1.03, y + L * .84, -.036)
        it += [((x * .74, .030, .004), p1, .0082, .0092), (p1, p2, .0078, .0072), (p2, p3, .0068, .0056)]
        it += [(p1, (x, y + .0005, .0035), .0094, .0090), (p2, (p2[0], p2[1] + .0005, p2[2] + .002), .0083, .0080)]
        claws.append((p3, (e * 1.04, y + L * 1.00, -.060)))
    a, b, c = (.047, .042, -.012), (.060, .086, -.028), (.064, .112, -.046)
    it += [((.018, .008, 0), a, .0140, .0100), (a, b, .0092, .0070), (a, (.047, .0425, -.0085), .0108, .0105)]
    claws.append((b, c))
    return it, claws


def monster(name="monster"):
    parts = [torso()] + head()
    it, claws = hand_items()
    base = caps(it, .0026, .0065, fine=lambda g: setattr(g, "d", g.d - g.noise(2.8, 21, .03, .008) * .00025))
    base.reg[:] = HAND
    cl = []
    for a, b in claws:
        a, b = np.array(a), np.array(b)
        q = caps([(a - (b - a) * .25, a + (b - a) * .4, .0052, .0040), (a + (b - a) * .4, b, .0040, .0009)], .0018, .002, .004)
        q.reg[:] = CLAW
        cl.append(q)
    for s in (1, -1):
        Y, X = np.array([s * DS, -DC, 0]), np.array([0, 0, 1.])
        R = np.stack([X, Y, np.cross(X, Y) * s], 1)      # columns: thumb, fingers, back of hand
        t = np.array([s * WR[0], WR[1], 0]) + Y * .012
        for q in [base] + cl:
            o = q.xf(R, t, np.linalg.det(R) < 0)
            along = (o.P[:, 0] * s - WR[0]) * DS + (WR[1] - o.P[:, 1]) * DC
            k = ss(-.012, .018, along)
            parts.append(o.rig([7 if s > 0 else 10, 6 if s > 0 else 9], [k, 1 - k]))
    write(name, parts, True)


# ------------------------------------------------------------------ first person hands, in gun space (-z forward)
def hands():
    zc = lambda y: .022 - y * .30
    def finish(it, name, arm):
        def fine(g):
            n = g.noise(2.6, 31, .05, .007)
            g.d = g.d - n * .00028 - (np.sin(g.y * 420 + g.z * 260 + n) * .00045).astype(F)
        h = caps(it, .0024, .0058, fine=fine)
        h.reg[:] = HAND
        a, b = np.array(arm[0]), np.array(arm[1])
        u = (b - a) / np.linalg.norm(b - a)
        def cloth(g):
            t = (g.x - a[0]) * u[0] + (g.y - a[1]) * u[1] + (g.z - a[2]) * u[2]
            n = g.noise(3.2, 32, .12, .012)
            g.d = np.maximum(g.d - (np.sin(t * 150 + n * 1.5) * .0022 * ss(.0, .06, t) + n * .0016).astype(F), (.018 - t))
            g.d = smin(g.d, (np.sqrt(np.maximum(((g.x - a[0]) ** 2 + (g.y - a[1]) ** 2 + (g.z - a[2]) ** 2) - t * t, 0)) - .0385).astype(F) + np.maximum(np.abs(t - .026) - .012, 0) * 1.2, .004)
        s = caps([(a, b, .034, .050)], .0046, .01, .03, fine=cloth)
        s.reg[:] = CLOTH
        write(name, [h, s])
    # right hand round the grip, index finger on the trigger
    it = []
    for y in (-.024, -.045, -.0645):
        z = zc(y)
        K, A, B, C = (.0300, y + .004, z + .004), (.0225, y - .001, z - .036), (-.012, y - .003, z - .042), (-.0265, y - .002, z - .016)
        it += [(K, A, .0112, .0102), (A, B, .0102, .0092), (B, C, .0092, .0084), ((.020, -.050, .092), K, .0170, .0120)]
    it += [((.0295, .002, .014), (.0245, .004, -.026), .0110, .0098), ((.0245, .004, -.026), (.0125, -.004, -.045), .0096, .0086), ((.0125, -.004, -.045), (-.003, -.0085, -.0445), .0086, .0078),
           ((.020, -.050, .092), (.0290, .000, .016), .0170, .0125), ((.020, -.052, .094), (.004, -.066, .070), .0195, .0170),
           ((.017, -.014, .062), (-.004, .012, .058), .0145, .0125), ((-.004, .012, .058), (-.0215, .0165, .026), .0118, .0102), ((-.0215, .0165, .026), (-.0225, .0185, -.004), .0102, .0088)]
    finish(it, "hand_r", ((.020, -.056, .100), (.088, -.215, .360)))
    # left hand wrapped over it
    it = []
    for y in (-.012, -.0335, -.0545, -.0735):
        z = zc(y)
        K, A, B, C = (-.0430, y, z + .002), (-.0330, y - .002, z - .050), (.0060, y - .004, z - .0595), (.0345, y - .002, z - .040)
        it += [(K, A, .0112, .0102), (A, B, .0102, .0094), (B, C, .0094, .0084), ((-.0450, -.066, .088), K, .0165, .0120)]
    it += [((-.0440, -.066, .088), (-.0400, -.012, .044), .0180, .0140), ((-.0400, -.012, .044), (-.0345, .0110, .010), .0130, .0112), ((-.0345, .0110, .010), (-.0305, .0160, -.036), .0110, .0092)]
    finish(it, "hand_l", ((-.046, -.074, .096), (-.180, -.225, .330)))


# ------------------------------------------------------------------ gore
def _spine(g, at, up, n, bend=0.):
    """a run of vertebrae from at, one every 24 mm"""
    for i in range(n):
        c = np.array(at, float) + np.array((0, up * .024 * i, bend * (.024 * i) ** 2))
        k = 1 - i * .035
        g.add(g.ell(c, (.0165 * k, .0098, .0135 * k)), .003)
        g.add(g.cap(c + (0, 0, -.010), c + (0, -.008 * up, -.034 * k), .0060 * k, .0036 * k), .004)
        for sx in (1, -1): g.add(g.cap(c + (sx * .008, 0, -.010), c + (sx * .030 * k, .002, -.016), .0050 * k, .0032 * k), .004)


def gore():
    for i in range(4):                      # torn meat
        g = Grid((-.05, -.05, -.05), (.05, .05, .05), .0024)
        r = np.random.default_rng(40 + i)
        for _ in range(7):
            c = r.normal(0, .010, 3)
            g.add(g.ell(c, r.uniform(.007, .019, 3)), .008)
        n = g.noise(2.8, 50 + i, .03, .005)
        g.d = g.d - n * .0022 - (np.sin(g.x * 700 + n * 2) * .0007).astype(F)
        m = g.mesh()
        write(f"gib{i}", [m])
    for i in range(3):                      # skull shards: curved plates
        g = Grid((-.045, -.045, -.045), (.045, .045, .045), .0018)
        n = g.noise(3., 60 + i, .06, .006)
        q = np.sqrt(g.x ** 2 + (g.y + .062) ** 2 + g.z ** 2)
        g.d = np.maximum(np.abs(q - .066) - .0028, np.sqrt(g.x ** 2 + g.z ** 2) + n * .008 - .020).astype(F)
        g.d = smin(g.d, (np.maximum(np.abs(q - .0605) - .003, np.sqrt(g.x ** 2 + g.z ** 2) + n * .009 - .015)).astype(F), .003)
        m = g.mesh()
        m.reg = np.where(np.sqrt(m.P[:, 0] ** 2 + (m.P[:, 1] + .062) ** 2 + m.P[:, 2] ** 2) > .0632, TOOTH, SKIN).astype(F)
        write(f"shard{i}", [m])
    r = np.random.default_rng(77)
    g = Grid((-.085, -.040, -.085), (.085, .110, .085), .0024)      # stump: ragged muscle round a long snapped bone, +y outward
    rr = np.sqrt(g.x ** 2 + g.z ** 2)
    a = np.arctan2(g.z, g.x)
    n, n2 = g.noise(2.8, 70, .05, .006), g.noise(2., 71, .02, .005)
    top = .004 + .012 * np.sin(a * 3 + 1) * ss(.0, .04, rr) + n * .0042 + np.sin(a * 23 + n * 2) * .0016
    g.d = np.maximum(np.maximum(rr - (.047 + .004 * np.sin(a * 2 + 2) + n * .0018), g.y - top), -.034 - g.y).astype(F)
    for q in range(6):
        t = q * 1.05 + .4
        g.add(g.ell((np.cos(t) * .026, .004, np.sin(t) * .026), (.0135, .0125, .0125)) + n2 * .0012, .005)
    for q in range(11):                     # torn strips of muscle and skin
        t = q * .571 + r.normal(0, .12); R0 = r.uniform(.026, .043); p = np.array((np.cos(t) * R0, 0, np.sin(t) * R0)); w = r.uniform(.0035, .0075); L = r.uniform(.030, .080)
        for k in range(4):
            p2 = p + np.array((np.cos(t) * .30 * k * .3 + r.normal(0, .18), 1, np.sin(t) * .30 * k * .3 + r.normal(0, .18))) * L / 4
            g.add(g.cap(p, p2, w * (1 - k * .19), w * (.81 - k * .19)) + n2 * .0007, .004); p = p2
    bx, bz = g.x - .002 - np.maximum(g.y, 0) * .10, g.z + .001
    rb = np.sqrt(bx ** 2 + bz ** 2)
    bone = np.maximum(rb - .0128 - np.maximum(0, .012 - g.y) * .1 - ss(.055, .085, g.y) * .002, g.y - (.066 + .020 * np.sin(a * 1.0 + .6) + .007 * np.sin(a * 3) + .004 * np.sin(a * 7) + n2 * .0014))
    bone = np.maximum(bone, -np.maximum(rb - .0070, .030 - g.y)).astype(F)
    skin = g.d.copy()
    g.d = np.minimum(skin, bone)
    m = g.mesh()
    m.reg = np.where(g.sample(bone, m.P) < g.sample(skin, m.P), TOOTH, SKIN).astype(F)
    write("stump", [m])
    g = Grid((-.165, -.045, -.125), (.165, .115, .135), .0030)      # a body torn in half: organs in front, spine behind, +y outward
    n, n2 = g.noise(2.8, 72, .06, .008), g.noise(2.2, 73, .025, .006)
    er = np.sqrt((g.x / 1.42) ** 2 + (g.z / .98) ** 2)
    a = np.arctan2(g.z, g.x)
    g.d = np.maximum(np.maximum(er - (.080 + n * .0022), g.y - (.002 + n * .006 + np.sin(a * 19 + n * 2) * .003 * ss(.05, .08, er))), -.038 - g.y).astype(F)
    for q in range(26):
        x, z = r.uniform(-.080, .080), r.uniform(-.030, .062); w = r.uniform(.014, .024)
        if (x / 1.42) ** 2 + z ** 2 < .068 ** 2: g.add(g.ell((x, .004, z), (w * 1.2, w * .9, w)) + n2 * .0015, .006)
    for q in range(7):                      # loops of gut
        x, z = -.055 + q * .018, .030 + .012 * np.sin(q * 2.); prev = np.array((x, .004, z))
        for k in range(1, 6):
            t = k / 5 * np.pi; p = np.array((x + .030 * (1 - np.cos(t)) * .5, .004 + .030 * np.sin(t), z + .016 * np.sin(t * 1.3 + q)))
            g.add(g.cap(prev, p, .0095, .0095) + n2 * .0005, .0025); prev = p
    for q in range(18):
        t = q * .349 + r.normal(0, .1); p = np.array((np.cos(t) * .108, 0, np.sin(t) * .074)); w, L = r.uniform(.004, .009), r.uniform(.025, .085)
        for k in range(4):
            p2 = p + np.array((np.cos(t) * .1 * k + r.normal(0, .22), 1, np.sin(t) * .1 * k + r.normal(0, .22))) * L / 4
            g.add(g.cap(p, p2, w * (1 - k * .19), w * (.81 - k * .19)) + n2 * .0008, .005); p = p2
    skin = g.d.copy()
    g.d = np.full_like(skin, 9)
    _spine(g, (0, -.02, -.046), 1, 4)
    bone = g.d + n2 * .0006
    g.d = np.minimum(skin, bone)
    m = g.mesh()
    m.reg = np.where(g.sample(bone, m.P) < g.sample(skin, m.P), TOOTH, SKIN).astype(F)
    write("waist", [m])
    g = Grid((-.045, -.250, -.060), (.045, .030, .050), .0022)      # what comes away with a head
    n2 = g.noise(2.2, 74, .025, .006)
    _spine(g, (0, .010, 0), -1, 9, .30)
    bone = (g.d + n2 * .0007).astype(F)
    g.d = np.full_like(bone, 9)
    for q in range(9):
        t = q * .7; p = np.array((np.cos(t) * .016, .010, np.sin(t) * .016)); L = r.uniform(.06, .20)
        for k in range(5):
            p2 = p + np.array((r.normal(0, .16), -1, r.normal(0, .16))) * L / 5
            g.add(g.cap(p, p2, .0048 * (1 - k * .14), .0048 * (.86 - k * .14)) + n2 * .0006, .004); p = p2
    skin = g.d.copy()
    g.d = np.minimum(skin, bone)
    m = g.mesh()
    m.reg = np.where(g.sample(bone, m.P) < g.sample(skin, m.P), TOOTH, SKIN).astype(F)
    write("spine", [m])
    g = Grid((-.026, -.040, -.026), (.026, .040, .026), .0018)       # one link of gut
    n = g.noise(2.8, 80, .03, .006)
    g.add(g.cap((0, -.022, 0), (0, .022, 0), .0125, .0125) - (np.sin(g.y * 330 + n) * .0011).astype(F) - n * .0007)
    write("gut", [g.mesh()])


def shadow():
    global LO
    LO = 1
    monster("monster_lo")
    LO = 0


if __name__ == "__main__":
    t = time.time()
    for w in sys.argv[sys.argv.index("--") + 1:]:
        globals()[w]()
    print("SCULPT DONE %.1fs" % (time.time() - t), flush=True)
