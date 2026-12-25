"""The others: nurse, patient and brute, and the people all of them really are. blender -b -P tools/bodies.py -- nurse man_crew ... [lo]
Same bones and same .bin format as the monster in sculpt.py. For the man_ meshes the region code is code / 4, read back as COLOR.g * 32."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import sculpt as sc
from sculpt import Grid, Mesh, F, ss, smin, smax, caps, wasted, rig_body, hand_items, write, seg, DS, DC, SH, EL, WR, SKIN, HEAD, HAND, EYE, TOOTH, CLOTH, CLAW, RAG

M = dict(mirror=True)
# regions of the people
BARE, FACE, GLOVE, JACKET, TROUSERS, RUBBER, HELMET, GLASS, MASK, FILTER, STRAP, HAIR, SCRUBS, PAPER, SHOE, GOWN, HOOD, WINDOW, TANK, HOSE, CARD, NEEDLE, EYEBALL, BRIM = range(24)


# ------------------------------------------------------------------ shapes
def cyl(g, a, b, r, rnd=0.):
    a, b = np.array(a, F), np.array(b, F); u = b - a; L = np.linalg.norm(u); u = u / L
    px, py, pz = g.x - a[0], g.y - a[1], g.z - a[2]; t = px * u[0] + py * u[1] + pz * u[2]
    q = np.sqrt(np.maximum(px * px + py * py + pz * pz - t * t, 0)) - r + rnd; h = np.maximum(-t, t - L) + rnd
    return np.sqrt(np.maximum(q, 0) ** 2 + np.maximum(h, 0) ** 2) + np.minimum(np.maximum(q, h), 0) - rnd


def box(g, c, s, r=.003, mirror=False):
    q = [np.abs((g.ax if mirror else g.x) - c[0]) - s[0] + r, np.abs(g.y - c[1]) - s[1] + r, np.abs(g.z - c[2]) - s[2] + r]
    return np.sqrt(np.maximum(q[0], 0) ** 2 + np.maximum(q[1], 0) ** 2 + np.maximum(q[2], 0) ** 2) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


def anoise(g, beta, seed, lo, hi, an=(1, 1, 1)):
    """noise stretched along the axes whose factor is above 1; waves in metres"""
    r = np.random.default_rng(seed)
    f = np.fft.rfftn(r.standard_normal(tuple(g.n)).astype(F))
    k = np.sqrt((an[0] * np.fft.fftfreq(g.n[0], g.h)[:, None, None]) ** 2 + (an[1] * np.fft.fftfreq(g.n[1], g.h)[None, :, None]) ** 2 + (an[2] * np.fft.rfftfreq(g.n[2], g.h)[None, None, :]) ** 2)
    k[0, 0, 0] = 1
    q = np.fft.irfftn(f * k ** (-beta / 2) * (k >= 1 / lo) * (k <= 1 / hi), s=tuple(g.n), axes=(0, 1, 2))
    return (q / q.std()).astype(F)


def ridge(n, w=1.):
    return 1 - np.minimum(np.abs(n) * w, 1)


def folds(g, seed, an=(1, 2.2, 1), k=1.):
    """what cloth does: broad soft bulges, and a few long creases that run mostly down"""
    return anoise(g, 3.8, seed, .40, .07) * .0036 + (ridge(anoise(g, 3.4, seed + 50, .26, .042, an), 1.6) ** 2 * .0090 - .0030 + ridge(anoise(g, 3.2, seed + 51, .12, .030, an), 2.2) ** 2 * .0026) * k


def spline(pts, n):
    P = [np.array(p, float) for p in pts]; P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]; out = []
    for i in range(1, len(P) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = P[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [P[-2]]


def tube(g, pts, r0, r1, k=.004, ring=0.):
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        t = i / (len(pts) - 1); r = r0 + (r1 - r0) * t + (ring if i % 2 else 0); g.add(g.cap(a, b, r, r), k)


def done(g, reg, bone=None, human=True):
    m = g.mesh(); m.reg[:] = reg / 4 if human else reg
    return rig_body(m) if bone is None else m.rig([bone], [np.ones(len(m.P))])


def along(g):  # distance past the wrist, down the arm
    return (g.ax - WR[0]) * DS + (WR[1] - g.y) * DC


# ------------------------------------------------------------------ a healthy adult
def figure(g, b=1., hip=1., sh=1.):
    c, e = g.cap, g.ell
    g.add(e((0, 1.295, -.004), (.158 * b * sh, .200, .112 * b)), .02)
    g.add(c((-.130 * sh, 1.402, -.010), (.130 * sh, 1.402, -.010), .064 * b, .064 * b), .03)
    g.add(c((0, .985, -.010), (0, 1.170, -.008), .110 * b * hip, .120 * b, .80), .05)
    g.add(e((0, .930, -.004), (.156 * hip * b, .098, .106 * b)), .03)
    g.add(e((.070, .885, -.046), (.084 * hip, .088, .070 * b), **M), .03)
    g.add(c((0, 1.42, -.018), (0, 1.60, -.008), .052 * min(b, 1.15), .049 * min(b, 1.15)), .03)
    g.add(e((.190, 1.385, 0), (.054 * b, .068, .055 * b), **M), .02)
    g.add(c(SH - (0, .01, 0), EL, .045 * b, .037 * b, **M), .018)
    g.add(c(EL, WR, .038 * b, .025 * b, **M), .012)
    g.add(c((.400, 1.155, 0), (.455, 1.088, 0), .040 * b, .032 * b, **M), .02)
    g.add(c((.100, .900, 0), (.105, .50, .008), .083 * b * hip, .051 * b, **M), .024)
    g.add(c((.105, .50, .010), (.110, .09, -.008), .049 * b, .033 * b, **M), .014)
    g.add(e((.108, .365, -.026), (.043 * b, .085, .036 * b), **M), .02)


def feet(g, r=1., toes=True):
    g.add(g.cap((.110, .30, -.006), (.110, .085, -.008), .040 * r, .031 * r, **M), .01)
    g.add(g.ell((.110, .040, -.040), (.031 * r, .038, .034 * r), **M), .014)
    g.add(g.cap((.110, .070, .002), (.118, .034, .100), .032 * r, .022 * r, **M), .016)
    g.add(g.cap((.112, .040, .060), (.112, .032, -.030), .028 * r, .028 * r, **M), .016)
    if toes:
        for i, (x, z, w) in enumerate(((.095, .158, .0135), (.110, .160, .0105), (.121, .154, .0098), (.131, .146, .0092), (.140, .134, .0086))):
            g.add(g.cap((x + .002, .024, .090), (x, .0135, z), .0135, w, **M), .007)


def jacket(b=1., off=.020, hem=.915, reg=JACKET, h=.0072, fold=1., cuff=.006, collar=True, gear=True, hip=1., sh=1., loose=0., tall=0.):
    g = Grid((-.64, hem - .04, -.27), (.64, 1.56, .28), h)
    figure(g, b, hip, sh)
    if loose: g.add(g.cap((0, .86, -.004), (0, 1.26, -.002), .118 * loose, .112 * loose, .82), .06); g.add(g.ell((0, 1.05, -.004), (.158 * loose, .30, .108 * loose)), .05)
    big, cr, fo = anoise(g, 3.8, 5, .40, .07), anoise(g, 3.4, 6, .20, .040, (1, 1.9, 1)), folds(g, 5, (1, 2.2, 1), fold)
    al, arm = along(g), ss(.17, .27, g.ax)
    elbow = np.exp(-((al + .26) / .085) ** 2) * arm
    waist = np.exp(-((g.y - (hem + .13)) / .075) ** 2) * (1 - arm)
    d = g.d - off - fo
    d = d - np.sin(al * 150 + cr * 1.5) * elbow * .0036 * fold - np.sin(g.y * 90 + cr * 1.7 + g.x * 9) * waist * .0036 * fold
    d = d - ss(hem + .14, hem, g.y) * (.012 if hem > .85 or loose else .022) * (1 - arm) - ss(-.08, -.01, al) * arm * .003
    if gear:
        front = ss(0, .04, g.z)
        d = d - .0035 * ss(.021, .018, g.ax) * front + .004 * ss(.0045, .0020, g.ax) * front                     # flap and zip
        px = lambda x, y, w, t: ss(w, w - .006, np.abs(g.ax - x)) * ss(t, t - .006, np.abs(g.y - y)) * front
        d = d - .0065 * px(.088, 1.295, .050, .052) - .0040 * px(.088, 1.335, .052, .016) - .0070 * px(.100, hem + .085, .060, .062) - .0040 * px(.100, hem + .135, .062, .017)
        d = d - .0013 * (np.abs(g.y - 1.10) < .026) * (1 - arm) - .0013 * ((np.abs(al + .37) < .024) | (np.abs(al + .12) < .024)) * arm                 # reflective bands
    d = np.maximum(d, np.maximum(hem + big * .004 - g.y, np.minimum(al - cuff, g.ax - .215)))
    top = 1.470 + .010 * ss(.05, .0, g.z)
    d = smax(d, (g.y - top).astype(F), .012)
    if collar:
        rad = np.sqrt(g.x ** 2 + ((g.z + .012) / 1.08) ** 2)
        co = np.maximum(np.abs(rad - (.071 * max(b, 1.) + (g.y - 1.47) * .20)) - .0085, np.abs(g.y - 1.485 - tall / 2) - .040 - tall / 2)
        d = smin(d, np.maximum(co, (.010 - g.ax) * (g.z > 0)).astype(F), .010)
    g.d = d.astype(F)
    return done(g, reg)


def trousers(b=1., off=.013, hem=.105, top=1.0, reg=TROUSERS, h=.0076, fold=1., cargo=True, hip=1.):
    g = Grid((-.27, hem - .02, -.20), (.27, top + .02, .20), h)
    figure(g, b, hip)
    big, cr = anoise(g, 3.8, 7, .40, .07), anoise(g, 3.4, 8, .18, .036, (1, 1.8, 1))
    knee, ank = np.exp(-((g.y - .50) / .08) ** 2), ss(.33, .14, g.y)
    d = g.d - off - folds(g, 7, (1, 2.4, 1), fold) - ss(.75, .30, g.y) * .010
    d = d - np.sin(g.y * 100 + cr * 1.7 + g.z * 22) * (knee * .0034 + ank * .0050) * fold
    d = d - .0018 * ss(.004, .0015, np.abs(np.abs(g.z) - .002)) * (g.ax > .13)                                                                       # side seam
    if cargo: d = d - .0080 * ss(.075, .067, np.abs(g.y - .665)) * ss(.062, .055, np.abs(g.z)) * (g.ax > .150) - .0035 * ss(.018, .014, np.abs(g.y - .725)) * ss(.064, .058, np.abs(g.z)) * (g.ax > .150)
    g.d = np.maximum(d, np.maximum(hem + big * .003 - g.y, g.y - top)).astype(F)
    return done(g, reg)


def boots(r=1., top=.27, reg=RUBBER, h=.0052):
    g = Grid((-.21, -.012, -.105), (.21, top + .02, .20), h)
    n = anoise(g, 3.0, 9, .10, .015)
    g.add(g.cap((.109, top, -.006), (.110, .095, -.008), .057 * r, .046 * r, **M), .012)
    g.add(g.cap((.110, .058, -.034), (.121, .050, .112), .043 * r, .042 * r, **M), .02)
    g.add(g.cap((.110, .10, .015), (.118, .062, .090), .042 * r, .036 * r, **M), .02)
    lace = np.sin(g.y * 330) * ss(.05, .02, np.abs(g.ax - .112)) * ss(.02, .05, g.z) * ss(.05, .08, g.y)
    d = g.d - n * .0010 - lace * .0016 - .0020 * ss(.004, .001, np.abs(g.y - (.060 + np.abs(g.z - .13) * .35))) * (g.z > .06)
    sole = np.maximum(d - .0045, np.maximum(g.y - .030, -.001 - g.y)) - (np.sin(g.z * 420) * .0012 * (g.y < .020)).astype(F)
    g.d = np.minimum(np.maximum(d, np.maximum(.012 - g.y, g.y - top)), sole).astype(F)
    return done(g, reg)


def hands(reg, thick=0., long=.98, cuff=False, h=.0030, wide=1., bones=True, human=True):
    it, _ = hand_items(long)
    it = [(a, b, ra + thick, rb + thick, *k) for a, b, ra, rb, *k in it]
    for x, y, L in ((.030, .078, .070), (.010, .085, .079), (-.011, .081, .073), (-.030, .071, .058)):
        L *= long; e = x * 1.42; it.append(((e * 1.03, y + L * .84, -.036), (e * 1.04, y + L * .98, -.049), .0057 + thick, .0050 + thick))
    it.append(((.060, .086, -.028), (.064, .108, -.042), .0070 + thick, .0058 + thick))
    it.append(((0, -.062, 0), (0, -.004, .001), .030 + thick, .0265 + thick, .85) if cuff else ((0, -.060, 0), (0, .004, 0), .0232 + thick, .0212 + thick, .86))
    it.append(((-.018, .030, -.004), (.020, .034, -.004), .0170 + thick, .0170 + thick, .75))
    def fine(g): g.d = g.d - g.noise(2.8, 21, .03, .008) * (.0004 if not cuff else .0005)
    base = caps([((a[0] * wide, a[1], a[2]), (b[0] * wide, b[1], b[2]), *r) for a, b, *r in it], h, .0065, fine=fine)
    base.reg[:] = reg / 4 if human else reg
    return [place(base, s) for s in (1, -1)]


def place(q, s):  # hand space -> the end of an arm; s = 1 left, -1 right
    Y, X = np.array([s * DS, -DC, 0]), np.array([0, 0, 1.])
    R = np.stack([X, Y, np.cross(X, Y) * s], 1)
    o = q.xf(R, np.array([s * WR[0], WR[1], 0]) + Y * .012, np.linalg.det(R) < 0)
    k = ss(-.012, .018, (o.P[:, 0] * s - WR[0]) * DS + (WR[1] - o.P[:, 1]) * DC)
    return o.rig([7 if s > 0 else 10, 6 if s > 0 else 9], [k, 1 - k])


def face(eyes=False):
    g = Grid((-.105, 1.47, -.120), (.105, 1.80, .125), .0040)
    c, e = g.cap, g.ell
    g.add(e((0, 1.690, -.012), (.0755, .094, .094)), .02)
    g.add(e((0, 1.632, .024), (.058, .064, .060)), .025)
    g.add(c((.013, 1.668, .0815), (.043, 1.665, .066), .0100, .0095, **M), .012)
    g.add(c((.040, 1.626, .066), (.066, 1.640, .012), .0110, .0100, **M), .014)
    g.add(c((.053, 1.580, .014), (.018, 1.544, .070), .0160, .0170, **M), .018)
    g.add(e((0, 1.541, .074), (.022, .0165, .0165)), .014)
    g.add(e((0, 1.590, .062), (.034, .024, .030)), .016)
    g.add(c((0, 1.666, .084), (0, 1.628, .102), .0070, .0100), .010); g.add(e((.0105, 1.624, .093), (.0080, .0070, .0090), **M), .006)
    g.add(e((0, 1.594, .089), (.021, .0050, .0085)), .005); g.add(e((0, 1.583, .087), (.018, .0055, .0085)), .005)
    g.sub(e((.0315, 1.650, .0890), (.0165, .0110, .0145), **M), .010)
    lid = e((.0315, 1.650, .0722), (.0150, .0140, .0140), **M)
    if eyes: lid = np.maximum(lid, .0026 - np.abs(g.y - 1.6480))
    else: lid = lid + .0010 * np.exp(-((g.y - 1.6455) / .0012) ** 2)
    g.add(lid, .004); g.add(e((.034, 1.622, .062), (.020, .018, .018), **M), .016)
    g.add(e((.0775, 1.642, -.010), (.0075, .030, .017), **M), .007); g.sub(e((.0830, 1.645, -.006), (.0050, .017, .009), **M), .004)
    g.add(c((0, 1.46, -.018), (0, 1.60, -.008), .052, .050), .02)
    g.d = g.d - (g.noise(2.2, 12, .02, .009) * .00035).astype(F)
    m = g.mesh(); m.reg[:] = FACE / 4; n = ss(1.55, 1.485, m.P[:, 1])
    out = [m.rig([3, 2], [1 - n, n])]
    if eyes:
        g = Grid((-.06, 1.63, .05), (.06, 1.67, .10), .0022); g.add(g.ell((.0315, 1.650, .0715), (.0128, .0128, .0128), **M), .001); out.append(done(g, EYEBALL, 3))
    return out


# ------------------------------------------------------------------ what they wear on their heads
def respirator():
    g = Grid((-.095, 1.52, .0), (.095, 1.665, .165), .0030)
    g.add(g.ell((0, 1.592, .070), (.049, .050, .050)), .01); g.add(g.cap((0, 1.635, .093), (0, 1.600, .110), .016, .022), .02); g.add(g.cap((0, 1.560, .100), (0, 1.578, .108), .021, .022), .012)
    g.add(cyl(g, (.028, 1.586, .096), (.050, 1.581, .110), .024, .003) if False else g.cap((.022, 1.586, .098), (.046, 1.580, .108), .020, .021, **M), .010)
    g.d = np.maximum(g.d - (np.abs(np.sin(g.y * 260)) * .0010 * (g.ax < .012)).astype(F), .018 - g.z).astype(F)
    out = [done(g, MASK, 3)]
    for s in (1, -1):
        d = np.array((s * .70, -.12, .70)); d /= np.linalg.norm(d); a = np.array((s * .052, 1.579, .110))
        g = Grid(a - .058, a + .072, .0030); g.add(cyl(g, a, a + d * .023, .0365, .006), .001)
        t = (g.x - a[0]) * d[0] + (g.y - a[1]) * d[1] + (g.z - a[2]) * d[2]; q = np.sqrt(np.maximum((g.x - a[0]) ** 2 + (g.y - a[1]) ** 2 + (g.z - a[2]) ** 2 - t * t, 0))
        g.d = (g.d + (np.sin(q * 620) * .0010 * (t > .018)).astype(F)); out.append(done(g, FILTER, 3))
    g = Grid((-.022, 1.545, .100), (.022, 1.590, .150), .0026); g.add(cyl(g, (0, 1.566, .112), (0, 1.560, .134), .0165, .004), .001); g.d = g.d + (np.sin(g.y * 900) * .0008 * (g.z > .125)).astype(F); out.append(done(g, RUBBER, 3))
    g = Grid((-.098, 1.56, -.115), (.098, 1.66, .115), .0040)                                                                                        # head straps
    for y0, y1 in ((1.612, 1.640), (1.572, 1.590)):
        r = np.sqrt((g.x / .083) ** 2 + ((g.z + .010) / .102) ** 2); y = y0 + (y1 - y0) * ss(.07, -.09, g.z)
        g.add(np.maximum(np.maximum(np.abs(r - 1) * .083 - .0030, np.abs(g.y - y) - .0075), g.z - .072), .001)
    return out + [done(g, STRAP, 3)]


def goggles():
    g = Grid((-.100, 1.610, -.120), (.100, 1.700, .125), .0032)
    f = g.ell((0, 1.655, .040), (.088, .040, .074)); inner = (np.sqrt((g.x / .0735) ** 2 + ((g.y - 1.655) / .0275) ** 2) - 1) * .034
    g.d = np.maximum(np.maximum(f, .046 - g.z), -np.maximum(inner, .060 - g.z)).astype(F)
    r = np.sqrt((g.x / .086) ** 2 + ((g.z + .010) / .106) ** 2)
    g.add(np.maximum(np.maximum(np.abs(r - 1) * .086 - .0028, np.abs(g.y - 1.658) - .0140), g.z - .060), .003)
    out = [done(g, MASK, 3)]
    g = Grid((-.092, 1.615, .040), (.092, 1.695, .125), .0032); g.d = np.maximum(g.ell((0, 1.655, .040), (.0820, .0350, .0680)), .060 - g.z).astype(F); out.append(done(g, GLASS, 3))
    return out


def helmet():
    g = Grid((-.130, 1.640, -.160), (.130, 1.840, .170), .0040)
    tilt = 1.690 - (g.z - .0) * .05
    sh = np.maximum(g.ell((0, 1.708, -.010), (.1030, .1080, .1250)), tilt - g.y)
    sh = np.maximum(sh, -np.maximum(g.ell((0, 1.700, -.010), (.0950, .1000, .1160)), g.y - 1.80))
    g.d = sh.astype(F)
    g.add(np.maximum(g.ell((0, 1.692, .012), (.1120, .0085, .1440)), -g.ell((0, 1.690, -.010), (.0960, .05, .1160))), .008)
    g.add(g.cap((0, 1.812, .040), (0, 1.812, -.070), .0130, .0130), .014); g.add(g.cap((.045, 1.798, .035), (.045, 1.798, -.065), .0080, .0080, **M), .012)
    g.d = np.maximum(g.d, -box(g, (.046, 1.779, -.012), (.006, .02, .030), .003, True)).astype(F)
    out = [done(g, HELMET, 3)]
    g = Grid((-.032, 1.70, .095), (.032, 1.768, .165), .0028); g.add(cyl(g, (0, 1.735, .104), (0, 1.732, .140), .0215, .004), .004); g.add(box(g, (0, 1.735, .108), (.029, .020, .010)), .004); out.append(done(g, RUBBER, 3))
    g = Grid((-.024, 1.712, .125), (.024, 1.756, .155), .0024); g.add(cyl(g, (0, 1.733, .134), (0, 1.732, .1425), .0165, .002), .001); out.append(done(g, GLASS, 3))
    g = Grid((-.095, 1.510, -.02), (.095, 1.71, .100), .0036)                                                                                        # chin strap
    tube(g, spline([(.080, 1.700, .010), (.078, 1.62, .018), (.060, 1.555, .040), (0, 1.522, .066), (-.060, 1.555, .040), (-.078, 1.62, .018), (-.080, 1.700, .010)], 5), .0042, .0042, .002); out.append(done(g, STRAP, 3))
    return out


def man_crew():
    out = [jacket(1.02), trousers(1.0), boots()] + hands(GLOVE, .0026, .97, True, .0028, 1.02) + face() + respirator() + goggles() + helmet()
    g = Grid((-.075, 1.18, .095), (.03, 1.40, .215), .0032)                                                                                          # radio on the chest: this one works
    g.add(box(g, (-.040, 1.262, .150), (.026, .045, .015), .005), .002); g.add(g.cap((-.054, 1.31, .150), (-.056, 1.385, .146), .0055, .0040), .002); g.add(cyl(g, (-.030, 1.305, .150), (-.030, 1.320, .150), .0075, .002), .002)
    out.append(done(g, RUBBER, 2))
    return out


def open_face(h=.0022):
    """a whole face, for somebody who wears no mask"""
    g = Grid((-.100, 1.45, -.118), (.100, 1.80, .122), h); c, e = g.cap, g.ell
    g.add(e((0, 1.690, -.014), (.0745, .092, .092)), .02)
    g.add(e((0, 1.634, .018), (.0590, .072, .0655)), .030)                                                       # the face as one mass
    g.add(e((0, 1.586, .026), (.0405, .0400, .0500)), .030); g.add(e((0, 1.5505, .0620), (.0150, .0120, .0140)), .022); g.add(e((0, 1.6120, .0560), (.0400, .0280, .0300)), .024)  # jaw, chin
    g.add(c((.0430, 1.5880, .0020), (.0140, 1.5500, .0540), .0080, .0080, **M), .030)
    g.add(e((.0390, 1.6290, .0560), (.0190, .0130, .0180), **M), .024)                                           # cheekbones
    g.add(c((.0120, 1.6690, .0790), (.0410, 1.6670, .0640), .0078, .0078, **M), .016)
    g.add(e((0, 1.5950, .0660), (.0290, .0220, .0220)), .018)
    g.sub(e((.0305, 1.6500, .0890), (.0165, .0100, .0125), **M), .010)
    g.add(c((0, 1.6640, .0800), (0, 1.6300, .0985), .0046, .0066), .012); g.add(e((0, 1.6262, .0990), (.0080, .0074, .0080)), .007); g.add(e((0, 1.6200, .0860), (.0120, .0070, .0120)), .009)
    g.add(e((.0088, 1.6222, .0905), (.0054, .0052, .0070), **M), .006); g.sub(e((.0050, 1.6160, .0955), (.0024, .0018, .0034), **M), .002)
    g.sub(c((0, 1.6140, .0960), (0, 1.6020, .0960), .0022, .0026), .004)                                         # philtrum
    x = g.x; bow = .0016 * np.exp(-((g.ax - .0055) / .0045) ** 2) - .0014 * np.exp(-(x / .0026) ** 2) - .0040 * (g.ax / .022) ** 2; y = g.y - bow * (g.y > 1.5892)
    lip = lambda py, pz, rx, ry, rz: (np.sqrt((x / rx) ** 2 + ((y - py) / ry) ** 2 + ((g.z - pz) / rz) ** 2) - 1) * ry
    g.add(lip(1.5940, .0862, .0212, .0054, .0092), .0045); g.add(lip(1.5838, .0856, .0186, .0060, .0094), .0045)
    g.sub((np.sqrt((x / .0215) ** 2 + ((g.y - 1.5890 + .0010 * np.cos(x * 150)) / .0017) ** 2 + ((g.z - .0985) / .0090) ** 2) - 1) * .0017, .0026)
    g.sub(e((.0230, 1.5885, .0862), (.0026, .0022, .0040), **M), .006); g.sub(e((0, 1.5715, .0890), (.0140, .0045, .0080)), .008)
    lid = np.maximum(e((.0305, 1.6500, .0712), (.0150, .0140, .0140), **M), .0034 - np.abs(g.y - 1.6482 - .0010 * np.cos((g.ax - .0305) * 190)) - np.abs(g.ax - .0305) * .055)
    g.add(lid, .0035); g.sub(c((.0190, 1.6568, .0865), (.0420, 1.6568, .0800), .0010, .0010, **M), .003)
    g.add(e((.0760, 1.6420, -.0100), (.0072, .0280, .0160), **M), .007); g.sub(e((.0812, 1.6450, -.0060), (.0048, .0160, .0085), **M), .004)
    g.add(c((0, 1.44, -.020), (0, 1.60, -.012), .0480, .0450), .022); g.add(c((.034, 1.590, -.010), (.010, 1.470, .034), .0090, .0080, **M), .020)
    g.d = g.d - (g.noise(2.2, 12, .02, .009) * .00018).astype(F)
    m = g.mesh(); m.reg[:] = FACE / 4; n = ss(1.55, 1.485, m.P[:, 1]); out = [m.rig([3, 2], [1 - n, n])]
    g = Grid((-.06, 1.63, .05), (.06, 1.67, .10), .0020); g.add(g.ell((.0305, 1.6500, .0705), (.0128, .0128, .0128), **M), .001); out.append(done(g, EYEBALL, 3))
    return out


def hair():
    """pulled back into a knot, a few strands loose"""
    g = Grid((-.105, 1.555, -.185), (.105, 1.815, .110), .0030); K = (0, 1.668, -.128)
    line = np.interp(g.z, [-.10, -.045, -.012, .016, .046, .074], [1.580, 1.592, 1.640, 1.694, 1.722, 1.739]) - .010 * np.exp(-(g.x / .022) ** 2) * (g.z > .05)
    a = np.arctan2(g.y - K[1], g.x); n = g.noise(2.4, 77, .05, .022); st = np.sin(a * 41 + n * .7) * .0007 + np.sin(a * 17 + n * .5) * .0007
    cap = g.ell((0, 1.692, -.014), (.0830, .1015, .1010)) - st; g.add(np.maximum(cap, (line - g.y) * .8), .004)
    kn = np.sqrt((g.x - K[0]) ** 2 + ((g.y - K[1]) * 1.06) ** 2 + ((g.z - K[2]) * 1.15) ** 2) - .037; tw = np.sin(np.arctan2(g.y - K[1], g.x) * 3 + (g.z - K[2]) * 150 + n) * .0030; g.add(kn - tw, .010)
    out = [done(g, HAIR, 3)]
    g = Grid((-.110, 1.575, -.02), (.110, 1.765, .100), .0019)
    for P in ([(.052, 1.742, .056), (.071, 1.712, .056), (.077, 1.664, .050), (.070, 1.606, .056)], [(-.046, 1.745, .060), (-.069, 1.716, .058), (-.078, 1.676, .046), (-.074, 1.630, .044)]): tube(g, spline(P, 9), .0026, .0017, .001)
    return out + [done(g, HAIR, 3)]


def man_dana():
    out = [jacket(.95, sh=.96, tall=.019), trousers(.95), boots(.94)] + hands(BARE, .0006, .94) + open_face() + hair()
    g = Grid((-.075, 1.18, .085), (.03, 1.40, .205), .0032)                                                                                          # the radio that works
    g.add(box(g, (-.040, 1.262, .140), (.026, .045, .015), .005), .002); g.add(g.cap((-.054, 1.31, .140), (-.056, 1.385, .136), .0055, .0040), .002); g.add(cyl(g, (-.030, 1.305, .140), (-.030, 1.320, .140), .0075, .002), .002)
    return out + [done(g, RUBBER, 2)]


def man_nurse():
    b, hip, sh = .90, 1.04, .94
    out = [jacket(b, .011, .800, SCRUBS, .0070, .8, -.330, False, False, hip * .92, sh, 1.), trousers(b, .012, .085, .98, SCRUBS, .0076, .8, False, hip), boots(.88, .095, SHOE)]
    g = Grid((-.60, 1.0, -.10), (.60, 1.56, .10), .0062); figure(g, b, hip, sh); n = g.noise(2.6, 30, .05, .013)
    g.d = np.maximum(g.d - n * .0004, np.minimum(.235 - g.ax, 1.415 - g.y)).astype(F); out.append(done(g, BARE))
    out += hands(BARE, .0008, .94) + face(True)
    g = Grid((-.115, 1.655, -.150), (.115, 1.835, .115), .0040)                                                                                      # theatre cap
    n = anoise(g, 3., 31, .10, .016, (1, 1, 1)); pl = np.sin(np.arctan2(g.x, g.z + .02) * 26 + n) * ss(1.76, 1.70, g.y)
    g.d = np.maximum(g.ell((0, 1.722, -.022), (.094, .092, .112)) - n * .0030 - pl * .0026, 1.684 - (g.z + .02) * .10 - g.y).astype(F)
    out.append(done(g, PAPER, 3))
    g = Grid((-.095, 1.515, -.02), (.095, 1.675, .140), .0028)                                                                                       # mask, with its folds and loops
    d = smin(g.ell((0, 1.594, .058), (.063, .056, .056)), g.cap((0, 1.640, .097), (0, 1.606, .106), .015, .017), .02); d = np.maximum(np.maximum(d, .040 - g.z), np.maximum(1.541 - g.y, g.y - 1.646))
    g.d = (d - np.sin(g.y * 330) * .0012 * ss(1.63, 1.62, g.y) * ss(1.545, 1.555, g.y)).astype(F)
    for y0, y1 in ((1.628, 1.664), (1.550, 1.615)): g.add(g.cap((.056, y0, .062), (.081, y1, -.004), .0025, .0025, **M), .002)
    out.append(done(g, PAPER, 3))
    g = Grid((.03, 1.20, .07), (.105, 1.31, .150), .0030); g.add(box(g, (.066, 1.252, .1215), (.027, .038, .0022), .0015), .001); g.add(g.cap((.066, 1.29, .121), (.064, 1.302, .118), .004, .004), .003); out.append(done(g, CARD, 2))
    q = caps([((0, .060, -.030), (0, .150, -.050), .0085, .0085), ((0, .045, -.027), (0, .060, -.030), .0030, .0030), ((-.011, .044, -.027), (.011, .044, -.027), .0024, .0024), ((-.013, .070, -.032), (.013, .070, -.032), .0028, .0028)], .0022, .002, .006); q.reg[:] = GLASS / 4   # the syringe: something to calm you down
    out.append(place(q, -1))
    q = caps([((0, .150, -.050), (0, .158, -.052), .0042, .0030), ((0, .158, -.052), (0, .200, -.061), .0010, .0007)], .0013, .001, .004); q.reg[:] = NEEDLE / 4; out.append(place(q, -1))
    return out


def gown_mesh(body, reg, off=.012, hem=.44, torn=0., h=.0072, human=True, seed=40, bulk=1.):
    g = Grid((-.36, hem - .08, -.30), (.36, 1.50, .32), h)
    body(g)
    n, fo = anoise(g, 3.4, seed, .30, .05), folds(g, seed, (1, 2.6, 1))
    t = np.maximum(1.30 - g.y, 0); a = np.arctan2(g.x, g.z)
    rx, rz = (.142 + t * .135) * bulk, (.104 + t * .165) * bulk
    er = np.sqrt((g.x / rx) ** 2 + ((g.z + .004) / rz) ** 2)
    drape = np.sin(a * 9 + n * .8 + g.y * 2) * .015 * ss(1.15, .60, g.y) + fo
    skirt = np.maximum((er - 1) * np.minimum(rx, rz) - drape, g.y - 1.31)
    top = np.maximum(g.d - off - fo, np.maximum(1.10 - g.y, np.maximum(g.ax - (.295 + n * .008), np.minimum(along(g) + .30, g.ax - .2))))
    d = smin(top.astype(F), skirt.astype(F), .05)
    d = np.maximum(np.maximum(d - .004, -.017 - d), np.maximum(hem + n * (.006 + torn * .05) - g.y, g.y - (1.462 - ss(.0, .08, g.z) * .035)))
    slit = .006 + np.maximum(1.36 - g.y, 0) * .055
    d = np.maximum(d, np.minimum(slit - g.ax, -g.z - .01) * 1.)                                       # it is open down the back
    if torn: d = np.maximum(d, (1.05 - n - ss(.75, .45, g.y) * .9) * -.03 * torn)
    g.d = d.astype(F)
    return done(g, reg, None, human)


def man_patient():
    b = .93
    out = [gown_mesh(lambda g: figure(g, b), GOWN)]
    g = Grid((-.60, -.012, -.13), (.60, 1.56, .19), .0066); figure(g, b); feet(g); n = g.noise(2.6, 41, .05, .014)
    g.d = np.maximum(g.d - n * .0005, np.minimum(np.minimum(.215 - g.ax, 1.40 - g.y), g.y - .66)).astype(F); out.append(done(g, BARE))
    out += hands(BARE, .0014, .97) + face()
    g = Grid((-.165, 1.455, -.180), (.165, 1.880, .175), .0046)                                       # escape hood: a yellow bag with a window and a filter
    n, cr = anoise(g, 3.6, 42, .18, .05), anoise(g, 3.2, 43, .15, .032)
    bag = g.ell((0, 1.690, -.004), (.128, .150, .140)) - n * .0042 - ridge(cr, 1.8) ** 2 * .0075
    neck = g.cap((0, 1.48, -.014), (0, 1.60, -.008), .070, .085) - np.sin(np.arctan2(g.x, g.z) * 22 + n) * .0030 * ss(1.56, 1.52, g.y)
    d = smin(bag.astype(F), neck.astype(F), .05); d = np.maximum(d + .010 * np.exp(-((g.y - 1.512) / .010) ** 2), 1.475 - g.y)
    win = np.maximum(np.abs(g.x) - .092, np.abs(g.y - 1.672) - .058); d = d - .0045 * ss(.012, .005, np.abs(win)) * (g.z > .03)
    d = np.maximum(d, -np.maximum(g.ell((0, 1.690, -.004), (.108, .130, .120)), 1.50 - g.y)); d = np.maximum(d, -np.maximum(win, .035 - g.z))     # clear plastic: you can see who is in there
    g.d = d.astype(F); m = g.mesh(); P = m.P
    inside = np.maximum(np.abs(P[:, 0]) - .088, np.abs(P[:, 1] - 1.672) - .054) < 0
    m.reg = np.where(inside & (P[:, 2] > .035), WINDOW, HOOD).astype(F) / 4; k = ss(1.53, 1.485, P[:, 1]); out.append(m.rig([3, 2], [1 - k, k]))
    g = Grid((-.050, 1.525, .085), (.050, 1.625, .200), .0032); g.add(cyl(g, (0, 1.576, .108), (0, 1.566, .168), .0385, .005), .001); g.d = (g.d - np.sin(np.arctan2(g.x, g.y - 1.571) * 24) * .0008 + np.sin(np.sqrt(g.x ** 2 + (g.y - 1.567) ** 2) * 640) * .0010 * (g.z > .160)).astype(F); out.append(done(g, FILTER, 3))
    q = caps([((.026, -.006, .0), (.026, .006, .0), .0, .0)], .004, .001, .004); g = Grid((-.040, -.018, -.034), (.040, .018, .034), .0030); rr = np.sqrt((g.x / .0315) ** 2 + (g.z / .0255) ** 2); g.d = np.maximum(np.abs(rr - 1) * .0255 - .0016, np.abs(g.y) - .0095).astype(F); q = g.mesh(); q.reg[:] = PAPER / 4; q = q.xf(np.array([[0, 0, 1.], [0, 1, 0], [-1, 0, 0]]), np.array((0, -.006, 0)))
    out.append(place(q, 1))                                                                            # wristband, like yours
    return out


def man_brute():
    b = 1.10
    out = [jacket(b, .034, .790, JACKET, .0076, 1.2, .004), trousers(b, .020, .115, .93, TROUSERS, .0080, 1.1), boots(1.12, .33)] + hands(GLOVE, .0072, .98, True, .0034, 1.14) + face()
    # full face mask
    g = Grid((-.105, 1.525, -.02), (.105, 1.765, .165), .0036)
    f = g.ell((0, 1.640, .036), (.088, .108, .092)); hole = (np.sqrt((g.x / .0690) ** 2 + ((g.y - 1.664) / .0600) ** 2) - 1) * .064
    g.d = np.maximum(np.maximum(f, .030 - g.z), -np.maximum(hole, .044 - g.z)).astype(F); g.add(g.cap((0, 1.570, .105), (0, 1.566, .128), .032, .030), .014); out.append(done(g, MASK, 3))
    g = Grid((-.090, 1.560, .02), (.090, 1.750, .150), .0036); g.d = np.maximum(g.ell((0, 1.640, .036), (.0820, .1010, .0850)), np.maximum(.046 - g.z, 1.585 - g.y)).astype(F); out.append(done(g, GLASS, 3))
    g = Grid((-.045, 1.515, .115), (.045, 1.610, .190), .0030); g.add(cyl(g, (0, 1.566, .128), (0, 1.560, .168), .0310, .006), .002); g.d = (g.d - np.abs(np.sin(np.arctan2(g.x, g.y - 1.563) * 9)) * .0016).astype(F); out.append(done(g, RUBBER, 3))
    g = Grid((-.100, 1.60, -.125), (.100, 1.80, .075), .0044)
    for y0, y1 in ((1.735, 1.755), (1.660, 1.665), (1.595, 1.620)):
        r = np.sqrt((g.x / .085) ** 2 + ((g.z + .010) / .106) ** 2); y = y0 + (y1 - y0) * ss(.07, -.09, g.z); g.add(np.maximum(np.maximum(np.abs(r - 1) * .085 - .0034, np.abs(g.y - y) - .0085), g.z - .050), .001)
    out.append(done(g, STRAP, 3))
    # the helmet: high crown, ribs, a brim that is long behind
    g = Grid((-.155, 1.610, -.275), (.155, 1.870, .195), .0046)
    low = 1.706 - np.maximum(-g.z - .04, 0) * .34 - np.maximum(g.ax - .09, 0) * .35; wall = g.ell((0, 1.716, -.012), (.1130, .1260, .1360)); wall = np.where(g.y < 1.716, np.maximum(np.sqrt((g.x / .1130) ** 2 + ((g.z + .012) / .1360) ** 2) * .113 - .113, wall * 0 - 9), wall); hollow = g.ell((0, 1.704, -.012), (.1020, .1140, .1250)); hollow = np.where(g.y < 1.704, np.sqrt((g.x / .1020) ** 2 + ((g.z + .012) / .1250) ** 2) * .102 - .102, hollow)
    g.d = np.maximum(np.maximum(wall, low - g.y), -np.maximum(hollow, g.y - 1.81)).astype(F)
    for k in range(4): g.add(g.cap((np.cos(k * np.pi / 4) * .0, 1.838, -.012), (np.cos(k * np.pi / 4) * .104, 1.725, -.012 + np.sin(k * np.pi / 4) * .127), .0105, .0085), .008); g.add(g.cap((0, 1.838, -.012), (-np.cos(k * np.pi / 4) * .104, 1.725, -.012 - np.sin(k * np.pi / 4) * .127), .0105, .0085), .008)
    br = np.maximum(np.maximum(np.sqrt((g.x / .138) ** 2 + ((g.z + .042) / .205) ** 2) * .138 - .138, np.abs(g.y - (1.706 - np.maximum(-g.z - .04, 0) * .34 - np.maximum(g.ax - .09, 0) * .35)) - .0054), -(np.sqrt((g.x / .100) ** 2 + ((g.z + .012) / .123) ** 2) * .100 - .100)); g.add(br, .010)
    out.append(done(g, HELMET, 3))
    g = Grid((-.045, 1.715, .080), (.045, 1.835, .160), .0032); sl = .118 - (g.y - 1.72) * .35; w = .034 - np.abs(g.y - 1.770) * .15; g.d = np.maximum(np.maximum(np.abs(g.z - sl - .010) - .0035, np.abs(g.x) - w), np.abs(g.y - 1.772) - .044).astype(F); out.append(done(g, CARD, 3))
    # air on his back, and the hose that brings it round to the mask
    g = Grid((-.105, .985, -.330), (.105, 1.540, -.125), .0052); g.add(g.cap((0, 1.10, -.235), (0, 1.420, -.228), .0760, .0760), .004); g.add(g.cap((0, 1.08, -.236), (0, 1.030, -.236), .022, .020), .006); g.add(cyl(g, (0, 1.045, -.236), (0, 1.010, -.236), .030, .004), .003); out.append(done(g, TANK, 2))
    g = Grid((-.125, 1.02, -.200), (.125, 1.47, -.120), .0052); g.add(box(g, (0, 1.24, -.158), (.090, .200, .012), .008), .004); g.add(box(g, (0, 1.18, -.170), (.105, .014, .026), .005), .004); g.add(box(g, (0, 1.36, -.170), (.105, .014, .026), .005), .004); out.append(done(g, STRAP, 2))
    g = Grid((-.21, .90, -.21), (.21, 1.52, .24), .0062)
    tube(g, spline([(.100, 1.43, -.150), (.112, 1.500, -.040), (.112, 1.460, .085), (.108, 1.30, .165), (.112, 1.12, .150), (.165, 1.02, .060), (.150, 1.02, -.12)], 7), .0125, .0125, .004)
    tube(g, spline([(-.100, 1.43, -.150), (-.112, 1.500, -.040), (-.112, 1.460, .085), (-.108, 1.30, .165), (-.112, 1.12, .150), (-.165, 1.02, .060), (-.150, 1.02, -.12)], 7), .0125, .0125, .004)
    out.append(done(g, STRAP))
    g = Grid((-.22, 1.20, -.245), (.06, 1.60, .235), .0050); P = spline([(0, 1.560, .165), (-.035, 1.505, .205), (-.105, 1.43, .195), (-.165, 1.40, .115), (-.185, 1.42, .0), (-.150, 1.42, -.12), (-.07, 1.30, -.205)], 12)
    tube(g, P, .0150, .0150, .002, .0024); m = g.mesh(); m.reg[:] = HOSE / 4; k = ss(1.47, 1.55, m.P[:, 1]) * ss(.10, .16, m.P[:, 2]); out.append(m.rig([3, 2], [k, 1 - k]))
    return out


# ------------------------------------------------------------------ what you see instead
def ragged(g, skin, off, th, lo, hi, tear, seed, sleeve, bias=0.):
    """a torn layer of cloth over a body"""
    n = anoise(g, 3.5, seed, .32, .045)
    d = np.abs(skin - off - folds(g, seed)) - th
    d = np.maximum(d, np.maximum(lo + n * .045 - g.y, np.maximum(g.y - hi, np.minimum(along(g) - sleeve + n * .02, g.ax - .2))))
    return np.maximum(d, (tear + bias - n) * -.03 if tear < 8 else -9).astype(F)


def teeth(rows, seed, reg=TOOTH, h=.0015):
    out = []
    for (a, tip, r, bone) in rows:
        a, tip = np.array(a, float), np.array(tip, float); m = a * .6 + tip * .4
        q = caps([(a, m, r, r * 1.05), (m, tip, r * 1.05, r * .25)], h, .001, .004); q.reg[:] = reg; out.append(q.rig([bone], [np.ones(len(q.P))]))
    return out


def jawed(m, y, z0=-.03):
    P = m.P; j = ss(y + .002, y - .002, P[:, 1]) * ss(z0, .03, P[:, 2]) * ss(1.495, 1.530, P[:, 1]); n = ss(1.55, 1.485, P[:, 1])
    return m.rig([3, 4, 2], [(1 - j) * (1 - n), j * (1 - n), n])


def claws_of(long, r=1., grow=1., pair=(1, -1), wide=1.):
    _, cl = hand_items(long); out = []
    for a, b in cl:
        a, b = np.array(a) * (wide, 1, 1), np.array(b) * (wide, 1, 1); b = a + (b - a) * grow
        q = caps([(a - (b - a) * .25 / grow, a + (b - a) * .4, .0052 * r, .0040 * r), (a + (b - a) * .4, b, .0040 * r, .0008 * r)], .0018 * r ** .5, .002, .004); q.reg[:] = CLAW; out += [place(q, s) for s in pair]
    return out


def claw_hands(long, thick=1., wide=1., h=.0027):
    it, _ = hand_items(long)
    b = caps([((a[0] * wide, a[1], a[2]), (c[0] * wide, c[1], c[2]), ra * thick, rb * thick, *k) for a, c, ra, rb, *k in it], h, .0065, fine=lambda g: setattr(g, "d", g.d - g.noise(2.8, 21, .03, .008) * .00030 * thick))
    b.reg[:] = HAND
    return [place(b, s) for s in (1, -1)]


def body_with(g, skin, layers):
    """skin and cloth in one mesh, so nothing shows between them"""
    g.d = skin.astype(F).copy() if sc.LO else np.minimum.reduce([skin.astype(F)] + [l for l, _ in layers]); m = g.mesh()
    d = np.stack([g.sample(skin.astype(F), m.P)] + [g.sample(l, m.P) for l, _ in layers], 1); m.reg = np.array([SKIN] + [r for _, r in layers], F)[np.argmin(d, 1)]
    return rig_body(m)


def nurse():
    """mask grown into the face, cap grown into the scalp, and a needle where the syringe is"""
    g = Grid((-.60, -.012, -.185), (.60, 1.56, .215), .0068); wasted(g); feet(g, .92, False)
    skin = g.d - g.noise(3.4, 91, .09, .013) * .0010 - ridge(anoise(g, 2.6, 92, .10, .02), 3.) * .0011
    side = -g.x
    tunic = ragged(g, smin(g.d, g.ell((0, 1.02, -.004), (.150, .26, .112)), .05), .0150, .0058, .800, 1.462, 1.62, 93, -.345, -ss(.02, .14, side) * ss(1.35, 1.10, g.y) * 1.3 - ss(.95, .84, g.y) * .5)
    legs = np.maximum(ragged(g, g.d - ss(.75, .30, g.y) * .010, .0120, .0056, .20, .99, 1.85, 95, 9., -ss(.55, .20, g.y) * .7), g.ax - .24).astype(F)
    parts = [body_with(g, skin, [(tunic, CLOTH), (legs, CLOTH)])]
    g = Grid((-.112, 1.470, -.145), (.112, 1.835, .135), .0032); c, e = g.cap, g.ell
    g.add(e((0, 1.688, -.012), (.0730, .088, .092)), .02); g.add(e((0, 1.630, .020), (.049, .064, .052)), .025)
    g.add(c((.013, 1.676, .0790), (.043, 1.668, .064), .0095, .0090, **M), .010); g.sub(e((.084, 1.676, .036), (.018, .030, .032), **M), .016)
    g.add(c((.040, 1.632, .064), (.068, 1.642, .010), .0095, .0080, **M), .012); g.sub(e((.0310, 1.654, .0880), (.0195, .0215, .0340), **M), .006)
    g.add(c((0, 1.46, -.018), (0, 1.60, -.008), .040, .041), .02); g.add(c((.028, 1.50, .018), (.050, 1.592, -.012), .0095, .0120, **M), .010); g.add(e((.0750, 1.640, -.010), (.0068, .026, .014), **M), .007)
    n = g.noise(3.0, 97, .05, .009)
    # the mask: skin pulled tight over the mouth in pleats, tied to the ears with more skin
    mk = np.maximum(e((0, 1.590, .050), (.0550, .060, .0540)), .020 - g.z) - (np.sin(g.y * 262 + n * .4) * .0025 * ss(.02, .05, g.z) * ss(1.640, 1.630, g.y)).astype(F); g.add(mk, .008)
    for y0, y1 in ((1.622, 1.662), (1.558, 1.622)): g.add(c((.050, y0, .066), (.079, y1, -.006), .0046, .0034, **M) + n * .0006, .007)
    tear = np.maximum(e((.004, 1.581, .110), (.040, .0062, .045)) + n * .0019 + np.abs(np.sin(g.x * 240)) * .0016, .070 - g.z); g.sub(tear, .003); g.sub(np.maximum(e((0, 1.581, .070), (.034, .014, .034)), .045 - g.z), .003)
    # the cap: a swollen, folded scalp gathered at a seam
    fold = ridge(anoise(g, 3.0, 98, .09, .026), 1.9); capd = np.maximum(e((0, 1.722, -.024), (.0920, .092, .108)) - fold * .0095 + .004 - n * .0008, 1.690 - (g.z + .02) * .12 - g.y); g.add(capd, .006)
    seam = np.maximum(np.abs(np.sqrt((g.x / .084) ** 2 + ((g.z + .012) / .101) ** 2) - 1) * .084 - .0045, np.abs(g.y - (1.690 - (g.z + .02) * .12)) - .0042) - (np.sin(np.arctan2(g.x, g.z) * 40) * .0014).astype(F); g.add(seam, .004)
    g.d = g.d - (n * .0006 + g.noise(2.0, 12, .016, .0068) * .00035).astype(F)
    m = jawed(g.mesh(), 1.581); m.reg[:] = HEAD; parts.append(m)
    r = np.random.default_rng(15); rows = []
    for y, b, d in ((1.5895, 3, -1), (1.5720, 4, 1)):
        for i in range(12):
            t = (i - 5.5) * .200 + r.normal(0, .03); x, z = .0370 * np.sin(t), .058 + .0420 * np.cos(t); L = r.uniform(.008, .0135); rows.append(((x, y, z), (x * 1.03 + r.normal(0, .0018), y + d * L, z + .006), .0021, b))
    parts += teeth(rows, 15)
    q = caps([((.0310, 1.6500, .0690), (.0310, 1.6500, .0691), .0052, .0052), ((-.0310, 1.6500, .0690), (-.0310, 1.6500, .0691), .0052, .0052)], .0020, .001, .006); q.reg[:] = EYE; parts.append(q.rig([3], [np.ones(len(q.P))]))
    parts += claw_hands(1.34, .92) + claws_of(1.34, .85, 1.5)
    g = caps([((0, .030, -.022), (0, .080, -.034), .0100, .0135), ((0, .080, -.034), (0, .118, -.042), .0135, .0060)], .0024, .006, .008, fine=lambda g: setattr(g, "d", g.d - g.noise(2.8, 23, .02, .006) * .0006)); g.reg[:] = HEAD; parts.append(place(g, -1))
    g = caps([((0, .110, -.040), (0, .175, -.055), .0056, .0042), ((0, .175, -.055), (.004, .335, -.088), .0042, .0006)], .0019, .002, .004); g.reg[:] = CLAW; parts.append(place(g, -1))
    return parts


def patient():
    """a swollen, eyeless bag of a head with a round grating of teeth: the hood, its window and its filter"""
    g = Grid((-.60, -.012, -.185), (.60, 1.56, .215), .0068); wasted(g)
    g.d = (g.d - g.noise(3.4, 101, .09, .013) * .0011 - ridge(anoise(g, 2.4, 102, .09, .018), 3.4) * .0016).astype(F); m = g.mesh(); parts = [rig_body(m)]
    parts.append(gown_mesh(wasted, CLOTH, .012, .47, 1., .0072, False, 103, .92))
    g = Grid((-.170, 1.455, -.185), (.170, 1.885, .200), .0040); c, e = g.cap, g.ell; n = g.noise(3.6, 104, .16, .045)
    g.d = (e((0, 1.695, -.006), (.126, .146, .136)) - n * .0052).astype(F); g.add(e((.070, 1.745, .030), (.066, .070, .078)), .04); g.add(e((-.050, 1.650, -.060), (.080, .080, .070)), .04)
    g.add(c((0, 1.46, -.018), (0, 1.585, -.008), .044, .062), .03)
    ang = np.arctan2(g.x, g.z); g.d = g.d - (np.sin(ang * 21 + n) * .0030 * np.exp(-((g.y - 1.535) / .022) ** 2)).astype(F) + (.012 * np.exp(-((g.y - 1.520) / .010) ** 2)).astype(F)     # gathered at the neck
    vein = ridge(anoise(g, 2.9, 105, .15, .040), 4.6); g.d = g.d - (vein ** 2 * .0030).astype(F)
    g.sub(e((.040, 1.700, .150), (.034, .024, .030), **M), .03)                                       # where eyes should be
    rr = np.sqrt(g.x ** 2 + (g.y - 1.596) ** 2); lip = np.sqrt((rr - .0370) ** 2 + (g.z - .128) ** 2) - .0125 - (np.sin(np.arctan2(g.x, g.y - 1.596) * 19) * .0018).astype(F); g.add(lip, .014)
    g.sub(np.maximum(rr - .0300 - np.maximum(g.z - .11, 0) * .25, .040 - g.z), .006)
    g.d = g.d - (g.noise(2.0, 12, .016, .008) * .0004).astype(F); m = jawed(g.mesh(), 1.596, .06); m.reg[:] = HEAD; parts.append(m)
    r = np.random.default_rng(25); rows = []
    for ring, (R0, R1, z, k) in enumerate(((.0320, .0130, .124, 17), (.0300, .0120, .106, 15), (.0280, .0100, .088, 12))):
        for i in range(k):
            t = i / k * 2 * np.pi + ring * .2 + r.normal(0, .04); u = np.array((np.sin(t), np.cos(t))); q = r.uniform(.8, 1.15); rows.append(((u[0] * R0, 1.596 + u[1] * R0, z), (u[0] * R1 * q, 1.596 + u[1] * R1 * q, z + .010), .0026, 3 if u[1] > 0 else 4))
    parts += teeth(rows, 25, h=.0018)
    for s, pts in ((1, [(.090, 1.36, .070), (.105, 1.27, .120), (.085, 1.14, .125), (.12, 1.02, .150)]), (-1, [(-.050, 1.40, .070), (-.075, 1.30, .125), (-.060, 1.20, .118)]), (1, [(.40, 1.165, .02), (.41, 1.08, .055), (.38, .96, .050), (.40, .88, .07)])):   # drips that grew in
        P = spline(pts, 8); A = np.array(P); g = Grid(A.min(0) - .02, A.max(0) + .02, .0030); tube(g, P, .0052, .0026, .003); m = g.mesh(); m.reg[:] = CLAW; parts.append(rig_body(m))
    return parts + claw_hands(1.12, .95) + claws_of(1.12, .8, .6)


def brute():
    """the biggest of them: burnt hide in bands, a helmet of bone, and a ringed windpipe running over the shoulder into its hump"""
    g = Grid((-.66, -.012, -.420), (.66, 1.66, .270), .0078); figure(g, 1.32); feet(g, 1.35, False); c, e = g.cap, g.ell; g.add(c((.165, 1.455, -.050), (.040, 1.555, -.045), .078, .052, **M), .05)
    g.add(e((0, 1.34, -.165), (.150, .205, .125)), .05); g.add(e((0, 1.13, .045), (.150, .130, .120)), .05); g.add(e((.205, 1.420, -.010), (.085, .080, .085), **M), .04); g.add(c((.30, 1.29, .02), (.36, 1.21, .015), .050, .046, **M), .02)
    for i in range(7): g.add(c((0, 1.50 - i * .065, -.235 - .055 * np.sin(1.1 + i * .33)), (0, 1.525 - i * .065, -.300 - .060 * np.sin(1.1 + i * .33)), .020, .004), .016)
    base = g.d.copy(); n = g.noise(3.7, 111, .26, .055); al, arm = along(g), ss(.17, .27, g.ax)
    crack = ridge(anoise(g, 2.8, 112, .13, .034), 3.4); hide = base - .010 - n * .0065 + crack ** 2 * .0090 - anoise(g, 2.2, 120, .04, .016) * .0008
    band = np.where(arm > .5, np.minimum(np.abs(al + .37), np.abs(al + .12)), np.minimum(np.abs(g.y - 1.10), np.abs(g.y - .40))); strip = np.maximum(base - .0185 - n * .0030 - ridge(anoise(g, 2.6, 113, .06, .02), 2.) * .003, band - .024 - n * .006)
    strip = np.maximum(strip, (1.35 - g.noise(3.4, 114, .22, .03)) * -.03)
    sk = base - .034 - folds(g, 121) - ss(1.02, .74, g.y) * .030; skirt = np.maximum(np.maximum(sk, -.020 - sk), np.maximum(.70 + n * .050 - g.y, g.y - 1.04))
    g.d = np.minimum.reduce([hide, strip, skirt]).astype(F) if not sc.LO else base; m = g.mesh(); q = np.stack([g.sample(v.astype(F), m.P) for v in (hide, strip, skirt)], 1); m.reg = np.array([SKIN, CLOTH, SKIN], F)[np.argmin(q, 1)]; parts = [rig_body(m)]
    g = Grid((-.165, 1.455, -.235), (.165, 1.870, .185), .0040); c, e = g.cap, g.ell; n = g.noise(3.0, 115, .07, .010)
    g.add(e((0, 1.680, -.012), (.086, .090, .102)), .02); g.add(e((0, 1.600, .030), (.078, .074, .080)), .03); g.add(c((0, 1.44, -.030), (0, 1.60, -.020), .085, .078), .04)
    g.add(c((.014, 1.678, .090), (.055, 1.672, .066), .0140, .0130, **M), .012); g.sub(e((.0360, 1.650, .1050), (.0200, .0130, .0420), **M), .007)
    g.sub(np.maximum(np.sqrt((g.x / 1.15) ** 2 + (g.y - 1.578) ** 2) - .0330 + n * .0012, .030 - g.z), .008); g.d = g.d - (n * .0018 + ridge(anoise(g, 2.4, 116, .05, .011), 3.) ** 2 * -.0030).astype(F); m = jawed(g.mesh(), 1.578, .0); m.reg[:] = HEAD; parts.append(m)
    g = Grid((-.170, 1.560, -.290), (.170, 1.930, .200), .0044); n = g.noise(3.2, 117, .08, .016)                       # bone
    low = 1.700 - np.maximum(-g.z - .02, 0) * .50 - np.maximum(g.ax - .080, 0) * .75; wall = g.ell((0, 1.706, -.014), (.106, .098, .130)); wall = np.where(g.y < 1.706, np.sqrt((g.x / .106) ** 2 + ((g.z + .014) / .130) ** 2) * .106 - .106, wall)
    g.d = np.maximum(np.maximum(wall - n * .0016, low - g.y), -np.where(g.y < 1.690, np.sqrt((g.x / .088) ** 2 + ((g.z + .014) / .110) ** 2) * .088 - .088, g.ell((0, 1.690, -.014), (.088, .080, .110)))).astype(F)
    br = np.maximum(np.maximum(np.sqrt((g.x / .148) ** 2 + ((g.z + .062) / .212) ** 2) * .148 - .148 + n * .005 + np.abs(np.sin(np.arctan2(g.x, g.z + .06) * 7)) * .012, np.abs(g.y - (1.700 - np.maximum(-g.z - .02, 0) * .50 - np.maximum(g.ax - .080, 0) * .75 + n * .002)) - .0085), -(np.sqrt((g.x / .092) ** 2 + ((g.z + .014) / .115) ** 2) * .092 - .092)); g.add(br, .014)
    g.add(g.cap((0, 1.770, .100), (0, 1.812, .020), .020, .020), .016); g.add(g.cap((0, 1.812, .020), (0, 1.850, -.090), .020, .016), .016); g.add(g.cap((0, 1.850, -.090), (0, 1.862, -.190), .016, .005), .016); g.add(g.cap((0, 1.790, -.080), (0, 1.852, -.100), .024, .012), .03)      # one blade of bone, swept back
    g.d = g.d - (n * .0012 - ridge(anoise(g, 2.2, 118, .045, .010), 4.) ** 2 * .0026).astype(F); parts.append(done(g, TOOTH, 3, False))
    P = spline([(0, 1.578, .060), (0, 1.558, .150), (-.045, 1.480, .215), (-.130, 1.420, .215), (-.215, 1.440, .125), (-.240, 1.500, .0), (-.185, 1.490, -.13), (-.08, 1.40, -.24)], 9); A = np.array(P); g = Grid(A.min(0) - .05, A.max(0) + .05, .0042)
    tube(g, P, .0205, .0250, .002, .0062); g.d = g.d - (g.noise(2.6, 119, .03, .012) * .0009).astype(F); m = g.mesh(); m.reg[:] = RAG; k = ss(1.44, 1.545, m.P[:, 1]) * ss(.06, .15, m.P[:, 2]); parts.append(m.rig([3, 2], [k, 1 - k]))
    r = np.random.default_rng(35); rows = []
    for i in range(16):
        t = i / 16 * 2 * np.pi + r.normal(0, .06); u = np.array((np.sin(t) * 1.15, np.cos(t))); rows.append(((u[0] * .0330, 1.578 + u[1] * .0330, .092), (u[0] * .0250, 1.578 + u[1] * .0250, .122 + r.uniform(-.004, .008)), .0044, 3 if u[1] > 0 else 4))
    parts += teeth(rows, 35, h=.0024)
    q = caps([((s * .0360, 1.650, .0700), (s * .0360, 1.650, .0701), .0078, .0078) for s in (1, -1)], .0024, .001, .006); q.reg[:] = EYE; parts.append(q.rig([3], [np.ones(len(q.P))]))
    return parts + claw_hands(1.06, 1.55, 1.28, .0034) + claws_of(1.06, 1.9, .8, (1, -1), 1.28)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]; t = time.time()
    if "lo" in a: a.remove("lo"); sc.LO = 1
    for w in a: write(w + ("_lo" if sc.LO else ""), globals()[w](), True)
    print("BODIES DONE", *a, "%.1fs" % (time.time() - t), flush=True)
