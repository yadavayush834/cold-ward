"""Building blocks shared by every room in hospital.py: walls with holes, doorways, pipes, beds, desks, bed linen.
Local +z is the front of anything that stands against a wall: ry 0 faces south, pi/2 faces right, -pi/2 faces left, pi faces north."""
import os, sys, math, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bmesh, bpy
from mathutils import Vector
from models import Kit, OUT
pi, tau, cos, sin = math.pi, math.tau, math.cos, math.sin
T = .3


class K(Kit):
    def __init__(s, seed=1):
        super().__init__(); s.r = np.random.default_rng(seed); s.meta = dict(panes=[], tubes=[])

    def pane(s, x, y, z, w, h, kind="glass"):
        """glass that can break; the game builds it. centre, facing, up, size"""
        R = s.M.to_3x3(); v = lambda q: [round(float(c), 4) for c in q]
        s.meta["panes"].append(v(s.M @ Vector((x, y, z))) + v(R @ Vector((0, 0, 1))) + v(R @ Vector((0, 1, 0))) + [w, h, kind])

    def save(s, name, pivots={}):
        s.export(name, pivots); json.dump(s.meta, open(os.path.join(OUT, name + "_meta.json"), "w"))

    def u(s, a, b): return float(s.r.uniform(a, b))

    # ---------------------------------------------------------- shell
    def block(s, mat, x0, y0, z0, x1, y1, z1):
        s.box(mat, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0, 0); s.solid(x0, y0, z0, x1, y1, z1)

    def wallx(s, mat, x0, x1, z0, z1, H, holes=()):
        """runs along x; holes = (centre, width, y0, y1)"""
        x = x0
        for c, w, a, b in sorted(holes):
            if c - w / 2 > x: s.block(mat, x, 0, z0, c - w / 2, H, z1)
            if a > 0: s.block(mat, c - w / 2, 0, z0, c + w / 2, a, z1)
            if b < H: s.block(mat, c - w / 2, b, z0, c + w / 2, H, z1)
            x = c + w / 2
        if x < x1: s.block(mat, x, 0, z0, x1, H, z1)

    def wallz(s, mat, z0, z1, x0, x1, H, holes=()):
        z = z0
        for c, w, a, b in sorted(holes):
            if c - w / 2 > z: s.block(mat, x0, 0, z, x1, H, c - w / 2)
            if a > 0: s.block(mat, x0, 0, c - w / 2, x1, a, c + w / 2)
            if b < H: s.block(mat, x0, b, c - w / 2, x1, H, c + w / 2)
            z = c + w / 2
        if z < z1: s.block(mat, x0, 0, z, x1, H, z1)

    def slabs(s, floor, ceil, x0, z0, x1, z1, H):
        s.block(floor, x0, -.3, z0, x1, 0, z1); s.block(ceil, x0, H, z0, x1, H + .2, z1)

    def skirt(s, x0, z0, x1, z1, mat="polymer", h=.11): s.box(mat, (x0 + x1) / 2, h / 2, (z0 + z1) / 2, max(abs(x1 - x0), .022), h, max(abs(z1 - z0), .022), .006)

    def frame(s, x, z, ry=0):
        """steel lining for a 1.8 x 2.3 doorway in a .3 wall"""
        with s.at(x, 0, z, ry):
            for q in (1, -1): s.box("steel", q * .915, 1.15, 0, .07, 2.3, .40, .006); s.box("steel", q * .885, 1.15, 0, .02, 2.28, .10, .003)
            s.box("steel", 0, 2.315, 0, 1.90, .07, .40, .006); s.box("steel", 0, .004, 0, 1.8, .012, .34, .003)

    # ---------------------------------------------------------- services
    def pipe(s, pts, r, mat="paint", clamps=True):
        s.tube(mat, pts, r, 16)
        if not clamps: return
        for a, b in zip(pts, pts[1:]):
            a, b = Vector(a), Vector(b); L = (b - a).length; d = (b - a).normalized(); q = .6
            while q < L - .2: s.cyl(mat, a + d * q, a + d * (q + .05), r * 1.32, 18, bev=.004); q += 2.1

    def tubelight(s, x, z, ry=0, y=3.2, rx=0, rz=0, name="tube"):
        """the glass tubes get their own group, so each fitting can be switched or shot out"""
        g = s.group
        with s.at(x, y, z, ry, rx, rz):
            s.box("paintw", 0, -.03, 0, 1.28, .06, .20, .008)
            for q in (1, -1):
                for e in (1, -1): s.box("paintw", e * .615, -.08, q * .05, .03, .05, .04, .004)
            s.group = name; c, d = s.M @ Vector((0, -.12, 0)), s.M.to_3x3() @ Vector((1, 0, 0)); s.meta["tubes"].append([name] + [round(float(v), 3) for v in (*c, *d)])
            for q in (1, -1): s.cyl("tube", (-.60, -.085, q * .05), (.60, -.085, q * .05), .013, 14)
        s.group = g

    def vent(s, x, y, z, ry=0, rx=0, w=.6, h=.35):
        with s.at(x, y, z, ry, rx):
            s.box("steel", 0, 0, .012, w, h, .024, .004); s.box("black", 0, 0, .025, w - .07, h - .07, .002, 0)
            for i in range(int((h - .07) / .034)): s.box("steel", 0, -h / 2 + .055 + i * .034, .030, w - .07, .022, .005, .001)

    def socket(s, x, y, z, ry=0):
        with s.at(x, y, z, ry):
            s.box("paintw", 0, 0, .006, .146, .086, .012, .003)
            for q in (1, -1): s.box("black", q * .034, -.008, .0125, .020, .024, .001, 0); s.box("paintw", q * .034, .026, .014, .014, .020, .006, .002)

    def sheets(s, n, x0, z0, x1, z1, y=.0035):
        for i in range(n):
            with s.at(s.u(x0, x1), y + i * .0001, s.u(z0, z1), s.u(0, 6), s.u(-.008, .008)): s.box("paper", 0, 0, 0, .210, .0008, .297, 0)

    def rubble(s, x, z, n=18, r=.6, mat="tile"):
        for i in range(n):
            with s.at(x + s.u(-r, r), .008, z + s.u(-r, r), s.u(0, 6), s.u(-.3, .3)): s.box(mat, 0, 0, 0, s.u(.02, .13), .016, s.u(.02, .10), .003)

    def wires(s, x, z, H, n=5, L=.8, mat="polymer"):
        for i in range(n):
            P = [(x + s.u(-.06, .06), H, z + s.u(-.06, .06))]
            for j in range(6): P.append((P[-1][0] + s.u(-.05, .05), P[-1][1] - L / 6 * s.u(.6, 1.3), P[-1][2] + s.u(-.05, .05)))
            s.tube(mat, P, s.u(.003, .007), 7, 2)

    def extinguisher(s, x, z, ry=0):
        with s.at(x, .95, z, ry):
            g = s.group; s.box("paintw", 0, .62, .004, .20, .28, .004, 0); s.box("steel", 0, .28, .02, .08, .04, .04, .004); s.group = "ext"
            s.lathe("red", [(.001, 0), (.070, 0), (.080, .010), (.080, .40), (.066, .45), (.030, .475), (.022, .50), (.001, .50)], 28, (0, -.05, .10))
            s.cyl("black", (0, .45, .10), (0, .50, .10), .020, 16); s.box("black", 0, .515, .125, .028, .014, .13, .004); s.box("black", 0, .545, .13, .026, .010, .12, .004); s.tube("black", [(.0, .47, .12), (.06, .44, .16), (.088, .30, .15), (.086, .05, .13)], .009, 10, 2); s.lathe("black", [(.010, 0), (.020, -.08), (.001, -.08)], 14, (.086, .05, .13))
            s.box("paper", 0, .20, .1815, .085, .13, .001, 0); s.group = g

    def plate(s, mat, x, y, z, w, h, ry=0, d=.012):
        with s.at(x, y, z, ry): s.box(mat, 0, 0, d / 2, w, h, d, .003)

    def drape(s, hx, hz, top, over, lumps=(), seed=1, mat="linen", sag=.0011, turn=None, wr=.0011, it=260):
        """bed linen: a height field relaxed over whatever is under it, hanging over the edges"""
        m, n = int((hx + over) * 2 / .017), int((hz + over * .7) * 2 / .017)
        gx, gz = np.meshgrid(np.linspace(-hx - over, hx + over, m), np.linspace(-hz - over * .7, hz + over * .7, n)); h = np.zeros(gx.shape)
        for x0, z0, x1, z1, r0, r1, y in lumps:
            t = np.clip(((gx - x0) * (x1 - x0) + (gz - z0) * (z1 - z0)) / ((x1 - x0) ** 2 + (z1 - z0) ** 2 + 1e-9), 0, 1); r = r0 + (r1 - r0) * t
            h = np.maximum(h, np.sqrt(np.clip(r * r - (gx - x0 - (x1 - x0) * t) ** 2 - (gz - z0 - (z1 - z0) * t) ** 2, 0, None)) + (r * .6 + y) * (r * r > (gx - x0 - (x1 - x0) * t) ** 2 + (gz - z0 - (z1 - z0) * t) ** 2))
        pin = h.copy()
        for _ in range(it): h = np.maximum((np.roll(h, 1, 0) + np.roll(h, -1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 1)) / 4 - sag, pin)
        q = np.random.default_rng(seed); w = sum(np.sin(gx * q.uniform(-60, 60) + gz * q.uniform(-34, 34) + q.uniform(0, 6)) for _ in range(8)) * wr
        ox, oz = np.clip((np.abs(gx) - hx) / over, 0, 1), np.clip((np.abs(gz) - hz) / (over * .7), 0, 1); fall = np.maximum(ox, oz * .7)
        edge = sum(np.sin((gx + gz) * q.uniform(9, 26) + q.uniform(0, 6)) for _ in range(3)) * .02
        y = np.where(fall > 0, -fall * (over - .03 + edge * 2) + w * 2, h + w * np.clip(.35 + h * 30, 0, 1.6) + .004)
        X = np.where(ox > 0, np.sign(gx) * (hx + .012 + .020 * (np.sin(gz * 27 + seed) + 1) * ox), gx); Z = np.where(oz > 0, np.sign(gz) * (hz + .012 + .020 * (np.sin(gx * 31 + seed) + 1) * oz), gz)
        if turn is not None: s_ = np.clip((gz - turn) * 14, 0, 1); y = y * s_ + (.05 + .02 * np.sin(gx * 22)) * (1 - s_) * (gz > turn - .10); keep = gz > turn - .10
        else: keep = np.ones(gx.shape, bool)
        t = bmesh.new(); V = {}
        for i in range(n):
            for j in range(m):
                if keep[i, j]: V[i, j] = t.verts.new((X[i, j], y[i, j] + top, Z[i, j]))
        for i in range(n - 1):
            for j in range(m - 1):
                c = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                if all(a in V for a in c): t.faces.new([V[a] for a in c])
        s.put(t, mat)

    # ---------------------------------------------------------- furniture
    def bed(s, x, z, ry, kind=0, seed=1):
        """head at local z = 0. kind 0 made, 1 thrown back, 2 bare mattress, 3 someone under the sheet"""
        with s.at(x, 0, z, ry):
            for a in (1, -1):
                s.tube("paintw", [(a * .43, .40, .06), (a * .43, .40, 2.10)], .022, 12)
                for b in (.22, 1.94): s.tube("paintw", [(a * .43, .40, b), (a * .40, .14, b)], .018, 10); s.cyl("polymer", (a * .40 - .016, .062, b), (a * .40 + .016, .062, b), .062, 20, bev=.006); s.box("steel", a * .40, .115, b, .046, .040, .040, .005)
                s.tube("steel", [(a * .485, .46, .55), (a * .485, .84, .58), (a * .485, .84, 1.34), (a * .485, .46, 1.37)], .011, 10, 2); [s.cyl("steel", (a * .485, .47, q), (a * .485, .84, q), .006, 8) for q in (.76, .96, 1.16)]
            for b in (.22, 1.08, 1.94): s.tube("paintw", [(-.43, .40, b), (.43, .40, b)], .016, 10)
            for b, h in ((.03, 1.10), (2.13, .92)):
                s.tube("paintw", [(-.45, .30, b), (-.45, h - .06, b), (-.40, h, b), (.40, h, b), (.45, h - .06, b), (.45, .30, b)], .019, 12, 1); s.box("wood" if b < 1 else "paintw", 0, h - .24, b, .84, .34, .022, .008)
            s.box("mattress", 0, .535, 1.08, .88, .17, 1.96, .035, 4); s.box("steel", 0, .43, 1.08, .86, .02, 1.98, .003)
            s.solid(-.5, 0, 0, .5, .62, 2.16)
            with s.at(s.u(-.05, .05), .665, .30, s.u(-.2, .2)): s.box("linen", 0, 0, 0, .62, .13, .38, .055, 5)
            with s.at(0, .622, 1.18):
                fig = ((0, -.62, 0, -.56, .095, .09, 0), (0, -.34, 0, .02, .135, .125, 0), (-.20, -.34, -.24, .10, .05, .04, 0), (.20, -.34, .24, .10, .05, .04, 0), (-.09, .06, -.10, .44, .085, .062, 0), (.09, .06, .11, .40, .085, .075, .05), (-.10, .44, -.11, .80, .062, .045, 0), (.11, .40, .12, .80, .075, .045, 0))
                if kind == 0: s.drape(.45, .85, .006, .30, ((-.2, .1, .1, .3, .03, .02, 0),), seed, turn=-.62)
                elif kind == 1: s.drape(.45, .62, .006, .34, tuple((s.u(-.4, .4), s.u(-.2, .55), s.u(-.4, .4), s.u(-.1, .6), s.u(.03, .10), s.u(.03, .08), 0) for _ in range(9)), seed, sag=.0016, wr=.002, turn=-.40)
                elif kind == 3: s.drape(.45, .88, .006, .30, fig, seed)
            s.box("paper", .0, .74, 2.150, .22, .30, .006, .001); s.box("steel", .0, .895, 2.155, .10, .022, .014, .003)

    def locker(s, x, z, ry, stuff=True):
        """bedside cabinet"""
        with s.at(x, 0, z, ry):
            s.box("wood", 0, .44, .22, .44, .74, .42, .008); s.box("paintw", 0, .825, .22, .48, .03, .46, .008)
            s.box("wood", 0, .69, .435, .40, .16, .016, .004); s.box("wood", 0, .37, .435, .40, .42, .016, .004); s.cyl("steel", (-.05, .69, .452), (.05, .69, .452), .006, 10); s.cyl("steel", (.15, .32, .452), (.15, .44, .452), .006, 10)
            for a in (1, -1): [s.cyl("polymer", (a * .19 - .01, .03, b), (a * .19 + .01, .03, b), .03, 16) for b in (.05, .39)]
            s.solid(-.23, 0, 0, .23, .84, .45)
            if stuff:
                s.lathe("glass", [(.001, .84), (.030, .84), (.036, .96), (.034, .96), (.028, .846), (.001, .846)], 20, (.12, 0, .15)); s.lathe("paintw", [(.001, .84), (.05, .84), (.06, 1.00), (.066, 1.06), (.06, 1.06), (.05, .85), (.001, .85)], 24, (-.10, 0, .16)); s.box("paper", .02, .845, .34, .15, .012, .21, .002)

    def station(s, x, z, ry):
        """nurses' desk: monitor, keyboard, trays, lamp"""
        with s.at(x, 0, z, ry):
            s.box("wood", 0, .55, .02, 2.2, 1.10, .05, .006); s.box("paintw", 0, 1.115, .06, 2.30, .035, .30, .010); s.box("paintw", 0, .74, .42, 2.2, .035, .78, .008)
            for a in (1, -1): s.box("wood", a * 1.08, .37, .42, .04, .74, .76, .006); s.box("paint", a * .80, .36, .46, .44, .68, .60, .010); [s.box("paint", a * .80, .14 + i * .215, .765, .41, .195, .014, .004) for i in range(3)]; [s.box("steel", a * .80, .19 + i * .215, .777, .12, .012, .012, .003) for i in range(3)]
            s.solid(-1.15, 0, -.06, 1.15, 1.13, .82)

    def monitor(s, x, y, z, ry, screen="screen", w=.46, h=.30):
        with s.at(x, y, z, ry):
            s.lathe("polymer", [(.001, 0), (.115, 0), (.11, .012), (.02, .018), (.02, .10), (.001, .10)], 28); s.box("polymer", 0, .10 + h / 2, .0, w, h, .040, .010, 3); g = s.group
            s.box(screen, 0, .108 + h / 2, .0208, w - .036, h - .050, .001, 0); s.group = g

    def chair(s, x, z, ry, y=0, rx=0, rz=0):
        with s.at(x, y, z, ry, rx, rz):
            for a in (1, -1): s.tube("steel", [(a * .21, 0, .20), (a * .21, .44, .20), (a * .21, .46, .16), (a * .21, .45, -.18), (a * .20, .84, -.25)], .011, 10, 1); s.tube("steel", [(a * .21, 0, -.24), (a * .21, .44, -.16)], .011, 10)
            s.box("vinyl", 0, .475, .0, .44, .05, .42, .020, 4)
            with s.at(0, .70, -.225, 0, -.16): s.box("vinyl", 0, 0, 0, .42, .26, .035, .016, 4)

    def valve(s, x, y, z, ry=0, r=.10, rx=0):
        with s.at(x, y, z, ry, rx):
            s.cyl("steel", (0, 0, 0), (0, 0, .11), .012, 12); s.tube("red", [(cos(a / 24 * tau) * r, sin(a / 24 * tau) * r, .11) for a in range(25)], .010, 9); s.cyl("red", (0, 0, .095), (0, 0, .125), .022, 16, bev=.004)
            for i in range(5): s.tube("red", [(0, 0, .11), (cos(i / 5 * tau) * r, sin(i / 5 * tau) * r, .11)], .006, 7)

    def gauge(s, x, y, z, ry=0, r=.055):
        with s.at(x, y, z, ry): s.cyl("steel", (0, 0, 0), (0, 0, .035), r, 28, bev=.005); s.cyl("paper", (0, 0, .034), (0, 0, .036), r * .88, 28); s.box("black", .012, .012, .037, .006, .052, .001, 0, 1); [s.box("black", cos(a) * r * .72, sin(a) * r * .72, .0372, .003, .003, .001, 0) for a in np.linspace(-.6, 3.7, 9)]
