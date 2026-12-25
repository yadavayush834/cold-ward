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

def wardwall(n=2048):  # 3.2 m square, row 0 is the ceiling: vinyl dado, rubber rail, old emulsion above
    X, Y = uvgrid(n)
    y = (1 - Y) * 3.2
    n1, n2, n3 = noise(n, 2.2, 101), noise(n, 1.2, 102, 30), noise(n, 2.0, 103, 5)
    st = noise(n, 1.8, 104, 1, 1e9, .55, 14)
    pf = noise(n, 2.5, 105, 2) + (y - 2.5) * .06 + ss(1.25, 1.0, y) * -.1
    peel, edge = ss(.600, .611, pf), ss(.570, .600, pf)
    plaster = col(.30, .285, .255) * (.45 + n2)[..., None]
    under = col(.17, .235, .215) * (.8 + .4 * n3)[..., None]                       # an older coat of green shows round the damage
    pc = mix(col(.50, .49, .44), col(.40, .395, .345), n1) * (.90 + .20 * n3)[..., None]
    a = mix(mix(pc, under, edge), plaster, peel)
    f1, f2, _ = worley(n, 5, 106, (noise(n, 2.4, 107) * 1.8, noise(n, 2.4, 108) * 1.8))
    hc = ss(.012, .003, f2 - f1) * ss(.46, .60, n1)
    a = a * (1 - .75 * hc)[..., None]
    h = .5 - peel * .30 + edge * (1 - peel) * .10 + n2 * .05 + n3 * .05 - hc * .25
    r = mix(.46 + .16 * n2, np.full_like(n1, .95), peel)
    low, rail = y < 1.02, (y >= 1.02) & (y < 1.14)
    sc = noise(n, 1.0, 109, 4, 1e9, 1, 26)                                          # trolley scuffs run along the wall
    scuff = ss(.62, .74, sc) * ss(.10, .30, y) * ss(1.0, .80, y)
    v = mix(col(.150, .225, .250), col(.115, .185, .210), n1) * (.88 + .24 * n3)[..., None]
    v = mix(v, col(.045, .045, .045), scuff * .8)
    seam = ss(.0016, .0006, np.abs((X * 2) % 1 - .5) * .5)
    a = np.where(low[..., None], v * (1 - .6 * seam)[..., None], np.where(rail[..., None], col(.085, .10, .105) * (.7 + .6 * n2)[..., None], a))
    h = np.where(low, .52 + n2 * .03 - seam * .2 + scuff * .03, np.where(rail, .80 + .12 * np.sin(np.clip((y - 1.02) / .12, 0, 1) * np.pi) + n2 * .02, h))
    r = np.where(low, .30 + .22 * n2 + scuff * .25, np.where(rail, .42 + .2 * n2, r))
    gr = np.clip((ss(.52, .82, st) * .55 + ss(.40, 0, y) * ss(.32, .62, n1) * .85 + ss(2.6, 3.2, y) * ss(.44, .68, n1) * .8) * (.7 + .6 * n2), 0, .9)
    a = mix(a, col(.045, .034, .022), gr)
    save("wardwall", a, h, np.clip(mix(r, np.full_like(r, .82), gr * .6), .04, 1), 0, 9)


def lino(n=2048):  # 4 m square sheet flooring, welded seams, wheel tracks
    X, Y = uvgrid(n)
    n1, n2, n3 = noise(n, 2.2, 111), noise(n, 1.0, 112, 40), noise(n, 2.1, 113, 4)
    mar = noise(n, 1.7, 114, 10, 1e9, 1, 3)
    a = mix(col(.150, .200, .180), col(.235, .280, .250), ss(.3, .7, mar)) * (.86 + .28 * n2)[..., None]
    fleck = ss(.72, .80, noise(n, .6, 115, 60, 400))
    a = mix(a, col(.42, .43, .38), fleck * .35)
    seam = ss(.0022, .0010, np.abs((X * 2) % 1 - .5) * .5) + ss(.0022, .0010, np.abs(Y - .5))
    a = mix(a, col(.05, .06, .055), np.clip(seam, 0, 1) * .8)
    tr = noise(n, 1.2, 116, 3, 1e9, 22, 1)                                          # scuffs from trolley wheels
    scuff = ss(.64, .78, tr) * ss(.40, .60, n3)
    a = mix(a, col(.035, .035, .032), scuff * .55)
    dirt = ss(.44, .76, n1)
    a = mix(a, col(.042, .034, .024), dirt * .70)
    wet = ss(.600, .640, noise(n, 3.0, 117, 1))
    lift = ss(.70, .72, noise(n, 2.4, 118, 3))
    a = mix(a, col(.09, .08, .065) * (.5 + n2)[..., None], lift)
    h = (.5 + n2 * .03 + n3 * .05 + mar * .015 - seam * .12 - lift * .2) * (1 - wet * .9) + wet * .45
    r = mix(.24 + .20 * n2 + dirt * .34 + scuff * .15 + lift * .4, np.full_like(n1, .03), wet)
    save("lino", a * (1 - .45 * wet)[..., None], h, np.clip(r, .02, 1), 0, 6, ao=np.ones_like(h))


def brick(n=2048):  # 3 m square painted brick, 40 courses
    X, Y = uvgrid(n)
    n1, n2, n3 = noise(n, 2.2, 121), noise(n, 1.1, 122, 30), noise(n, 2.0, 123, 5)
    rows, cols = 40, 13
    ty = Y * rows + (noise(n, 2.2, 124, 8) - .5) * .12
    iy = np.floor(ty).astype(int)
    tx = X * cols + (iy % 2) * .5 + (noise(n, 2.2, 125, 8) - .5) * .05
    ix = np.floor(tx).astype(int)
    fx, fy = tx - ix, ty - iy
    e = np.minimum(np.minimum(fx, 1 - fx) * 3.07, np.minimum(fy, 1 - fy))
    r = np.random.default_rng(126)
    R = [r.random((rows, cols)).astype(np.float32)[iy % rows, ix % cols] for _ in range(3)]
    g = ss(.05, .16, e + (n2 - .5) * .06)
    raw = mix(col(.235, .085, .050), col(.135, .055, .040), R[0]) * (.55 + .9 * n2)[..., None]
    paint = mix(col(.33, .335, .30), col(.24, .25, .225), n1) * (.86 + .28 * n3)[..., None] * (.93 + .14 * R[1])[..., None]
    pf = noise(n, 2.3, 127, 3) + R[2] * .05
    peel = ss(.575, .590, pf)
    a = mix(paint, raw, peel)
    a = mix(col(.115, .108, .095) * (.6 + .8 * n2)[..., None], a, np.maximum(g, (1 - peel) * .55))
    st = noise(n, 1.8, 128, 1, 1e9, .55, 14)
    gr = np.clip(ss(.50, .80, st) * .75 * (.7 + .6 * n2) + ss(.86, 1., Y) * .5, 0, .9)
    a = mix(a, col(.035, .030, .024), gr)
    h = g * .42 + R[1] * .07 + n2 * .12 - peel * .06
    save("brick", a, h, np.clip(mix(.52 + .2 * n2, np.full_like(n1, .93), np.maximum(peel, gr * .7)), .05, 1), 0, 8)


def wood(n=1024):  # veneer, grain along x
    n1, n2 = noise(n, 2.2, 131), noise(n, 1.0, 132, 30)
    g = noise(n, 1.5, 133, 1, 1e9, 1.0, .07 * 14)
    warp = noise(n, 2.6, 134, 1, 1e9, 3, 1)
    X, Y = uvgrid(n)
    ring = .5 + .5 * np.sin((Y * 7 + (warp - .5) * 5) * 6.2832)
    fine = noise(n, .9, 135, 8, 1e9, .06 * 14, 1)
    a = mix(col(.165, .085, .040), col(.080, .038, .018), ring * .6 + (fine - .5) * .8) * (.8 + .4 * n2)[..., None]
    wear = ss(.60, .74, n1)
    a = mix(a, col(.20, .145, .09), wear * .35)
    save("wood", a, fine * .10 + g * .05 + n2 * .03, np.clip(.30 + .16 * fine + .3 * wear, .05, 1), 0, 4)


def extra(n=1024):  # enamelled metal with small chips; curtain cloth, u across, v down from the rail (2 m)
    n1, n2, n3 = noise(n, 2.4, 71), noise(n, 1., 72, 40), noise(n, 1.9, 73, 6)
    ch = ss(.720, .745, n1 * .42 + n3 * .58); ed = ss(.690, .720, n1 * .42 + n3 * .58) * (1 - ch)
    run = noise(n, 1.7, 74, 1, 1e9, 1.0, 12); dirt = ss(.55, .80, n1) * .35 + ss(.60, .85, run) * .35
    p = mix(col(.50, .505, .47) * (.92 + .12 * n3)[..., None], col(.20, .165, .12), dirt); p = mix(p, col(.24, .14, .07), ed * .55)
    ru = mix(col(.16, .070, .030), col(.050, .030, .022), n2)
    save("enamel", mix(p, ru, ch), .5 - ch * .16 + ed * .05 + n2 * .02 + n3 * .03, mix(.30 + .16 * n2 + .18 * dirt, np.full_like(n1, .92), ch), 0., 5)
    gr = noise(n, 1.5, 81, 1, 1e9, 14, 1.); fig = noise(n, 2.3, 82, 1, 1e9, 3.5, 1.); pore = ss(.66, .74, noise(n, .9, 83, 24, 1e9, 9, 1.))    # oiled walnut, grain along u
    w = mix(col(.150, .062, .026), col(.045, .018, .008), ss(.35, .70, gr * .55 + fig * .45)) * (.85 + .3 * n2)[..., None]; dent = ss(.74, .78, n3)
    w = mix(w, col(.018, .008, .004), pore * .6); w = mix(w, col(.20, .105, .055), dent * .6)
    save("walnut", w, .5 - pore * .10 - dent * .10 + gr * .04, .52 + .10 * n2 + .15 * pore + .12 * n1, 0., 1.1)
    X, Y = uvgrid(n); wv = np.sin(X * n * np.pi / 2.4) * .5 + np.sin(Y * n * np.pi / 2.4) * .5
    st, st2 = noise(n, 2.7, 76, 1), noise(n, 2.2, 77, 3)
    c = col(.40, .52, .45) * (.90 + .10 * n1 + .05 * n2)[..., None]
    tide = ss(.52, .60, st) * (1 - ss(.60, .64, st) * .55); c = mix(c, col(.30, .27, .16), tide * .45 * ss(.25, .95, Y + (st2 - .5) * .4))
    c = mix(c, col(.20, .17, .11), ss(.80, 1.02, Y + (st2 - .5) * .25) * .55)
    save("fabric", c, wv * .05 + noise(n, 2.6, 78, 2) * .35, .95, 0, 4)


def marks():
    """crack in a pane, bloody bare footprint (left foot, toes up)"""
    n = 512
    X, Y = uvgrid(n)
    x, y = X * 2 - 1, 1 - Y * 2
    for i in range(2):
        r = np.random.default_rng(140 + i)
        R, A = np.hypot(x, y), np.arctan2(y, x)
        W = (noise(n, 2.2, 150 + i, 3) - .5) * .30
        al = ss(.050, .020, R) + ss(.13, .06, R) * .55
        k = 13
        an = np.sort(r.random(k) * 6.283)
        for q in an:
            d = np.abs(np.sin((A - q + W * R) * .5)) * 2 * R * (np.cos(A - q + W * R) > 0) + 9 * (np.cos(A - q + W * R) <= 0)
            L = r.uniform(.45, 1.)
            al = np.maximum(al, ss(.0075, .0020, d) * ss(L, L * .6, R) * (.55 + .45 * noise(n, 1.5, 160 + i)))
        for q in (.16, .30, .50):
            seg = np.searchsorted(an, (A + W * R) % 6.283) % k
            rr = q * (1 + .22 * r.random(k)[seg])
            al = np.maximum(al, ss(.0075, .0020, np.abs(R - rr - W * .1)) * (r.random(k)[seg] > .35) * .8)
        al = np.clip(al, 0, 1)
        c = np.ones((n, n, 3), np.float32) * .85 * (1 - ss(.034, .022, R))[..., None]
        png(f"crack{i}_a", np.concatenate([srgb(c), al[..., None]], -1))
        png(f"crack{i}_n", normal(noise_blur(al, 1.2), 7))
        png(f"crack{i}_orm", np.stack([np.ones_like(R), np.full_like(R, .35), np.zeros_like(R)], -1))
    g, b = noise(n, 2.0, 170, 4), noise(n, 1.0, 171, 30)
    wx, wy = x + (g - .5) * .05, y + (noise(n, 2.0, 172, 4) - .5) * .05
    el = lambda cx, cy, a, bb, t=0.: np.hypot(((wx - cx) * np.cos(t) + (wy - cy) * np.sin(t)) / a, (-(wx - cx) * np.sin(t) + (wy - cy) * np.cos(t)) / bb)
    m = np.maximum.reduce([ss(1.05, .75, el(.0, -.66, .20, .24)), ss(1.05, .75, el(-.10, -.18, .105, .42, .06)) * .8, ss(1.05, .75, el(.0, .34, .30, .23, -.25)), ss(1.05, .7, el(.215, .72, .085, .115, -.1)), ss(1.05, .7, el(.055, .775, .055, .080)),
                           ss(1.05, .7, el(-.070, .745, .050, .072)), ss(1.05, .7, el(-.180, .685, .046, .064)), ss(1.05, .7, el(-.275, .600, .043, .058))])
    m = np.clip(m * (.55 + .9 * ss(.25, .70, g * .7 + b * .3)), 0, 1)
    a = mix(col(.165, .0050, .0040), col(.050, .0014, .0012), np.clip(m * 1.2 - .2, 0, 1))
    al = ss(.12, .55, m) * (.45 + .55 * ss(.30, .62, b * .5 + g * .5))
    png("foot_a", np.concatenate([srgb(a), al[..., None]], -1)); png("foot_n", normal(noise_blur(m, 1.5) * .3, 6)); png("foot_orm", np.stack([np.ones_like(m), np.full_like(m, .16), np.zeros_like(m)], -1))
    print("tex marks", flush=True)

import sys
JOBS = dict(extra=extra, wardwall=wardwall, lino=lino, brick=brick, wood=wood, marks=marks, wall=wall, floor=floor, ceiling=ceiling, concrete=concrete, metals=metals, flesh=flesh, holes=holes, sprites=sprites)
if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(JOBS)
    t = time.time()
    for w in want:
        JOBS[w]()
    print("TEXTURES DONE", *want, "%.1fs" % (time.time() - t), flush=True)
