"""Blood decals built from thousands of small warped drops. blender -b -P tools/blood.py -- splat spray drip pool"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from textures import png, srgb, ss, mix, col, noise, noise_blur, normal, uvgrid

N = 1024


class Canvas:
    """height field of liquid; each drop only touches its own window, so thousands are cheap"""
    def __init__(s, seed, warp=.030):
        s.m = np.zeros((N, N), np.float32)
        s.r = np.random.default_rng(seed)
        X, Y = uvgrid(N)
        s.X = X * 2 - 1 + (noise(N, 2.6, seed + 1, 2) - .5) * warp * 2 + (noise(N, 2.6, seed + 2, 12) - .5) * warp * .45
        s.Y = 1 - Y * 2 + (noise(N, 2.6, seed + 3, 2) - .5) * warp * 2 + (noise(N, 2.6, seed + 4, 12) - .5) * warp * .45
        s.pad = warp * 1.6 + .01

    def drop(s, x, y, rad, ang=0., st=1., h=1.):
        e = rad * st + s.pad
        i0, i1 = int((x - e + 1) / 2 * N), int((x + e + 1) / 2 * N) + 1
        j0, j1 = int((1 - y - e) / 2 * N), int((1 - y + e) / 2 * N) + 1
        i0, j0, i1, j1 = max(i0, 0), max(j0, 0), min(i1, N), min(j1, N)
        if i0 >= i1 or j0 >= j1:
            return
        c, q = np.cos(ang), np.sin(ang)
        X, Y = s.X[j0:j1, i0:i1] - x, s.Y[j0:j1, i0:i1] - y
        d = np.hypot((X * c + Y * q) / st, Y * c - X * q) / rad
        w = s.m[j0:j1, i0:i1]
        np.maximum(w, np.sqrt(np.clip(1 - d * d, 0, 1)) * h * min(1, .35 + rad * 14), out=w)

    def run(s, x, y, dx, dy, L, w0, w1, wob=.01):
        n = max(8, int(L / max(w1, .004) * 1.6))
        ph = s.r.random() * 6
        for k in np.linspace(0, 1, n):
            o = np.sin(k * 9 + ph) * wob * k
            s.drop(x + dx * L * k - dy * o, y + dy * L * k + dx * o, w0 + (w1 - w0) * k, np.arctan2(dy, dx), 1.7, .8)

    def save(s, name, thin=0., seed=0, fresh=(.165, .0050, .0040)):
        g, b = noise(N, 2.4, seed + 50, 3), noise(N, 1.2, seed + 51, 30)
        m = s.m
        m = noise_blur(m, 1.6)
        al = ss(.05, .24, m)
        t = np.clip(m * (.55 + .9 * g), 0, 1)
        a = mix(col(*fresh), col(fresh[0] * .24, .0014, .0012), np.clip(t * 1.15 - .1, 0, 1))
        a = mix(a, col(.024, .001, .0008), al * (1 - ss(.0, .5, m)) * .6)   # dried rim
        al = al * (1 - thin * ss(.35, .75, g) * (1 - t))
        png(name + "_a", np.concatenate([srgb(a * (.8 + .4 * b)[..., None]), al[..., None]], -1))
        png(name + "_n", normal(noise_blur(m, 1.5) * .55 + g * .10 * al, 9))
        png(name + "_orm", np.stack([np.ones_like(m), np.clip(.05 + .16 * (1 - t) + .08 * b, .03, 1), np.zeros_like(m)], -1))
        print("blood", name, flush=True)


def splat():
    for i in range(4):
        c = Canvas(1000 + i * 10, .022)
        r = c.r
        lean = r.random() * 6.283
        for _ in range(60):      # ragged core out of many small overlapping drops
            a, d = r.random() * 6.283, abs(r.normal(0, .085))
            c.drop(np.cos(a) * d, np.sin(a) * d, r.uniform(.012, .060), a, r.uniform(1, 1.8), r.uniform(.6, 1))
        for _ in range(26):      # broken streaks
            a = lean + r.normal(0, 1.1)
            L, d, w = r.uniform(.08, .42), r.uniform(.04, .16), r.uniform(.003, .010)
            for k in np.linspace(0, 1, 16):
                if r.random() < .72 - .3 * k:
                    c.drop(np.cos(a) * (d + L * k), np.sin(a) * (d + L * k), w * (1.1 - .6 * k), a, r.uniform(1.5, 4))
        for _ in range(1500):    # mist: mostly tiny
            a = lean + r.normal(0, 1.5)
            d = .06 + .88 * r.random() ** 1.15
            c.drop(np.cos(a) * d, np.sin(a) * d, .0016 + .013 * r.random() ** 5 * (1.3 - d), a, 1 + r.random() * 2.2 * d)
        c.save(f"splat{i}", .35, i)


def spray():
    for i in range(3):
        c = Canvas(1100 + i * 10, .025)
        r = c.r
        for _ in range(2600):
            d = r.random() ** .85
            x = r.normal(0, .035 + .27 * d)
            c.drop(x, -.92 + 1.66 * d, .0018 + .024 * r.random() ** 4.5 * (1.1 - d * .75), np.arctan2(1.8, x * 1.7), 1.2 + r.random() * 3.6)
        for _ in range(34):
            c.drop(r.normal(0, .05), -.86 + r.random() * .2, r.uniform(.008, .038), 1.57, r.uniform(1.2, 2.6))
        c.save(f"spray{i}", .3, 10 + i)


def drip():
    for i in range(3):
        c = Canvas(1200 + i * 10, .020)
        r = c.r
        for _ in range(110):
            c.drop(r.normal(0, .15), .60 + r.normal(0, .085), r.uniform(.006, .040), r.random() * 3, r.uniform(1, 2))
        for _ in range(900):
            a, d = r.random() * 6.283, abs(r.normal(0, .30))
            c.drop(np.cos(a) * d, .58 + np.sin(a) * d * .8, .0016 + .011 * r.random() ** 5, a, 1 + r.random() * 1.6)
        for _ in range(17):
            w = r.uniform(.0035, .0085)
            c.run(r.normal(0, .16), .60 + r.normal(0, .05), 0, -1, r.uniform(.12, 1.32) * r.random() ** .4, w, w * .75, .006)
            X, Y = 0, 0
        c.save(f"drip{i}", .25, 20 + i)


def pool():
    X, Y = uvgrid(N)
    X, Y = X * 2 - 1, Y * 2 - 1
    for i in range(2):
        c = Canvas(1300 + i * 10, .02)
        a = np.hypot(X, Y) + (noise(N, 3.6, 1400 + i, 1) - .5) * .75 + (noise(N, 2.6, 1410 + i, 5) - .5) * .06
        c.m = np.sqrt(np.clip((.72 - a) * 9, 0, 1)) * ss(1, .94, np.maximum(abs(X), abs(Y)))
        for _ in range(160):
            q, d = c.r.random() * 6.283, c.r.uniform(.6, .95)
            c.drop(np.cos(q) * d, np.sin(q) * d, .002 + .012 * c.r.random() ** 3)
        c.save(f"pool{i}", 0, 30 + i, (.135, .0045, .0036))
    s = noise(N, 1.3, 1420, 1, 1e9, .8, 12)
    c = Canvas(1430)
    c.m = ss(.44, .74, s + .20 - np.abs(X) * .42) * ss(.60, .30, np.abs(X) + (noise(N, 2.8, 1421) - .5) * .45) * ss(.98, .45, np.abs(Y) + (s - .5) * .5) * .8
    c.save("smear", .5, 40)


def jet():
    """blood in mid air: strings and sheets thrown up from the bottom edge"""
    for i in range(4):
        c = Canvas(1500 + i * 10, .016)
        r = c.r
        for q in range(13):
            a = r.normal(0, .30); L = r.uniform(.7, 1.75); w = r.uniform(.012, .034); bend = r.normal(0, .35); ph = r.random() * 6
            for k in np.linspace(0, 1, 90):
                g = a + bend * k * k
                x, y = np.sin(g) * L * k, -.94 + np.cos(g) * L * k
                fat = (1 - k) ** .6 * (.65 + .5 * np.sin(k * 21 + ph) ** 2) + .10
                if r.random() < 1.02 - .45 * k * k: c.drop(x, y, w * fat, np.pi / 2 - g, 1.9, .9)
            for _ in range(5):
                k = 1 + r.random() * .22; c.drop(np.sin(a + bend) * L * k + r.normal(0, .02), -.94 + np.cos(a + bend) * L * k, w * r.uniform(.25, .75), np.pi / 2 - a, r.uniform(1, 1.8))
        for _ in range(170):                 # the thin sheet between the strings
            d = r.random() ** 1.6 * .75; a = r.normal(0, .26)
            c.drop(np.sin(a) * d, -.95 + np.cos(a) * d, r.uniform(.015, .055) * (1 - d), np.pi / 2 - a, r.uniform(1, 2.2), r.uniform(.25, .6))
        for _ in range(900):
            d = .15 + 1.7 * r.random(); a = r.normal(0, .36)
            c.drop(np.sin(a) * d, -.95 + np.cos(a) * d, .0020 + .016 * r.random() ** 5, np.pi / 2 - a, 1 + r.random() * 2.5)
        e = np.maximum(np.abs(uvgrid(N)[0] * 2 - 1), np.abs(uvgrid(N)[1] * 2 - 1))
        c.m *= ss(1., .93, e)
        c.save(f"jet{i}", .45, 60 + i, (.27, .0072, .0050))


if __name__ == "__main__":
    t = time.time()
    for w in sys.argv[sys.argv.index("--") + 1:]:
        globals()[w]()
    print("BLOOD DONE %.1fs" % (time.time() - t), flush=True)
