"""Synthesises every sound. blender -b -P tools/sounds.py -- guns flesh voice world"""
import os, sys, wave, time
import numpy as np
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "snd"); os.makedirs(OUT, exist_ok=True)
SR = 44100
R = np.random.default_rng(7)
T = lambda s: np.arange(int(s * SR)) / SR
def save(n, x, g=.92):
    x = x / (np.abs(x).max() + 1e-9) * g
    with wave.open(os.path.join(OUT, n + ".wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype(np.int16).tobytes())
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

t = time.time()
for w in sys.argv[sys.argv.index("--") + 1:]: globals()[w]()
print("SOUNDS DONE %.1fs" % (time.time() - t), flush=True)
