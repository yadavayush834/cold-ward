"""Generates every texture for the game. Run: blender --background --python tools/textures.py"""
import os, struct, zlib, time
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "tex")
os.makedirs(OUT, exist_ok=True)


def png(name, a):
    a = np.clip(a * 255 + .5, 0, 255).astype(np.uint8)
    if a.ndim == 2:
        a = a[..., None]
    h, w, c = a.shape
    raw = np.zeros((h, w * c + 1), np.uint8)
    raw[:, 1:] = a.reshape(h, -1)
    ch = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(os.path.join(OUT, name + ".png"), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {1: 0, 3: 2, 4: 6}[c], 0, 0, 0))
                + ch(b"IDAT", zlib.compress(raw.tobytes(), 4)) + ch(b"IEND", b""))


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= .0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - .055)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    if np.ndim(t) == 2 and (np.ndim(a) in (1, 3) or np.ndim(b) in (1, 3)):
        t = t[..., None]
    return a * (1 - t) + b * t


def col(*c):
    return np.array(c, np.float32)


def noise(n, beta, seed, lo=1., hi=1e9, ax=1., ay=1.):
    """seamless spectral noise, mean .5, soft range 0..1"""
    r = np.random.default_rng(seed)
    f = np.fft.rfft2(r.standard_normal((n, n)).astype(np.float32))
    fy = np.fft.fftfreq(n)[:, None] * n * ay
    fx = np.fft.rfftfreq(n)[None, :] * n * ax
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1
    amp = k ** (-beta / 2) * (k >= lo) * (k <= hi)
    amp[0, 0] = 0
    x = np.fft.irfft2(f * amp, s=(n, n))
    return np.clip(x / x.std() * .17 + .5, 0, 1).astype(np.float32)


def worley(n, cells, seed, warp=None):
    r = np.random.default_rng(seed)
    px, py = r.random((cells, cells)), r.random((cells, cells))
    g = (np.arange(n) + .5) / n * cells
    X, Y = np.meshgrid(g, g)
    if warp is not None:
        X, Y = X + warp[0], Y + warp[1]
    ix, iy = np.floor(X).astype(int), np.floor(Y).astype(int)
    f1, f2 = np.full((n, n), 9., np.float32), np.full((n, n), 9., np.float32)
    cid = np.zeros((n, n), np.float32)
    rid = r.random((cells, cells))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = (ix + dx) % cells, (iy + dy) % cells
            d = np.hypot(ix + dx + px[cy, cx] - X, iy + dy + py[cy, cx] - Y)
            new = d < f1
            f2 = np.where(new, f1, np.minimum(f2, d))
            cid = np.where(new, rid[cy, cx], cid)
            f1 = np.where(new, d, f1)
    return f1.astype(np.float32), f2.astype(np.float32), cid


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx / l, dy / l, 1 / l], -1) * .5 + .5


def save(name, alb, h, rough, metal=0., strength=8., ao=None):
    n = h.shape[0]
    blur = noise_blur(h, max(2, n // 256))
    a = np.clip(1 - (blur - h) * 1.6, .25, 1) if ao is None else ao
    png(name + "_a", srgb(alb))
    png(name + "_n", normal(h, strength * n / 1024))
    png(name + "_orm", np.stack([a, np.broadcast_to(rough, h.shape), np.broadcast_to(np.float32(metal), h.shape)], -1))
    print("tex", name, n, flush=True)


def noise_blur(h, r):
    n = h.shape[0]
    fy, fx = np.fft.fftfreq(n)[:, None], np.fft.rfftfreq(n)[None, :]
    return np.fft.irfft2(np.fft.rfft2(h) * np.exp(-2 * (np.pi * r) ** 2 * (fx * fx + fy * fy)), s=(n, n))


def uvgrid(n):
    g = (np.arange(n, dtype=np.float32) + .5) / n
    return np.meshgrid(g, g)  # x right, y down


def tiles(n, count, gap, seed):
    X, Y = uvgrid(n)
    tx, ty = X * count, Y * count
    ix, iy = np.floor(tx).astype(int), np.floor(ty).astype(int)
    fx, fy = tx - ix, ty - iy
    e = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy))
    r = np.random.default_rng(seed)
    R = [r.random((count, count)).astype(np.float32)[iy, ix] for _ in range(4)]
    return e, ss(gap * .4, gap, e), R, ix, iy, fx, fy


def wall(n=2048):  # 3.2 m square, row 0 is the ceiling
    X, Y = uvgrid(n)
    y = (1 - Y) * 3.2
    n1, n2, n3 = noise(n, 2.2, 1), noise(n, 1.2, 2, 30), noise(n, 2.0, 3, 5)
    st = noise(n, 1.8, 4, 1, 1e9, .55, 14)  # vertical streaks
    e, g, R, *_ = tiles(n, 20, .034, 5)
    f1, f2, _ = worley(n, 34, 6, (noise(n, 2, 7) * 1.4, noise(n, 2, 8) * 1.4))
    crack = ss(.05, .008, f2 - f1) * (R[1] > .80)
    dome = np.sqrt(np.clip(e * 9, 0, 1))
    c = mix(col(.30, .36, .33), col(.40, .45, .41), R[0]) * (.86 + .28 * n3)[..., None]
    c = np.where((R[0] > .955)[..., None], col(.34, .31, .22) * (.8 + .4 * n3)[..., None], c)
    miss = R[2] > .972
    grout = col(.085, .075, .06) * (.6 + .8 * n2)[..., None]
    ta = mix(grout, c, g) * (1 - .75 * crack)[..., None]
    th = g * .52 + dome * .08 + R[3] * .05 - crack * .22 + n3 * .03
    tr = mix(np.full_like(n1, .92), .10 + .20 * n2 + .12 * n1, g)
    bed = col(.25, .215, .17) * (.4 + n2)[..., None]
    ta = np.where(miss[..., None], bed, ta)
    th = np.where(miss, .10 + n2 * .22, th)
    tr = np.where(miss, .95, tr)
    pf = noise(n, 2.6, 9, 2) + (y - 2.4) * .05
    peel, edge = ss(.585, .597, pf), ss(.555, .585, pf)
    pc = mix(col(.46, .43, .34), col(.36, .35, .285), n1) * (.88 + .24 * n3)[..., None]
    pa = mix(pc, col(.29, .265, .235) * (.45 + n2)[..., None], peel) + (edge * (1 - peel))[..., None] * .07
    hair1, hair2, _ = worley(n, 7, 10, (noise(n, 2.4, 11) * 1.6, noise(n, 2.4, 12) * 1.6))
    hc = ss(.016, .003, hair2 - hair1) * ss(.42, .6, n1)
    pa = pa * (1 - .7 * hc)[..., None]
    ph = .55 - peel * .34 + edge * (1 - peel) * .16 + n2 * .06 + n3 * .06 - hc * .25
    pr = mix(.50 + .14 * n2, np.full_like(n1, .94), peel)
    low, rail = y < 1.44, (y >= 1.44) & (y < 1.52)
    a = np.where(low[..., None], ta, np.where(rail[..., None], col(.055, .07, .07) * (.6 + .8 * n2)[..., None], pa))
    h = np.where(low, th, np.where(rail, .95 + n2 * .03, ph))
    r = np.where(low, tr, np.where(rail, .32 + .2 * n2, pr))
    gr = ss(.50, .80, st) * .66 + ss(.55, 0, y) * ss(.3, .62, n1) * .85 + ss(2.45, 3.2, y) * ss(.42, .68, n1) * .8
    gr = np.clip(gr * (.7 + .6 * n2), 0, .9)
    a = mix(a, col(.040, .030, .020), gr)
    save("wall", a, h, np.clip(mix(r, np.full_like(r, .80), gr * .6), .04, 1), 0, 9)


def floor(n=2048):  # 4 m square, 25 cm terrazzo tiles
    n1, n2, n3 = noise(n, 2.2, 21), noise(n, 1.0, 22, 40), noise(n, 2.1, 23, 4)
    e, g, R, ix, iy, fx, fy = tiles(n, 16, .018, 24)
    f1, f2, cid = worley(n, 260, 25)
    chip = ss(.46, .40, f1) * (cid > .35)
    ck = ((ix + iy) % 2).astype(np.float32)
    base = mix(col(.30, .285, .24), col(.115, .135, .13), ck) * (.80 + .34 * R[0])[..., None]
    a = mix(base, base * 1.0 + (cid[..., None] - .5) * col(.22, .20, .17), chip * .8)
    a = mix(col(.03, .026, .02) * np.ones((n, n, 1), np.float32), a, g) * (.78 + .44 * n2)[..., None]
    c1, c2, _ = worley(n, 9, 26, (noise(n, 2.2, 27) * 1.8, noise(n, 2.2, 28) * 1.8))
    crack = ss(.018, .004, c2 - c1) * ss(.48, .60, n3)
    broke = ss(.655, .665, n3) * (R[1] > .3)
    a = mix(a, col(.10, .09, .075) * (.4 + n2)[..., None], broke) * (1 - .8 * crack)[..., None]
    dirt = ss(.42, .74, n1)
    a = mix(a, col(.036, .028, .019), dirt * .78)
    wet = ss(.585, .625, noise(n, 3.0, 29, 1))
    h = (g * .22 + n2 * .05 + n3 * .05 - broke * .2 - crack * .2 + R[2] * .035) * (1 - wet * .9) + wet * .12
    r = mix(.26 + .30 * n2 + dirt * .28 + broke * .3, np.full_like(n1, .025), wet)
    save("floor", a * (1 - .48 * wet)[..., None], h, np.clip(r, .02, 1), 0, 6, ao=np.ones_like(h))


def ceiling(n=1024):  # 2.4 m
    n1, n2 = noise(n, 2.3, 31), noise(n, .8, 32, 60)
    e, g, R, *_ = tiles(n, 4, .03, 33)
    f1, _, _ = worley(n, 120, 34)
    hole = ss(.26, .15, f1)
    a = col(.43, .42, .37) * (.72 + .36 * R[0])[..., None] * (.84 + .32 * n2)[..., None] * (1 - .6 * hole)[..., None]
    s = noise(n, 2.9, 35, 1)
    a = mix(a, col(.17, .10, .045), ss(.56, .66, s) * .7 + ss(.03, .0, np.abs(s - .575)) * .5)
    a = mix(col(.16, .16, .155) * np.ones((n, n, 1), np.float32), a, g)
    save("ceiling", a, g * .5 + n2 * .06 - hole * .14, .93, 0, 5)


def concrete(n=2048):
    n1, n2, n3 = noise(n, 2.4, 41), noise(n, 1., 42, 40), noise(n, 2., 43, 6)
    c1, c2, _ = worley(n, 6, 44, (noise(n, 2.2, 45) * 1.8, noise(n, 2.2, 46) * 1.8))
    cr = ss(.014, .003, c2 - c1) * ss(.45, .58, n1)
    p1, _, pid = worley(n, 90, 47)
    pit = ss(.20, .10, p1) * (pid > .72)
    a = mix(col(.22, .21, .19), col(.115, .11, .105), n1) * (.62 + .76 * (n2 * .5 + n3 * .5))[..., None] * (1 - .8 * cr)[..., None] * (1 - .5 * pit)[..., None]
    save("concrete", a, n2 * .18 + n3 * .25 - cr * .4 - pit * .35, np.clip(.78 + .2 * n2, 0, 1), 0, 7)


def metals(n=1024):
    n1, n2, n3 = noise(n, 2.2, 51), noise(n, 1., 52, 40), noise(n, 2., 53, 5)
    br = noise(n, .7, 54, 1, 1e9, 1, 34)
    sm = ss(.52, .78, n1)
    a = mix(col(.56, .57, .565) * (.86 + .22 * br)[..., None], col(.17, .15, .12), sm * .55)
    save("steel", a, br * .10 + n2 * .03, np.clip(.20 + .20 * br + .30 * sm + .08 * n2, .05, 1), mix(np.full_like(n1, 1.), np.full_like(n1, .55), sm), 2.2)
    rust = ss(.545, .60, n1 * .5 + n3 * .5)
    ed = ss(.52, .545, n1 * .5 + n3 * .5) * (1 - rust)
    p = col(.33, .345, .31) * (.84 + .3 * n3)[..., None]
    ru = mix(col(.17, .055, .017), col(.055, .024, .014), n2) * (.6 + .9 * n2)[..., None]
    save("paint", mix(p, ru, rust), .5 - rust * .22 + rust * n2 * .3 + ed * .12 + n2 * .03, mix(.34 + .18 * n2, np.full_like(n1, .95), rust), mix(np.full_like(n1, 0.), np.full_like(n1, .25), rust), 7)
    # gun metal: phosphate finish with holster wear and hairline scratches
    sc = np.zeros((n, n), np.float32)
    r = np.random.default_rng(55)
    for _ in range(150):
        x, y, t, l = r.random() * n, r.random() * n, r.normal(.2, .5), r.integers(20, 260)
        k = np.arange(l * 2) / 2
        sc[(y + np.sin(t) * k).astype(int) % n, (x + np.cos(t) * k).astype(int) % n] = max(.3, r.random())
    a = col(.036, .037, .040) * (.75 + .5 * n2)[..., None] + (sc * .16)[..., None] + (ss(.70, .85, n3) * .02)[..., None]
    save("gun", a, n2 * .10 - sc * .12, np.clip(.34 + .20 * n2 - sc * .12 + .10 * ss(.5, .7, n1), .05, 1), .92, 1.6)
    save("polymer", col(.020, .020, .021) * (.8 + .4 * n2)[..., None], noise(n, .3, 56, 90, 300) * .5, .62 + .15 * n2, 0, 2.6)
    wg = noise(n, 1.6, 57, 1, 1e9, 1.2, 14)
    ch = ss(.60, .62, n3 * .7 + n1 * .3)
    d = mix(col(.085, .145, .155) * (.85 + .3 * n2)[..., None], col(.20, .13, .07) * (.45 + wg)[..., None], ch)
    save("door", mix(d, col(.02, .017, .013), ss(.5, .8, n1) * .6), .5 - ch * .25 + wg * ch * .15 + n2 * .03, mix(.34 + .2 * n2, np.full_like(n1, .88), ch), 0, 6)
    X, Y = uvgrid(n)
    wv = np.sin(X * n * np.pi / 2.5) * np.sin(Y * n * np.pi / 2.5)
    st = noise(n, 2.8, 58, 1)
    c = col(.44, .45, .42) * (.72 + .5 * n1)[..., None]
    c = mix(mix(c, col(.20, .125, .06), ss(.55, .72, st) * .7), col(.075, .008, .006), ss(.66, .70, noise(n, 2.6, 59, 1)) * .9)
    save("cloth", c, noise(n, 3., 60, 2) * .9 + wv * .04 + n2 * .05, .95, 0, 9)
    rb = noise(n, 1.4, 61, 6)
    save("glove", col(.028, .029, .031) * (.7 + .7 * rb)[..., None], rb * .3 + wv * .05, .52 + .3 * rb, 0, 4)


def flesh(n=1024):
    """packed noise for the body shader. a: r broad, g veins, b muscle fibre, a grain"""
    w = (noise(n, 2.4, 71, 2) * 2.6, noise(n, 2.4, 72, 2) * 2.6)
    f1, f2, _ = worley(n, 6, 73, w)
    g1, g2, _ = worley(n, 15, 74, w)
    vein = np.maximum(ss(.075, .0, f2 - f1), ss(.06, .0, g2 - g1) * .6)
    fib = noise(n, 1.1, 75, 3, 1e9, 12, 1)
    png("flesh", np.stack([noise(n, 2.5, 76, 2), noise_blur(vein, 1.2), fib, noise(n, 1.1, 77, 24)], -1))

    png("flesh_n", normal(noise_blur(noise(n, 2.0, 78, 5) * .55 + noise_blur(vein, 1.6) * .16 + noise(n, 1.0, 79, 40) * .16 - ss(.03, .0, g2 - g1) * .05, .8), 9))
    print("tex flesh", flush=True)


def holes():
    n = 512
    X, Y = uvgrid(n)
    X, Y = X * 2 - 1, Y * 2 - 1
    R = np.hypot(X, Y)
    for i in range(3):
        f1, f2, cid = worley(n, 7, 500 + i, (noise(n, 2, 510 + i) * .8, noise(n, 2, 520 + i) * .8))
        jag = (cid - .5) * .34 + (noise(n, 2, 530 + i, 4) - .5) * .22
        chip, hole = ss(.44, .41, R + jag), ss(.135, .10, R + (noise(n, 2, 540 + i, 3) - .5) * .08)
        crack = ss(.05, .01, f2 - f1) * ss(.92, .35, R) * (1 - chip)
        g = noise(n, 1.2, 550 + i, 6)
        a = mix(col(.36, .33, .28) * (.45 + g)[..., None], col(.004, .004, .004), np.maximum(hole, crack * .9))
        h = .6 - chip * (.34 - .22 * g) - hole * .6 - crack * .3
        png(f"hole{i}_a", np.concatenate([srgb(a), np.maximum(chip, crack * .85)[..., None]], -1))
        png(f"hole{i}_n", normal(noise_blur(h, 1), 9))
        png(f"hole{i}_orm", np.stack([1 - hole * .9, np.full_like(h, .95), np.zeros_like(h)], -1))
    hole, rim = ss(.19, .15, R), ss(.42, .20, R)
    a = mix(col(.42, .42, .42) * np.ones((n, n, 1), np.float32), col(.003, .003, .003), hole)
    png("dent_a", np.concatenate([srgb(a), ss(.40, .30, R + (noise(n, 2, 560, 3) - .5) * .12)[..., None]], -1))
    png("dent_n", normal(noise_blur(rim * .5 * ss(.1, .3, R) - hole * .5, 2), 9))
    png("dent_orm", np.stack([1 - hole * .9, np.full_like(R, .32), 1 - hole], -1))
    print("tex holes", flush=True)


def sprites():
    n = 512
    X, Y = uvgrid(n)
    X, Y = X * 2 - 1, Y * 2 - 1
    R, A = np.hypot(X, Y), np.arctan2(Y, X)
    for i in range(3):  # smoke / mist puffs
        d = noise(n, 2.7, 600 + i, 2)
        png(f"puff{i}", np.stack([np.ones_like(R)] * 3 + [np.clip(ss(1, .05, R + (d - .5) * .9) * (d * 1.5 - .15), 0, 1)], -1))
    for i in range(3):  # muzzle flash
        r = np.random.default_rng(610 + i)
        s = sum(np.maximum(0, np.cos((A - r.random() * 6.283) * .5)) ** r.uniform(40, 160) * r.uniform(.3, .8) for _ in range(9))
        f = np.clip(ss(.12 + s * .8, 0, R + (noise(n, 2, 620 + i, 3) - .5) * .12) * 1.4, 0, 1)
        core = ss(.26, .0, R)
        png(f"flash{i}", np.stack([np.clip(f + core, 0, 1), np.clip(f ** 1.6 * .72 + core, 0, 1), np.clip(f ** 3 * .35 + core * .85, 0, 1), np.clip(f + core, 0, 1)], -1))
    # torch cookie: hot centre, reflector rings, dirt on the lens
    ring = .5 + .5 * np.sin(R * 38 + (noise(n, 2, 630, 2) - .5) * 3)
    c = (ss(1, .84, R) * (.24 + .10 * ring) + ss(.62, .05, R) * .62 + ss(.22, 0, R) * .2) * (.80 + .4 * noise(n, 2.4, 631, 2))
    png("cookie", np.stack([c, c * .975, c * .92], -1))
    print("tex sprites", flush=True)

import sys
JOBS = dict(wall=wall, floor=floor, ceiling=ceiling, concrete=concrete, metals=metals, flesh=flesh, holes=holes, sprites=sprites)
if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(JOBS)
    t = time.time()
    for w in want:
        JOBS[w]()
    print("TEXTURES DONE", *want, "%.1fs" % (time.time() - t), flush=True)
