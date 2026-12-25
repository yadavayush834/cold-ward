"""Synthesises every sound. blender -b -P tools/sounds.py -- guns flesh voice world shotgun steps breaks doors body loops speech"""
import os, sys, wave, time
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "snd"); os.makedirs(OUT, exist_ok=True)
SR = 44100
R = np.random.default_rng(7)
T = lambda s: np.arange(int(s * SR)) / SR
LOOPS = ("drone", "buzz", "tense", "tinnitus", "steam", "fan", "boiler", "generator", "dripping")
def save(n, x, g=.92, half=False):
    if n not in LOOPS: q = min(len(x) // 5, int(.12 * SR)); x = x.copy(); x[-q:] *= .5 + .5 * np.cos(np.linspace(0, np.pi, q))     # nothing ends with a click
    if half: f = np.fft.rfft(x); x = np.fft.irfft(f[:len(x) // 4 + 1], len(x) // 2)                                                  # speech and rumble need no more than 11 kHz
    x = x / (np.abs(x).max() + 1e-9) * g
    with wave.open(os.path.join(OUT, n + ".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR // 2 if half else SR); w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("snd", n, "%.2fs" % (len(x) / SR), flush=True)
def band(x, lo, hi, s=.25):
    f = np.fft.rfftfreq(len(x), 1 / SR) + 1e-6; g = 1 / (1 + (lo / f) ** (2 / s)) / (1 + (f / hi) ** (2 / s)); return np.fft.irfft(np.fft.rfft(x) * np.sqrt(g), len(x))
def nz(s): return R.standard_normal(int(s * SR))
def env(t, a, d): return np.clip(t / a, 0, 1) * np.exp(-np.maximum(t - a, 0) / d)
def conv(x, ir): n = len(x) + len(ir); return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
def ir(s, dec, hi=5000, early=9):
    t = T(s); y = sum(band(nz(s), l, h) * np.exp(-t / d) for l, h, d in ((60, 400, dec * 1.25), (400, 1800, dec), (1800, hi, dec * .5))) * .35
    for _ in range(early): i = int(R.uniform(.004, .055) * SR); y[i] += R.choice([-1, 1]) * R.uniform(2, 7)
    return y / np.sqrt((y ** 2).sum())
def at(x, y, t, g=1.): i = int(t * SR); n = min(len(y), len(x) - i); x[i:i + n] += y[:n] * g; return x
def click(f, d, s=.06, q=.35): t = T(s); return band(nz(s), f * (1 - q), f * (1 + q)) * np.exp(-t / d) + .25 * np.sin(6.283 * f * t) * np.exp(-t / d * .7)

def guns():
    room = ir(1.5, .30)
    for i in range(4):
        t = T(.55); x = band(nz(.55), 1500, 15000) * np.exp(-t / .0016) * 3.4
        x += band(nz(.55), 300, 5200) * env(t, .0004, .020) * 3.0 + band(nz(.55), 90, 1100) * env(t, .001, .052) * 3.2 + band(nz(.55), 40, 240) * env(t, .002, .10) * 2.4
        ph = 2 * np.pi * np.cumsum(46 + 150 * np.exp(-t / .016)) / SR; x += np.sin(ph) * env(t, .001, .075) * 2.7
        x = np.tanh(x * 1.7); y = np.zeros(int(1.7 * SR)); at(y, x, 0); w = conv(x, room)[:len(y)]; y += w / np.abs(w).max() * .62; at(y, click(3100, .006), .034, .05); at(y, click(2100, .008), .058, .06); save(f"shot{i}", np.tanh(y * 1.35), .98)
    m = lambda parts, s: np.sum([at(np.zeros(int(s * SR)), click(f, d), t, g) for t, f, d, g in parts], 0)
    save("dry", m([(0, 2600, .006, 1), (.012, 1400, .010, .6)], .15), .5); save("mag_out", m([(0, 1900, .008, .8), (.05, 900, .020, .7), (.09, 2400, .006, .3)], .35) + at(np.zeros(int(.35 * SR)), band(nz(.12), 1500, 6000) * np.hanning(int(.12 * SR)), .03, .10), .6)
    save("mag_in", m([(0, 1200, .012, .6), (.055, 700, .024, 1.1), (.062, 2300, .008, 1), (.075, 3300, .005, .5)], .35), .8); save("slide_back", at(m([(0, 2100, .008, .7), (.075, 1500, .012, .9)], .3), band(nz(.08), 1200, 7000) * np.hanning(int(.08 * SR)), .004, .20), .7); save("slide_fwd", m([(0, 1100, .016, 1.1), (.004, 2700, .010, 1), (.018, 4100, .006, .5)], .3), .9); save("torch", m([(0, 3400, .003, 1), (.028, 2200, .004, .7)], .12), .4)
    for i in range(3):
        x = np.zeros(int(1.2 * SR)); t0, g = 0., 1.
        for b in range(5):
            f0 = R.uniform(3600, 4600); s = T(.22); at(x, sum(np.sin(6.283 * f0 * q * s + R.random() * 6) * np.exp(-s / (.045 / q ** .6)) * a for q, a in ((1, 1), (1.62, .7), (2.41, .5), (3.3, .25))) + band(nz(.22), 5000, 12000) * np.exp(-s / .002) * 1.6, t0, g); t0 += R.uniform(.10, .24) * g ** .4; g *= R.uniform(.35, .6)
        save(f"casing{i}", x, .5)
    for i in range(3):
        t = T(.5); x = band(nz(.5), 900, 9000) * np.exp(-t / .010) * 2 + band(nz(.5), 200, 1300) * np.exp(-t / .03); [at(x, click(R.uniform(1800, 5000), .008), R.uniform(.04, .42), R.uniform(.05, .3)) for _ in range(12)]; save(f"impact{i}", np.tanh(x), .8)

def squelch(s, n, lo=350, hi=2600, dec=.022):
    x = np.zeros(int(s * SR))
    for _ in range(n): d = R.uniform(.02, .07); t = T(d); f = R.uniform(lo, hi); ph = 2 * np.pi * np.cumsum(f * (1 + R.uniform(-.6, 1.4) * t / d)) / SR; at(x, (band(nz(d), f * .55, f * 1.8) * 1.2 + np.sin(ph) * .35) * np.exp(-t / dec) * np.clip(t / .002, 0, 1), min(abs(R.normal(0, s * .28)), s - .08), R.uniform(.2, 1))
    return x
def flesh():
    for i in range(5): s = .42; t = T(s); x = band(nz(s), 50, 380) * env(t, .001, .028) * 5 + band(nz(s), 700, 5200) * env(t, .0006, .011) * 1.4 + squelch(s, 26) * .9; save(f"flesh{i}", np.tanh(x * .9), .85)
    for i in range(3):
        s = .95; t = T(s); x = band(nz(s), 40, 300) * env(t, .001, .06) * 6 + squelch(s, 95, 250, 2200, .032) * 1.1; [at(x, click(R.uniform(1100, 3600), .005, .05) * 1.0, abs(R.normal(0, .035)), R.uniform(.5, 1.5)) for _ in range(9)]; save(f"gib{i}", np.tanh(x * .9), .95)
    for i in range(3): s = .5; t = T(s); x = band(nz(s), 30, 190) * env(t, .003, .07) * 6 + band(nz(s), 300, 1500) * env(t, .004, .03) * .8 + at(np.zeros(len(t)), band(nz(.2), 60, 420) * env(T(.2), .003, .04), .11, 2.2); save(f"fall{i}", np.tanh(x), .8)
    for i in range(4): s = .16; t = T(s); x = squelch(s, 5, 900, 3200, .012) + band(nz(s), 1500, 6000) * env(t, .001, .006) * .5; save(f"drip{i}", x, .35)

def voice():
    def creature(s, f0, f1, F, rough, noise, shape):
        t = T(s); u = t / s; jit = band(nz(s), 2, 14); jit /= np.abs(jit).max() + 1e-9; f = (f0 + (f1 - f0) * u) * (1 + .22 * jit); ph = np.cumsum(f) / SR; p = ph % 1
        g = np.where(p < .62, np.sin(np.pi * p / .62) ** 2, 0) - .3 + .45 * np.sin(np.pi * ph + 1.) * np.sin(6.283 * ph); am = band(nz(s), 18, 60); g = g * (1 + rough * am / am.std() * .5) + band(nz(s), 200, 7000) * noise * (.35 + .65 * np.clip(p * 1.8, 0, 1)); G = np.fft.rfft(g); fr = np.fft.rfftfreq(len(g), 1 / SR); out = 0
        for k in range(2):
            H = sum(a / (1 + ((fr - c) / bw) ** 2) for c, bw, a in F[k]) + .02; y = np.fft.irfft(G * H, len(g)); out = out + y / y.std() * (1 - u if k == 0 else u)
        e = np.interp(u, [q[0] for q in shape], [q[1] for q in shape]); return np.tanh(out * e * .85)
    A = [(520, 90, 1), (1050, 120, .7), (2350, 220, .35), (3300, 300, .2)]; O = [(330, 70, 1), (760, 100, .6), (2100, 220, .22)]; E = [(700, 110, 1), (1500, 160, .8), (2700, 260, .5), (3700, 380, .3)]; rv = ir(.8, .16, 4000, 5)
    def out(n, x, g=.9, wet=.28): y = conv(x, rv)[:len(x) + int(.5 * SR)]; y = y / np.abs(y).max() * wet; y[:len(x)] += x; save(n, y, g)
    for i in range(4): a = R.uniform(48, 74); out(f"growl{i}", creature(R.uniform(1.1, 1.9), a, a * R.uniform(.7, .95), [(A, O), (O, A)][i % 2], 1.1, .5, [(0, 0), (.12, .8), (.55, 1), (1, 0)]), .75)
    for i in range(3): a = R.uniform(95, 135); out(f"attack{i}", creature(.85, a, a * 1.35, (O, E), 1.4, .75, [(0, 0), (.08, .7), (.45, 1.3), (1, 0)]), .95)
    for i in range(3): a = R.uniform(120, 170); out(f"pain{i}", creature(.55, a * 1.2, a * .8, (E, A), 1.2, .8, [(0, 0), (.05, 1.2), (.4, .8), (1, 0)]), .85)
    for i in range(3): a = R.uniform(85, 120); out(f"death{i}", creature(1.9, a * 1.3, a * .42, (E, O), 1.5, .9, [(0, 0), (.04, 1.3), (.3, 1), (.7, .45), (1, 0)]), .9)
    for i in range(2): s = .5; t = T(s); a = creature(.45, 135, 105, ([(560, 90, 1), (1150, 120, .8), (2600, 200, .5)],) * 2, .35, .5, [(0, 0), (.06, 1.1), (.5, .5), (1, 0)]); save(f"hurt{i}", a, .7)

def world():
    s = 24.; n = int(s * SR); f = np.fft.rfftfreq(n, 1 / SR); ph = np.exp(1j * R.uniform(0, 6.283, len(f))); spec = np.where(f > 18, 1 / np.maximum(f, 18) ** 1.25, 0) * (f < 700); x = np.fft.irfft(spec * ph, n); x /= x.std(); t = np.arange(n) / SR
    for c, a, m in ((36.708, .9, 3), (55.042, .6, 5), (73.458, .35, 2), (110.125, .16, 7)): c = round(c * s) / s; x += np.sin(6.283185307 * c * t) * a * (.55 + .45 * np.sin(6.283185307 * m / s * t))
    save("drone", x, .55)
    s = 4.; t = T(s); x = sum(np.sin(6.283185307 * 100 * k * t + k) / k ** .8 for k in (1, 2, 3, 4, 6, 8, 11, 16, 23)) * (1 + .15 * np.sin(6.283185307 * t)); save("buzz", x, .3)
    for i in range(5): s = .32; t = T(s); x = band(nz(s), 60, 320) * env(t, .002, .022) * 3 + band(nz(s), 900, 5000) * env(t, .001, .010) * .7 + at(np.zeros(len(t)), band(nz(.12), 500, 4200) * env(T(.12), .004, .018), .085 + R.uniform(0, .02), .75); save(f"step{i}", x, .55)
    s = 1.3; t = T(s); x = np.zeros(len(t)); at(x, band(nz(.5), 40, 260) * env(T(.5), .002, .09) * 5 + band(nz(.5), 500, 4000) * env(T(.5), .001, .03) * 1.5, 0); [at(x, click(R.uniform(500, 1900), .03, .15), R.uniform(.02, .5), R.uniform(.1, .6)) for _ in range(8)]; y = conv(x, ir(1., .22)); save("door_slam", np.tanh(x + y[:len(x)] / np.abs(y).max() * 1.4), .95)
    s = 1.; t = T(s); th = lambda q: np.sin(2 * np.pi * np.cumsum(38 + 45 * np.exp(-q / .03)) / SR) * env(q, .004, .06); x = np.zeros(len(t)); at(x, th(T(.3)), 0); at(x, th(T(.3)), .21, .7); save("heart", x, .8)
    s = 1.1; x = band(nz(s), 700, 3000) * (.25 + .2 * (band(nz(s), 3, 20) > 0)); x[:900] *= 3; x[-1200:] *= 3; save("radio", x, .22)
    s = 3.2; t = T(s); f = 92 + 26 * np.sin(t * 2.1); x = sum(np.sin(2 * np.pi * np.cumsum(f * q) / SR) * a for q, a in ((1, 1), (2.76, .6), (5.4, .35), (8.9, .16))) * np.hanning(len(t)) * (1 + .5 * band(nz(s), 8, 30)); y = conv(x, ir(1.6, .5, 2500)); save("groan", y[:int(4 * SR)], .5)


# ------------------------------------------------------------------ the bigger hospital
def modes(f, d, s, a=None, hit=.0008):
    """a struck object: ringing partials"""
    t = T(s); f = np.array(f, float); a = np.ones(len(f)) if a is None else np.array(a, float); d = np.broadcast_to(np.array(d, float), f.shape)
    return sum(np.sin(6.283185 * q * t + R.random() * 6) * np.exp(-t / e) * k for q, e, k in zip(f, d, a)) * np.clip(t / hit, 0, 1) * np.clip((s - t) / (s * .3), 0, 1)
def swell(s, pts): return np.interp(np.linspace(0, 1, int(s * SR)), [p[0] for p in pts], [p[1] for p in pts])
def sweep(s, f0, f1, c=1.): u = np.linspace(0, 1, int(s * SR)) ** c; return np.sin(6.283185 * np.cumsum(f0 + (f1 - f0) * u) / SR)
def room(x, rv, wet, tail=.6): y = conv(x, rv)[:len(x) + int(tail * SR)]; y = y / (np.abs(y).max() + 1e-9) * np.abs(x).max() * wet; y[:len(x)] += x; return y
def loop_noise(s, lo, hi, tilt=1.):
    """noise that joins up with itself"""
    n = int(s * SR); f = np.fft.rfftfreq(n, 1 / SR); g = np.where((f > lo) & (f < hi), 1 / np.maximum(f, lo) ** (tilt / 2), 0) * np.clip((f - lo) / (lo * .3 + 1), 0, 1) * np.clip((hi - f) / (hi * .2), 0, 1); x = np.fft.irfft(g * np.exp(1j * R.uniform(0, 6.283, len(f))), n); return x / x.std()
def lp(f, s): return round(f * s) / s  # a frequency that fits the loop

def shotgun():
    big = ir(2.1, .42, 4200, 14)
    for i in range(3):
        s = .8; t = T(s); x = band(nz(s), 1000, 14000) * np.exp(-t / .0022) * 3.6 + band(nz(s), 220, 4200) * env(t, .0005, .032) * 3.4 + band(nz(s), 70, 800) * env(t, .001, .085) * 4. + band(nz(s), 28, 170) * env(t, .002, .17) * 3.6
        x += np.sin(2 * np.pi * np.cumsum(34 + 130 * np.exp(-t / .022)) / SR) * env(t, .001, .14) * 3.6; x = np.tanh(x * 1.6); y = np.zeros(int(2.4 * SR)); at(y, x, 0); w = conv(x, big)[:len(y)]; y += w / np.abs(w).max() * .75; save(f"boom{i}", np.tanh(y * 1.5), .99)
    rasp = lambda s, lo, hi: band(nz(s), lo, hi) * np.hanning(int(s * SR)) * (1 + .7 * np.sin(6.283 * 95 * T(s)))
    m = lambda parts, s: np.sum([at(np.zeros(int(s * SR)), click(f, d), t, g) for t, f, d, g in parts], 0)
    save("pump0", at(m([(.075, 900, .018, 1.3), (.080, 2300, .010, 1.), (.098, 1500, .012, .6)], .34) + at(np.zeros(int(.34 * SR)), modes([410, 780, 1330, 2750], [.05, .04, .03, .02], .2), .078, .35), rasp(.09, 900, 6500), .0, .55), .88)
    save("pump1", at(m([(.070, 760, .022, 1.6), (.074, 1900, .012, 1.3), (.090, 3100, .008, .7)], .36) + at(np.zeros(int(.36 * SR)), modes([330, 690, 1210, 2480], [.06, .05, .035, .02], .22), .071, .45), rasp(.085, 800, 6000), .0, .5), .92)
    save("shell_in", at(at(m([(.0, 1500, .006, .35), (.10, 1050, .014, 1.), (.108, 2600, .007, .8)], .30), rasp(.10, 1200, 5200), .005, .30), modes([1850, 2420], [.05, .04], .15), .112, .10), .62)
    for i in range(3):
        x = np.zeros(int(1. * SR)); t0, g = 0., 1.; f = R.uniform(1050, 1350)
        for b in range(4): at(x, modes([f, f * 1.73, f * 2.6], [.016, .012, .008], .1), t0, g); at(x, modes([3900 + R.uniform(-300, 300), 5600], [.05, .03], .16), t0, g * .22); at(x, click(2100, .004), t0, g * .6); t0 += R.uniform(.09, .21) * g ** .35; g *= R.uniform(.35, .55)
        save(f"shellfall{i}", x, .45)

def steps():
    def base(s, thud, d1=.020): t = T(s); return band(nz(s), 55, thud) * env(t, .002, d1) * 3.2
    for i in range(4):
        s = .34; t = T(s); toe = .085 + R.uniform(-.012, .018)                                        # boot on lino
        x = base(s, 280) + band(nz(s), 500, 3200) * env(t, .001, .008) * .9; at(x, band(nz(.14), 350, 3000) * env(T(.14), .003, .014) + band(nz(.14), 90, 400) * env(T(.14), .003, .016) * 1.2, toe, .8)
        if i % 2 == 0: at(x, sweep(.05, 1700, 2350) * np.hanning(int(.05 * SR)), toe + .02, .16)
        save(f"stepl{i}", x, .5)
        x = base(s, 330, .017); [at(x, band(nz(.03), 2200, 9500) * env(T(.03), .0006, R.uniform(.002, .006)), abs(R.normal(.03, .05)), R.uniform(.15, .8)) for _ in range(26)]; at(x, band(nz(.16), 600, 6500) * env(T(.16), .006, .026), toe, .65); save(f"stepc{i}", x, .52)     # grit on concrete
        s = .7; x = np.zeros(int(s * SR)); f = R.uniform(.92, 1.08); at(x, base(.34, 300) + band(nz(.34), 600, 4000) * env(T(.34), .001, .008), 0); at(x, modes(np.array([212, 347, 563, 921, 1480, 2310]) * f, [.20, .17, .13, .10, .06, .04], .65, [1, .9, .8, .5, .3, .2]), .002, .55); at(x, modes(np.array([1900, 2700, 4100]) * f, [.05, .04, .02], .2), toe, .16); save(f"stepm{i}", x, .55)     # grating
        s = .26; t = T(s); x = band(nz(s), 160, 1500) * env(t, .0012, .013) * 2. + band(nz(s), 1800, 6000) * env(t, .0006, .004) * .7 + band(nz(s), 60, 240) * env(t, .002, .022) * 1.6; at(x, band(nz(.08), 900, 4200) * env(T(.08), .012, .012), .075, .28); save(f"bare{i}", x, .5)      # bare feet
    for i in range(3):
        s = .75; x = band(nz(s), 280, 3800) * swell(s, [(0, 0), (.03, 1), (.18, .55), (.5, .12), (1, 0)]) * .8
        for _ in range(34): d = R.uniform(.018, .06); t = T(d); f = R.uniform(380, 1500); at(x, np.sin(6.283 * np.cumsum(f * (1 + .9 * t / d)) / SR) * np.exp(-t / (d * .4)) * np.clip(t / .002, 0, 1), abs(R.normal(.06, .17)) % (s - .08), R.uniform(.1, .7))
        save(f"splash{i}", x, .6)
        s = .9; t = T(s); x = np.sin(2 * np.pi * np.cumsum(33 + 48 * np.exp(-t / .035)) / SR) * env(t, .003, .12) * 2.6 + band(nz(s), 35, 210) * env(t, .003, .07) * 4. + band(nz(s), 250, 2200) * env(t, .002, .018) * .9         # the big one: weight, loose tiles, straps and a tank
        [at(x, click(R.uniform(900, 3800), .007), R.uniform(.02, .34), R.uniform(.04, .22)) for _ in range(14)]; at(x, modes([620, 1140, 1930, 3050], [.12, .09, .06, .03], .4), .07, .10); save(f"stomp{i}", np.tanh(x), .95)
        s = .34; x = np.zeros(int(s * SR)); [at(x, modes([R.uniform(2800, 8800)], [R.uniform(.004, .02)], .07) + band(nz(.07), 4000, 12000) * np.exp(-T(.07) / .0012), abs(R.normal(.05, .07)) % .25, R.uniform(.1, 1)) for _ in range(34)]; save(f"crunch{i}", x, .5)

def breaks():
    glass = lambda n, spread, s: np.sum([at(np.zeros(int(s * SR)), modes([f, f * R.uniform(1.4, 1.9)], [R.uniform(.012, .07)] * 2, .3, [1, .5]), min(R.exponential(spread), s - .31), R.uniform(.06, .6)) for f in R.uniform(2300, 8800, n)], 0)
    save("glass_hit", at(modes([2310, 3720, 5930, 7400], [.10, .07, .05, .03], .4, [1, .8, .6, .3]), band(nz(.05), 2500, 14000) * np.exp(-T(.05) / .0015), 0, 1.6), .7)
    for i in range(2): s = 1.9; t = T(s); x = band(nz(s), 1800, 14000) * env(t, .0006, .050) * 1.5 + band(nz(s), 300, 2600) * env(t, .001, .022) * 1.1 + glass(95, .30, s) * 1.15; save(f"glass_break{i}", room(np.tanh(x), ir(.9, .2), .25), .92)
    s = 1.3; t = T(s); x = band(nz(s), 700, 12000) * np.exp(-t / .004) * 2.4 + band(nz(s), 90, 700) * env(t, .0008, .020) * 2. + glass(24, .22, s) * .7; at(x, band(nz(.18), 3000, 11000) * np.exp(-T(.18) / .05), .004, .5); save("lamp_pop", room(np.tanh(x), ir(.8, .18), .3), .85)
    for i in range(3):
        s = R.uniform(.28, .55); t = T(s); gate = np.clip(band(nz(s), 14, 70) * 9., 0, 1.4); arc = band(nz(s), 700, 13000) * (np.sin(6.283 * 100 * t) > R.uniform(-.2, .5)) * gate; hum = np.sign(np.sin(6.283 * 100 * t)) * .35 * gate; x = arc + band(hum, 80, 3500); at(x, band(nz(.02), 1000, 15000) * np.exp(-T(.02) / .001), 0, 2.4); save(f"zap{i}", np.tanh(x * 1.2), .8)
        s = .9; f = R.uniform(.85, 1.2); x = modes(np.array([517, 893, 1420, 2170, 3350, 4900, 6800]) * f, [.26, .22, .20, .13, .09, .05, .03], s, [.6, 1, .9, .8, .5, .4, .2]) + at(np.zeros(int(s * SR)), modes(np.array([893, 2170, 3350]) * f * 1.01, [.12, .07, .05], .4), R.uniform(.09, .17), .5); at(x, band(nz(.05), 1200, 9000) * np.exp(-T(.05) / .002), 0, 1.8); save(f"clang{i}", room(x, ir(.9, .2), .22), .75)
        s = 1.4; f = R.uniform(.88, 1.14); x = modes(np.array([88, 163, 257, 402, 655, 1040]) * f, [.36, .32, .24, .17, .10, .06], s, [1, 1, .8, .6, .35, .2]) + band(nz(s), 200, 3500) * np.exp(-T(s) / .006) * 1.5; save(f"drumhit{i}", room(x, ir(1.2, .28), .25), .9)
        s = .75; t = T(s); f0, f1 = R.uniform(3300, 5200), R.uniform(1100, 1900); f = f1 + (f0 - f1) * np.exp(-t / R.uniform(.10, .22)) + 130 * np.sin(6.283 * R.uniform(24, 46) * t); x = (np.sin(6.283 * np.cumsum(f) / SR) + .4 * np.sin(12.566 * np.cumsum(f) / SR)) * np.exp(-t / .16) * np.clip(t / .003, 0, 1) * .55; at(x, band(nz(.12), 1100, 11000) * np.exp(-T(.12) / .006), 0, 1.6); save(f"ricochet{i}", room(x, ir(1., .25), .3), .8)

def doors():
    for i in range(3):                                                                                 # a hinge: stick and slip
        s = R.uniform(.7, 1.15); t = T(s); f = np.interp(t / s, [0, .25, .6, 1], R.uniform(55, 150, 4)) * (1 + .1 * band(nz(s), 2, 9)); ph = np.cumsum(f) / SR; p = (np.diff(np.floor(ph), prepend=0) > 0).astype(float) * R.uniform(.5, 1.4, len(t)); body = sum(np.sin(6.283 * q * T(.09)) * np.exp(-T(.09) / d) * a for q, d, a in ((R.uniform(380, 520), .014, 1), (R.uniform(760, 980), .012, .9), (R.uniform(1300, 1700), .009, .6), (R.uniform(2300, 3000), .006, .35)))
        save(f"creak{i}", room(conv(p, body)[:len(t)] * swell(s, [(0, 0), (.15, .8), (.6, 1), (.85, .5), (1, 0)]), ir(.9, .2), .25), .42)
    s = .8; t = T(s); x = band(nz(s), 45, 300) * env(t, .003, .05) * 3.4 + band(nz(s), 400, 2600) * env(t, .002, .014) * .8; at(x, click(1350, .012), .055, .5); at(x, band(nz(.3), 45, 260) * env(T(.3), .003, .04), .19, 1.2); save("flap", room(np.tanh(x), ir(.8, .18), .3), .75)
    m = lambda parts, s: np.sum([at(np.zeros(int(s * SR)), click(f, d), t, g) for t, f, d, g in parts], 0)
    save("unlock", at(m([(0, 3100, .005, .5), (.07, 2500, .006, .6), (.13, 2900, .005, .5), (.24, 720, .026, 1.6), (.246, 1700, .014, 1.1), (.30, 1150, .016, .5)], .6), modes([290, 610, 1130], [.09, .07, .05], .3), .243, .5), .85)
    x = np.zeros(int(.9 * SR)); [at(x, modes([f, f * 1.51, f * 2.2], [.06, .04, .02], .25, [1, .6, .3]), abs(R.normal(.18, .16)) % .6, R.uniform(.15, 1)) for f in R.uniform(2700, 5600, 22)]; save("keys", x, .55)
    s = 1.5; x = np.zeros(int(s * SR)); [at(x, click(1500 + 90 * k, .006), .02 + k * .030, .32) for k in range(6)]; at(x, band(nz(.4), 40, 260) * env(T(.4), .002, .06) * 3.4 + band(nz(.4), 500, 5000) * env(T(.4), .001, .012) * 1.8, .24); at(x, modes([176, 318, 512, 873, 1430, 2260], [.30, .26, .20, .14, .09, .05], 1.1), .243, .62); save("lever", room(np.tanh(x), ir(1.3, .34), .35), .95)
    s = 3.8; t = T(s); u = np.clip((t - .10) / 2.6, 0, 1); x = np.zeros(len(t)); at(x, band(nz(.5), 40, 320) * env(T(.5), .002, .08) * 4. + band(nz(.5), 600, 5000) * env(T(.5), .001, .012) * 1.6, .02); f = 100 * u ** .6; hum = sum(np.sin(6.283 * np.cumsum(f * k) / SR + k) / k ** .9 for k in (1, 2, 3, 4, 6, 9)); x += hum * swell(s, [(0, 0), (.05, .1), (.5, .55), (.8, .42), (1, 0)]) + band(nz(s), 300, 2500) * u * .10 * swell(s, [(0, 0), (.5, 1), (1, 0)])
    [at(x, modes([R.uniform(2600, 4400)], [.04], .2), R.uniform(.7, 2.9), R.uniform(.10, .30)) for _ in range(17)]; save("powerup", room(np.tanh(x * .8), ir(1.6, .4), .3), .9)
    s = 3.4; t = T(s); x = np.zeros(len(t)); at(x, sum(np.sin(6.283 * f * T(1.4)) * np.exp(-T(1.4) / .38) * a for f, a in ((880, 1), (1762, .4), (2650, .16))), 0, .5); roll = band(nz(s), 45, 420) * 1.2 + band(nz(s), 900, 3200) * .22 * (1 + np.sin(6.283 * 13 * t)); x += roll * swell(s, [(0, 0), (.13, 0), (.2, .8), (.72, .8), (.80, .2), (.86, 0), (1, 0)]) + np.sin(6.283 * 100 * t) * swell(s, [(0, 0), (.13, 0), (.2, .25), (.75, .25), (.82, 0), (1, 0)]); at(x, band(nz(.5), 40, 300) * env(T(.5), .002, .07) * 3.4 + band(nz(.5), 700, 4000) * env(T(.5), .001, .01), s * .80); save("liftdoor", room(np.tanh(x), ir(1.2, .3), .25), .8)

def body():
    F = lambda x, f: sum(band(x, c * .86, c * 1.16) * a for c, a in f)
    for i in range(4):                                                                                 # you: in through the mouth, out again
        k = R.uniform(.93, 1.07); a, b = .42, .55; x = np.concatenate([F(nz(a), ((620 * k, 1), (1750 * k, 1.5), (3100 * k, 1.2))) * swell(a, [(0, 0), (.3, .8), (.8, 1), (1, 0)]) * .8, np.zeros(int(.07 * SR)), F(nz(b), ((480 * k, 1.6), (1180 * k, 1.5), (2500 * k, .7))) * swell(b, [(0, 0), (.12, 1), (.5, .55), (1, 0)])]); save(f"breath{i}", x, .4)
    for i in range(2): s = .34; t = T(s); w = np.hanning(len(t)) ** 1.4; save(f"swish{i}", (band(nz(s), 180, 700) * 1.5 + band(nz(s), 700, 2600) * swell(s, [(0, 0), (.45, 1), (1, .1)])) * w, .5)
    s = .5; t = T(s); f = np.interp(t / s, [0, .5, 1], [70, 150, 110]); fib = (np.sin(6.283 * np.cumsum(f) / SR) > .1) * R.uniform(.4, 1.3, len(t)); save("rip", band(nz(s) * fib, 900, 11000) * swell(s, [(0, 0), (.06, .7), (.5, 1), (.9, .7), (1, 0)]), .6)
    for i in range(2): s = .42; save(f"wrap{i}", band(nz(s), 700, 5200) * (.5 + .5 * np.clip(band(nz(s), 9, 30) * 6, -1, 1)) * np.hanning(int(s * SR)), .3)
    s = .8; x = band(nz(s), 2200, 9000) * np.clip(band(nz(s), 20, 90) * 14 - .5, 0, 2) * swell(s, [(0, 0), (.1, 1), (.35, .3), (.55, .9), (1, 0)]); save("paper", x, .42)
    s = 1.5; t = T(s); x = np.zeros(len(t)); [at(x, sum(np.sin(6.283 * f * k * T(1.1)) * np.exp(-T(1.1) / (.36 / k)) / k ** 1.5 for k in (1, 2, 3)), d, 1.) for f, d in ((659.3, 0), (523.3, .42))]; save("chime", room(band(np.tanh(x * 1.4), 420, 3800), ir(1.8, .5, 3500, 12), .5, .8), .6)
    s = 1.5; x = band(nz(s), 900, 13000) * swell(s, [(0, 0), (.015, 1), (.45, .8), (.7, .3), (1, 0)]) + band(nz(s), 120, 700) * swell(s, [(0, 0), (.02, .8), (.3, .4), (1, 0)]) * .6; save("hiss", x, .7)
    for i in range(2):                                                                                 # breathing through a mask: valve, in, valve, out
        k = R.uniform(.94, 1.06); a, b = .85, .95; h = lambda x: band(x, 380 * k, 900 * k, .15) * 1.3 + band(x, 1300 * k, 1700 * k, .15) * .8 + band(x, 2400, 5200) * .25; x = np.concatenate([h(nz(a)) * swell(a, [(0, 0), (.15, .7), (.7, 1), (1, 0)]), np.zeros(int(.16 * SR)), h(nz(b)) * swell(b, [(0, 0), (.08, .9), (.5, .55), (1, 0)]) * .8]); at(x, click(620, .012), 0, .9); at(x, click(480, .014), .98, .9); save(f"mask{i}", room(x, ir(.6, .12), .2), .55)

def loops():
    s = 16.; t = T(s); w = 6.283185307
    x = sum(np.sin(w * lp(f, s) * t + R.random() * 6 + 1.3 * np.sin(w * lp(q, s) * t)) * a * (.6 + .4 * np.sin(w * lp(m, s) * t + p)) for f, a, q, m, p in ((55, 1, .19, .125, 0), (58.27, .8, .25, .1875, 2), (77.8, .5, .31, .0625, 4), (82.4, .5, .125, .25, 1), (116.5, .30, .44, .125, 5), (233.1, .10, 5.5, .0625, 3), (246.9, .09, 5.1, .1875, 0), (466.2, .035, 6.0, .125, 2)))
    x += loop_noise(s, 90, 900, 2.) * .22 * (.5 + .5 * np.sin(w * .125 * t)); save("tense", np.tanh(x * .5), .6, True)
    s = 6.; t = T(s); save("tinnitus", np.sin(w * lp(6890, s) * t) * (.7 + .3 * np.sin(w * lp(.5, s) * t)) + .5 * np.sin(w * lp(5210, s) * t) + .25 * np.sin(w * lp(8330, s) * t) * (.5 + .5 * np.sin(w * lp(1.17, s) * t)), .30)
    s = 6.; t = T(s); save("steam", loop_noise(s, 1100, 12000, .4) * (.8 + .2 * loop_noise(s, .4, 6, 0) / 3) + loop_noise(s, 200, 900) * .3, .5)
    s = 5.; t = T(s); b = .5 + .5 * np.sin(w * lp(11, s) * t); save("fan", loop_noise(s, 70, 1500, 1.4) * (.45 + .55 * b ** 2) + sum(np.sin(w * lp(49.6 * k, s) * t) / k for k in (1, 2, 3, 5)) * .5 + np.sin(w * lp(735, s) * t) * .03 * b, .6)
    s = 7.; t = T(s); save("boiler", loop_noise(s, 26, 260, 2.2) * 1.0 + sum(np.sin(w * lp(50 * k, s) * t + k) / k ** 1.3 for k in (1, 2, 4)) * .35 + loop_noise(s, 500, 3000, 1.) * .10 * (.6 + .4 * np.sin(w * lp(.43, s) * t)), .6, True)
    s = 5.; t = T(s); pulse = np.abs(np.sin(w * lp(12.5, s) * t)) ** 6; save("generator", loop_noise(s, 30, 420, 1.8) * (.4 + .9 * pulse) + sum(np.sin(w * lp(25 * k, s) * t + k * k) / k ** .7 for k in (1, 2, 3, 4, 6, 8)) * .4 + loop_noise(s, 900, 4200, 1.) * .16 * pulse, .7)
    s = 9.; x = np.zeros(int(s * SR)); 
    for _ in range(15): d = R.uniform(.03, .09); q = T(d); f = R.uniform(700, 1900); at(x, np.sin(w * np.cumsum(f * (1 + .5 * q / d)) / SR) * np.exp(-q / (d * .35)) * np.clip(q / .0015, 0, 1), R.uniform(0, s - .1), R.uniform(.2, 1.)) 
    h = ir(1.4, .45, 5000, 10); y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(np.pad(h, (0, len(x) - len(h)))), len(x)); save("dripping", x + y / np.abs(y).max() * .6, .5)

def speech():
    """the lines in tools/raw, as they are heard: over a radio, from horns in the ceiling, through a mask, or by a sick mind"""
    raw = os.path.join(os.path.dirname(os.path.abspath(__file__)), "raw")
    def load(n, k=1.):
        with wave.open(os.path.join(raw, n + ".wav"), "rb") as w: r = w.getframerate(); x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(float) / 32768
        e = np.abs(x) > .01; i = np.nonzero(e)[0]; x = x[max(i[0] - r // 50, 0):i[-1] + r // 12]
        n2 = int(len(x) * SR / r / k); f = np.fft.rfft(x); g = np.zeros(n2 // 2 + 1, complex); m = min(len(f), len(g)); g[:m] = f[:m]; y = np.fft.irfft(g, n2); return y / np.abs(y).max()
    def level(x, k=.55, tm=.03):                                                                       # evens out loud and quiet
        n = int(tm * SR); e = np.sqrt(np.convolve(x ** 2, np.ones(n) / n, "same")) + .02; y = x / e ** k; return y / np.abs(y).max()
    small, hall, mortuary = ir(.35, .07, 6000, 6), ir(2.6, .75, 3400, 16), ir(1., .24, 5200, 9)
    ids = sorted(f[:-4] for f in os.listdir(raw) if f.endswith(".wav"))
    for n in ids:
        x = load(n); k = n[0]
        if k == "m":                                                                                   # Mara, on a radio that has no battery
            x = np.concatenate([np.zeros(int(.13 * SR)), level(x, .7), np.zeros(int(.16 * SR))]); y = band(np.tanh(x * 3.2), 330, 3000, .10); y = y / np.abs(y).max() + band(y, 1000, 1500) * .5; s = len(y) / SR
            st = band(nz(s + .01)[:len(y)], 500, 3600); st /= st.std(); y += st * (.020 + .030 * (np.abs(x) < .02)) * (1 + .8 * np.clip(band(nz(s + .01)[:len(y)], 1, 7) * 6, 0, 1)); q = int(.045 * SR); y[:q] += st[:q] * .22; y[-int(.10 * SR):] += st[-int(.10 * SR):] * .16 * np.linspace(1, .3, int(.10 * SR)); save("v_" + n, y, .75, True)
        elif k == "p":                                                                                 # horns in the corridor ceiling
            y = band(np.tanh(level(x, .5) * 4.), 420, 3600, .12); y = y / np.abs(y).max()
            if n != "p1": s = len(y) / SR; gate = np.clip(np.interp(np.arange(len(y)), np.linspace(0, len(y), int(s * 5) + 2), R.uniform(-.1, 1.7, int(s * 5) + 2)), 0, 1); y = y * gate + band(nz(s + .01)[:len(y)], 700, 3500) * .10 * (1 - gate)
            z = np.zeros(len(y) + int(1.6 * SR)); [at(z, y, d, g) for d, g in ((0, 1), (.085, .5), (.19, .32), (.31, .18))]; w = conv(z, hall)[:len(z)]; save("v_" + n, z + w / np.abs(w).max() * .75, .85, True)
        elif k == "d": save("v_" + n, room(level(x, .35), mortuary, .22), .85, True)                          # Dana, a metre away
        else:
            y = level(x, .4); m = band(y, 140, 2100, .3) + band(y, 420, 620, .12) * 1.3 + band(y, 1050, 1350, .12) * .7; a = nz(.42); br = (band(a, 380, 900, .15) + band(a, 1300, 1700, .15) * .6) * swell(.42, [(0, 0), (.3, .8), (.8, 1), (1, 0)]); z = np.concatenate([br / np.abs(br).max() * .30, np.zeros(int(.07 * SR)), m / np.abs(m).max()]); save("v_" + n, room(z, mortuary, .25), .85, True)
            # the same words the way you hear them
            z = np.zeros(int(len(x) / .56) + int(.4 * SR)); at(z, load(n, .56), 0, 1.); at(z, load(n, .60), .018, .5); at(z, load(n, .43), .03, .55); t = np.arange(len(z)) / SR; z = level(z, .6); e = np.sqrt(np.convolve(z ** 2, np.ones(900) / 900, "same"))
            rough = 1 + .85 * np.sign(np.sin(6.283 * np.cumsum(33 + 7 * np.sin(t * 5.1)) / SR)) * .6; s = len(z) / SR; noise = band(nz(s + .01)[:len(z)], 250, 2600); z = np.tanh((z * rough + noise * e * .30) * 2.6); z = band(z, 70, 2300, .3); save("g" + n[1], room(z, mortuary, .35), .85, True)


t = time.time()
for w in sys.argv[sys.argv.index("--") + 1:]: globals()[w]()
print("SOUNDS DONE %.1fs" % (time.time() - t), flush=True)
