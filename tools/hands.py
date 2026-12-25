"""Bare hands with real finger joints, plus grips solved against the pistol's shape.
blender -b -P tools/hands.py -- mesh poses
Hand space (right hand): wrist at the origin, fingers along -z, back of the hand +y, thumb side -x. The left hand is the mirror image.
Bones: 0 forearm, 1 palm, 2-4 index, 5-7 middle, 8-10 ring, 11-13 little, 14-16 thumb."""
import os, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from sculpt import Grid, Mesh, ss, smin, smax, write, OUT, F

K0 = np.array([(-.0265, .0040, -.0900), (-.0040, .0070, -.0935), (.0165, .0045, -.0880), (.0345, -.0020, -.0780)])
LEN = np.array([(.0430, .0265, .0195), (.0470, .0300, .0205), (.0435, .0280, .0205), (.0350, .0210, .0185)])
RAD = np.array([(.0100, .0091, .0083, .0072), (.0103, .0094, .0085, .0074), (.0099, .0090, .0081, .0070), (.0088, .0080, .0072, .0062)])
T0, TLEN, TRAD = np.array((-.0200, -.0100, -.0240)), np.array((.0425, .0315, .0215)), np.array((.0145, .0118, .0106, .0088))
d = np.array((-.62, -.22, -.75)); d /= np.linalg.norm(d)
yb = np.array((-.62, .70, .30)); yb -= d * (yb @ d); yb /= np.linalg.norm(yb)
RB = np.stack([np.cross(yb, -d), yb, -d], 1)                 # thumb base frame
BIND = np.array([.10, .22, .26, .16, .02, .20, .26, .16, -.07, .22, .26, .16, -.17, .26, .26, .16, .0, .05, .16, .12])


def rx(a): c, s = np.cos(a), np.sin(a); return np.array([(1, 0, 0), (0, c, -s), (0, s, c)])
def ry(a): c, s = np.cos(a), np.sin(a); return np.array([(c, 0, s), (0, 1, 0), (-s, 0, c)])


def fk(pos, R, a):
    """-> joints [5 chains][4 points], rotations [5][3]"""
    J, Q = np.zeros((5, 4, 3)), np.zeros((5, 3, 3, 3))
    for i in range(5):
        th = i == 4
        r = R @ (RB if th else np.eye(3)) @ ry(a[i * 4])
        p = pos + R @ (T0 if th else K0[i])
        J[i, 0] = p
        for k in range(3):
            r = r @ rx(-a[i * 4 + 1 + k])
            Q[i, k] = r
            p = p - r[:, 2] * (TLEN[k] if th else LEN[i, k])
            J[i, k + 1] = p
    return J, Q


# ------------------------------------------------------------------ the mesh
def mesh():
    J, Q = fk(np.zeros(3), np.eye(3), BIND)
    h = .00135
    lo, hi = J.reshape(-1, 3).min(0) - .017, J.reshape(-1, 3).max(0) + .017
    g = Grid((min(lo[0], -.052), min(lo[1], -.050), lo[2]), (max(hi[0], .052), max(hi[1], .048), .285), h)
    c, e = g.cap, g.ell
    # forearm and wrist: two bones under skin
    for x0, x1 in ((-.0125, -.016), (.0125, .017)):
        g.add(c((x0, 0, -.004), (x0 * 1.02, -.001, .060), .0165, .0190), .018)
        g.add(c((x0 * 1.02, -.001, .060), (x1, -.004, .290), .0190, .0330), .020)
    g.add(e((.0215, .0120, .012), (.0085, .0070, .0100)), .012)                  # wrist bone
    pts = [(-.0150, .001, -.012), (-.0040, .002, -.010), (.0070, .001, -.010), (.0165, -.001, -.010)]
    for i in range(4):
        g.add(c(pts[i], K0[i] + (0, -.0030, .006), .0150, .0112), .014)
    g.add(e((-.0190, -.0145, -.041), (.0150, .0130, .0300)), .014)               # thumb muscle
    g.add(e((.0235, -.0115, -.040), (.0120, .0125, .0320)), .014)                # heel of the hand
    g.sub(e((.0030, -.0240, -.052), (.0140, .0085, .0260)), .014)                # hollow of the palm
    g.add(c((-.0200, -.006, -.040), (-.0300, -.004, -.066), .0110, .0075), .018) # web of the thumb
    for i in range(4):                                                           # tendons fan out from the wrist
        a = np.array(pts[i]) * (.6, 1, 1) + (0, .0135, -.004)
        g.add(c(a, K0[i] + (0, .0072, .004), .0016, .0022), .0075)
        g.add(e(K0[i] + (0, .0042, .001), (.0076, .0064, .0088)), .007)          # knuckles
    for a, b in (((-.010, .0155, .030), (.004, .0172, -.022)), ((.004, .0172, -.022), (.0065, .0175, -.062)), ((.004, .0172, -.022), (-.0145, .0165, -.050)), ((.014, .0160, .036), (.004, .0172, -.022))):
        g.add(c(a, b, .0013, .0011), .0042)                                      # veins
    palm = g.d
    parts, nail = [], np.full_like(palm, 9)
    for i in range(5):
        th = i == 4
        R = TRAD if th else RAD[i]
        g.d = np.full_like(palm, 9)
        for k in range(3):
            g.add(c(J[i, k], J[i, k + 1], R[k], R[k + 1]), .0035)
            m = (J[i, k] + J[i, k + 1]) / 2 - Q[i, k][:, 1] * R[k + 1] * .22     # pads on the inside
            g.add(c(m + Q[i, k][:, 2] * .0055, m - Q[i, k][:, 2] * .0045, R[k + 1] * .86, R[k + 1] * .84), .008)
        for k in (1, 2):                                                          # joints are wider than the bones between
            g.add(e(J[i, k] + Q[i, k][:, 1] * R[k] * .12, np.full(3, R[k] * 1.005)), .004)
            for s, amp in ((-.0024, .00055), (0, .0008), (.0024, .00055)):       # skin folds over each joint
                p = J[i, k] + Q[i, k][:, 2] * s
                t = (g.x - p[0]) * Q[i, k][0, 2] + (g.y - p[1]) * Q[i, k][1, 2] + (g.z - p[2]) * Q[i, k][2, 2]
                near = np.sqrt((g.x - p[0]) ** 2 + (g.y - p[1]) ** 2 + (g.z - p[2]) ** 2)
                g.d = g.d + (amp * np.exp(-(t / .00075) ** 2) * (near < R[k] * 1.6)).astype(F)
        q = Q[i, 2]
        tip = J[i, 3] + q[:, 2] * R[3] * .10 + q[:, 1] * R[3] * .74
        l = [(g.x - tip[0]) * q[0, a] + (g.y - tip[1]) * q[1, a] + (g.z - tip[2]) * q[2, a] for a in range(3)]
        w, L = R[3] * .80, R[3] * 1.12
        plan = np.maximum((np.abs(l[0]) / w) ** 3 + (np.abs(l[2]) / L) ** 3, 1e-9) ** (1 / 3)
        dome = l[1] - R[3] * .26 + l[0] ** 2 * 62 + (l[2] + .001) ** 2 * 16
        nl = np.maximum((plan - 1) * w, np.abs(dome) - .00065).astype(F)
        g.d = g.d + (.0007 * np.exp(-((plan - 1.08) / .10) ** 2) * (np.abs(l[1]) < R[3] * .8)).astype(F)   # nail fold
        nail = np.minimum(nail, nl)
        parts.append(g.d)
    fingers = np.minimum.reduce(parts)
    d = palm
    for p in parts:
        d = np.minimum(d, smin(palm, p, .0085))
    g.d = np.minimum(d, fingers)
    n = g.noise(2.8, 91, .05, .006)
    g.d = g.d - n * .00017
    band = np.maximum(np.abs(g.d - .0016) - .00075, np.abs(g.z - .050 - g.y * .10 + g.x * .06) - .0095).astype(F)   # hospital wristband
    tag = np.maximum(band - .0004, np.abs(g.x - .002) - .0125).astype(F)
    tag = np.where(g.y > 0, tag, 9).astype(F)
    skin = np.maximum(g.d, g.z - .279).astype(F)
    g.d = np.minimum(np.minimum(skin, nail), np.minimum(band, tag))
    m = g.mesh()
    s, nn, bb = g.sample(skin, m.P), g.sample(nail, m.P), np.minimum(g.sample(band, m.P), g.sample(tag, m.P))
    m.reg = np.where(bb < np.minimum(s, nn) + 1e-5, 5, np.where(nn < s, 4, 2)).astype(F)
    # skin weights: nearest finger, split at each joint's bisecting plane, then relaxed over the surface
    P = m.P
    D = []
    for i in range(5):
        R = TRAD if i == 4 else RAD[i]
        q = 9.
        for k in range(3):
            a, b = J[i, k], J[i, k + 1]
            u = b - a
            t = np.clip((P - a) @ u / (u @ u), 0, 1)
            q = np.minimum(q, np.linalg.norm(P - a - t[:, None] * u, axis=1) - R[k])
        D.append(q)
    f = np.argmin(np.stack(D, 1), 1)
    W = np.zeros((len(P), 17), F)
    for i in range(5):
        i_ = f == i
        R = TRAD if i == 4 else RAD[i]
        rest = np.ones(i_.sum())
        prev = 1
        for k in range(3):
            into = np.eye(3)[:, 2] if k == 0 and i < 4 else (RB[:, 2] if k == 0 else Q[i, k - 1][:, 2])
            n_ = into + Q[i, k][:, 2]
            n_ /= np.linalg.norm(n_)
            v = ss(-R[k] * .55, R[k] * .55, -(P[i_] - J[i, k]) @ n_)
            W[i_, prev] += rest * (1 - v)
            rest = rest * v
            prev = 2 + i * 3 + k
        W[i_, prev] += rest
    v = ss(-.020, .022, P[:, 2] - .004)
    W *= (1 - v)[:, None]
    W[:, 0] += v
    E = np.concatenate([m.T[:, [0, 1]], m.T[:, [1, 2]], m.T[:, [2, 0]]])
    deg = np.bincount(E.ravel(), minlength=len(P)).astype(F)[:, None]
    for _ in range(14):
        S = np.zeros_like(W)
        for b in range(17):
            S[:, b] = np.bincount(E[:, 0], W[E[:, 1], b], len(P)) + np.bincount(E[:, 1], W[E[:, 0], b], len(P))
        W = .35 * W + .65 * S / np.maximum(deg, 1)
    m.rig(list(range(17)), [W[:, b] for b in range(17)])
    write("hand_r", [m], True)
    M = np.diag((-1., 1., 1.)).astype(F)
    write("hand_l", [m.xf(M, np.zeros(3), True)], True)


# ------------------------------------------------------------------ grips
def prism(poly, hw, x0=0.):
    A = np.array(poly, float); B = np.roll(A, -1, 0)
    def f(P):
        q = P[:, [2, 1]]
        e, w = (B - A)[None], q[:, None] - A[None]
        b = w - e * np.clip((w * e).sum(-1) / (e * e).sum(-1), 0, 1)[..., None]
        dd = np.sqrt((b * b).sum(-1).min(1))
        c = ((A[None, :, 1] > q[:, None, 1]) != (B[None, :, 1] > q[:, None, 1])) & (q[:, None, 0] < (B - A)[None, :, 0] * (q[:, None, 1] - A[None, :, 1]) / np.where(B[:, 1] == A[:, 1], 1e-9, (B - A)[:, 1])[None] + A[None, :, 0])
        s2 = np.where(c.sum(1) % 2 == 1, -dd, dd)
        sx = np.abs(P[:, 0] - x0) - hw
        return np.minimum(np.maximum(s2, sx), 0) + np.hypot(np.maximum(s2, 0), np.maximum(sx, 0))
    return f


def tube(pts, r, r2=None):
    pts = np.array(pts, float)
    def f(P):
        o = np.full(len(P), 9.)
        for i in range(len(pts) - 1):
            u = pts[i + 1] - pts[i]
            t = np.clip((P - pts[i]) @ u / max(u @ u, 1e-9), 0, 1)
            o = np.minimum(o, np.linalg.norm(P - pts[i] - t[:, None] * u, axis=1) - (r + ((r2 or r) - r) * t))
        return o
    return f


GRIP = prism([(-.0020, .0140), (.0460, .0160), (.0640, .0205), (.0520, .0060), (.0480, -.0060), (.0530, -.0300), (.0640, -.0620), (.0735, -.0980), (.0720, -.1035), (.0310, -.1070), (.0270, -.1010), (.0200, -.0800), (.0130, -.0560), (.0070, -.0340), (.0060, -.0220), (.0000, -.0080)], .0152)
FRAME = prism([(.0500, .0330), (.0660, .0250), (.0640, .0205), (.0440, .0100), (.0000, .0080), (-.0600, .0120), (-.1330, .0200), (-.1330, .0330)], .0134)
SLIDE = prism([(.052, .0335), (.0535, .054), (.047, .0640), (-.128, .0640), (-.149, .054), (-.149, .0335)], .0143)
GUARD = tube([(0, .0100, .0010), (0, -.0100, .0035), (0, -.0245, -.0030), (0, -.0275, -.0200), (0, -.0265, -.0420), (0, -.0190, -.0560), (0, -.0040, -.0610), (0, .0130, -.0620)], .0036)
MAG = [prism([(.0040, .0100), (.0400, .0110), (.0660, -.1030), (.0330, -.1070)], .0106), prism([(.0290, -.1050), (.0745, -.1005), (.0770, -.1100), (.0290, -.1150)], .0146)]
GUN = [GRIP, FRAME, SLIDE, GUARD]


def frame(x, z):
    z = np.array(z, float); z /= np.linalg.norm(z)
    x = np.array(x, float); x -= z * (x @ z); x /= np.linalg.norm(x)
    return np.stack([x, np.cross(z, x), z], 1)


def rot(v):
    t = np.linalg.norm(v)
    if t < 1e-9: return np.eye(3)
    k = v / t; X = np.array([(0, -k[2], k[1]), (k[2], 0, -k[0]), (-k[1], k[0], 0)])
    return np.eye(3) + np.sin(t) * X + (1 - np.cos(t)) * X @ X


LO = np.array([-.22, -.15, .0, .0] * 4 + [-.5, -.45, -.1, -.15]); HI = np.array([.24, 1.55, 1.85, 1.15] * 4 + [.6, .7, .95, 1.2])
PALM = np.array([(x, -.001, z) for x in (-.020, 0., .022) for z in (-.022, -.05, -.076)])


def samples(J):
    P, R, tag = [], [], []
    for i in range(5):
        r = TRAD if i == 4 else RAD[i]
        for k in range(3):
            for t in (.2, .5, .8, 1.):
                P.append(J[i, k] * (1 - t) + J[i, k + 1] * t); R.append(r[k] * (1 - t) + r[k + 1] * t); tag.append((i, k, t))
    return np.array(P), np.array(R), tag


def solve(name, W, R, ang, targets, contact, solids, keep=0., palm=True, prior=.12, wt=1.):
    """Gauss-Newton: reach the targets, touch what should touch, never go through anything, keep fingers natural"""
    W, a0 = np.array(W, float), np.array(ang, float)
    sd = lambda P: np.minimum.reduce([s(P) for s in solids])
    def un(p): return W + p[:3] * .01, rot(p[3:6] * .1) @ R, p[6:]
    tg = samples(np.zeros((5, 4, 3)))[2]
    ci = [tg.index(c) for c in contact]
    def res(p):
        w, r, a = un(p)
        J, _ = fk(w, r, a)
        P, rad, _ = samples(J)
        s = sd(P) - rad
        o = [np.maximum(-s - .0006, 0) * 1500, np.maximum(np.abs(s[ci]) - .0008, 0) * 350]
        if palm:
            o.append(np.maximum(.0125 - sd(PALM @ r.T + w), 0) * 900)
        for (i, k), q, g in targets:
            o.append((J[i, k] - np.array(q)) * 100 * g)
        o += [p[:3] * (.25 + keep), p[3:6] * (.25 + keep), (a - a0) * prior, np.maximum(LO - a, 0) * 12, np.maximum(a - HI, 0) * 12]
        o.append(np.maximum(a[[3, 7, 11, 15]] - a[[2, 6, 10, 14]] * .75 - .15, 0) * 3)        # the last joint follows the middle one
        return np.concatenate([np.ravel(q) for q in o])
    p = np.concatenate([np.zeros(6), a0]); lam = 1.; r0 = res(p); c0 = r0 @ r0
    for it in range(120):
        Jm = np.stack([(res(p + np.eye(26)[i] * 1e-5) - r0) / 1e-5 for i in range(26)], 1)
        H = Jm.T @ Jm
        ok = False
        for _ in range(8):
            q = p - np.linalg.solve(H + lam * np.eye(26), Jm.T @ r0); r1 = res(q); c1 = r1 @ r1
            if c1 < c0: ok = True; break
            lam *= 4
        if not ok or c0 - c1 < 1e-7: break
        p, r0, c0, lam = q, r1, c1, max(lam * .35, 1e-6)
    w, r, a = un(p); J, _ = fk(w, r, a); P, rad, _ = samples(J); s = sd(P) - rad
    print("pose %-12s deepest %.1f mm  worst gap %.1f mm  cost %.2f" % (name, max(0, -s.min() * 1000), np.abs(s[ci]).max() * 1000 if ci else 0, c0), flush=True)
    return w, r, a, J, c0


def quat(m):
    q = np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], 0.]); t = np.trace(m)
    if t > -.5:
        w = np.sqrt(max(1 + t, 1e-9)) / 2; return [*(q[:3] / (4 * w)), w]
    i = int(np.argmax(np.diag(m))); j, k = (i + 1) % 3, (i + 2) % 3
    s = np.sqrt(max(m[i, i] - m[j, j] - m[k, k] + 1, 1e-9)) * 2; o = np.zeros(4); o[i] = s / 4; o[j] = (m[j, i] + m[i, j]) / s; o[k] = (m[k, i] + m[i, k]) / s; o[3] = (m[k, j] - m[j, k]) / s
    return list(o)


def poses():
    out = {}
    MX = np.diag((-1., 1., 1.))
    def keep(name, side, s):
        w, r = s[0], s[1]
        if side == "l": w, r = MX @ w, MX @ r @ MX
        out[name] = dict(side=side, pos=[round(float(v), 5) for v in w], quat=[round(float(v), 5) for v in quat(r)], ang=[round(float(v), 4) for v in s[2]])
    curl = [.0, 1.0, 1.35, .65]
    Rr = frame((0, -.958, .287), (-.16, .287, .945))
    a = [.02, .35, .75, .30] + curl * 3 + [.1, .1, .15, .1]
    wrap = [(i, k, t) for i in (1, 2, 3) for k, t in ((1, .5), (2, .2), (2, .8))]
    thumb = [((4, 3), (-.0235, .0170, -.002), .8), ((4, 2), (-.0230, .0150, .022), .5)]
    base = [((0, 3), (-.0005, -.0080, -.0455), 2.5), ((1, 1), (.0245, -.0300, -.028), .15), ((1, 0), (.0290, -.0230, .024), .6), ((3, 0), (.0290, -.0620, .038), .4)]
    g = solve("grip_r", (.012, -.012, .113), Rr, a, base + thumb, wrap, GUN)
    keep("grip", "r", g)
    keep("pull", "r", solve("pull", g[0], g[1], g[2], [((0, 3), (-.0010, -.0085, -.0395), 3)] + [((i, k), g[3][i, k], 3) for i in (1, 2, 3, 4) for k in (1, 3)], [], GUN, 30.))
    keep("release", "r", solve("release", g[0], g[1], g[2], [((4, 3), (-.0245, .0060, .0120), 1.2)] + [((i, k), g[3][i, k], 3) for i in (0, 1, 2, 3) for k in (1, 3)], [], GUN, 3.))
    # the other hand goes over the first: same solver in a mirrored world
    mir = lambda s: (lambda P: s(P * (-1, 1, 1)))
    J = g[3]
    rh = [tube(J[i], (TRAD if i == 4 else RAD[i]).mean()) for i in range(5)] + [tube([g[0] + g[1] @ np.array((K0[i][0] * .5, 0, -.012)), J[i, 0]], .0145, .0115) for i in range(4)]
    solids = [mir(s) for s in GUN + rh + [tube([g[0] + g[1] @ np.array((0, 0, -.01)), g[0] + g[1] @ np.array((0, 0, .06))], .021)]]
    wrapl = [(i, k, t) for i in range(4) for k, t in ((1, .5), (2, .5))]
    sup = [((0, 0), (.0480, -.0300, .012), .35), ((3, 0), (.0480, -.0860, .036), .3), ((0, 3), (-.0150, -.0380, -.032), .3), ((4, 3), (.0225, .0040, -.030), .6), ((4, 2), (.0290, -.0030, .000), .3)]
    best = None
    for dx in (.058,):
        for yaw in (.15,):
            for pit in (-.1, .25):
                Rl = frame((-.10, -.93, .30 + pit), (yaw, .28 + pit, .90))
                q = solve("support_l", (dx, -.030 + pit * .05, .100), Rl, [.05, .55, .7, .3, 0, .55, .7, .3, 0, .55, .7, .3, -.05, .55, .7, .3, .2, .0, .1, .1], sup, wrapl, solids)
                if best is None or q[4] < best[4]: best = q
    l = best; print("support cost", l[4])
    keep("support", "l", l)
    # holding a magazine: base on the heel of the hand, index finger up its front edge
    ms = [mir(s) for s in MAG]
    Rm = frame((-.10, -.80, .55), (.30, -.55, .78))
    keep("mag", "l", solve("mag_l", (.046, -.128, .098), Rm, [.05, .35, .35, .15, 0, .9, 1.0, .5, 0, 1.0, 1.1, .5, -.05, 1.0, 1.1, .5, .1, .1, .2, .2],
        [((0, 3), (.0020, -.0420, .0070), 1.2), ((1, 3), (-.0175, -.0700, .030), .7), ((2, 3), (-.0180, -.0890, .040), .6), ((3, 3), (-.0200, -.1060, .050), .5), ((4, 3), (.0170, -.0600, .046), .7)], [(1, 2, .8), (2, 2, .8), (4, 2, .8)], ms))
    # palm over the top of the slide, fingers hooked on the far side
    sl = [mir(SLIDE), mir(FRAME)]
    Rk = frame((0, .10, -1), (.90, -.30, .08))
    keep("rack", "l", solve("rack_l", (.112, .048, .030), Rk, [.0, .15, 1.25, .5] * 4 + [.2, .1, .3, .2],
        [((1, 0), (.0230, .0765, .026), 1.), ((3, 0), (.0230, .0745, -.008), .5), ((0, 3), (-.0235, .0420, .043), .5), ((1, 3), (-.0235, .0400, .024), .6), ((2, 3), (-.0230, .0410, .006), .6), ((3, 3), (-.0225, .0450, -.010), .4), ((4, 3), (.0240, .0420, .052), .5)], [(1, 1, .5), (0, 2, .8), (1, 2, .8), (2, 2, .8), (4, 2, .8)], sl))
    shotgun_poses(keep, mir)
    small_poses(keep, mir)
    out["open"] = dict(side="l", ang=[.12, .18, .30, .15, .02, .24, .36, .18, -.07, .30, .42, .2, -.16, .34, .42, .2, .1, .0, .15, .1])
    out["loose"] = dict(side="l", ang=[.04, .50, .60, .28, .0, .60, .70, .32, -.03, .68, .76, .34, -.08, .72, .74, .32, .15, .15, .3, .2])
    out["fist"] = dict(side="l", ang=[.0, 1.35, 1.6, .8, .0, 1.4, 1.65, .85, .0, 1.42, 1.65, .85, .0, 1.42, 1.6, .85, .4, .45, .6, .6])
    rig = dict(knuckle=K0.tolist(), length=LEN.tolist(), thumb=T0.tolist(), thumb_length=TLEN.tolist(), thumb_basis=RB.T.tolist(), bind=BIND.tolist())
    json.dump(dict(rig=rig, poses=out), open(os.path.join(OUT, "hands.json"), "w"), indent=1)


def small_poses(keep, mir):
    """the radio held by its front, seen from behind; and a roll of bandage"""
    box = [mir(prism([(-.017, 0), (.017, 0), (.017, .150), (-.017, .150)], .029))]
    R = frame((.83, -.55, 0), (-.55, -.83, 0))
    keep("radio", "l", solve("radio_l", (-.034, .0035, .040), R, [.05, .55, .75, .35, 0, .60, .80, .35, 0, .65, .80, .35, -.05, .70, .80, .35, .3, .2, .3, .3],
        [((0, 3), (.0340, .1100, -.006), .8), ((1, 3), (.0340, .0880, -.010), .8), ((2, 3), (.0340, .0660, -.010), .7), ((3, 3), (.0340, .0460, -.006), .6), ((4, 3), (-.0360, .0820, -.004), .9)], [(0, 2, .8), (1, 2, .8), (2, 2, .8), (4, 2, .8)], box))
    roll = [tube([(-.023, 0, 0), (.023, 0, 0)], .0215)]
    keep("roll", "r", solve("roll_r", (0, .044, .070), np.eye(3), [.05, .75, .95, .45, 0, .75, .95, .45, 0, .80, .95, .45, -.05, .90, .95, .45, .3, .4, .4, .4],
        [((0, 3), (-.0150, -.0230, -.0180), .8), ((1, 3), (.0020, -.0250, -.0180), .8), ((4, 3), (-.0080, -.0200, .0230), .9)], [(0, 2, .5), (1, 2, .5), (2, 2, .2), (4, 2, .8)], roll))


def shotgun_poses(keep, mir):
    """left hand under the forend, and pinching a shell (shell: centre at the origin, brass towards +z)"""
    fore = tube([(0, .0262, -.1960), (0, .0262, -.3720)], .0230)
    best = None
    for a, b in ((-.30, .30), (-.10, .45), (-.45, .15)):
        R = frame((.10, .06, .99), (.86, a, b))
        W = np.array((0, .0262 - .0230 - .004, -.286)) - R @ np.array((0, -.016, -.062))
        wrap = [(i, k, t) for i in range(4) for k, t in ((0, .8), (1, .5), (2, .5))] + [(4, 2, .5)]
        q = solve("pump_l", W, R, [.03, .85, .80, .35, 0, .85, .80, .35, 0, .85, .80, .35, -.04, .85, .80, .35, .25, .10, .35, .35],
                  [((0, 3), (-.0200, .0420, -.3180), .25), ((3, 3), (-.0200, .0400, -.2560), .25), ((4, 3), (.0235, .0400, -.3080), .45), ((1, 0), (.0200, -.0060, -.2900), .15)], wrap, [mir(fore)])
        if best is None or q[4] < best[4]: best = q
    keep("pump", "l", best)
    sh = [mir(tube([(0, 0, -.034), (0, 0, .034)], .0106))]
    R = frame((.10, -.25, .96), (.72, -.66, -.10))
    W = -R @ np.array((-.010, -.034, -.112)) + np.array((0, 0, .024))
    keep("shell", "l", solve("shell_l", W, R, [.05, .80, .75, .35, .0, .85, .80, .35, .0, 1.05, 1.0, .5, -.05, 1.15, 1.1, .5, .35, .30, .30, .35],
        [((0, 3), (-.0110, .0050, .0060), .8), ((1, 3), (-.0120, .0030, .0240), .7), ((4, 3), (.0100, .0050, .0160), 1.0)], [(0, 2, .8), (1, 2, .8), (4, 2, .8)], sh, palm=False))


if __name__ == "__main__":
    t = time.time()
    for w in sys.argv[sys.argv.index("--") + 1:]:
        globals()[w]()
    print("HANDS DONE %.1fs" % (time.time() - t), flush=True)
