"""The six places, three layers each: a fixed sky, a far tile and a middle tile."""
import numpy as np
from pix import Canvas, mix, ramp

H = 320
SKY_W, FAR_W, MID_W = 640, 800, 1040


def sky_canvas(*ramps, seed=1):
    c = Canvas(SKY_W, H, ramps, wrap=False, seed=seed)
    c.a[:] = True
    return c


def stars(c, n, y1, mat):
    for _ in range(n):
        x, y = c.rng.integers(0, c.w), int(c.rng.integers(12, y1) * c.rng.random() ** .4)
        c.put(c.rect(x, y, 1, 1), c.rng.uniform(.4, 1), mat)
        if _ % 9 == 0:
            c.marks.append(("star", int(x), int(y), 0, 0, "ffffff", _ // 9))
        if c.rng.random() < .06:
            c.put(c.line([(x - 1, y), (x + 1, y)]) | c.line([(x, y - 1), (x, y + 1)]), .8, mat)


def moon(c, x, y, r, mat, craters=True):
    m = c.ell(x, y, r, r)
    c.put(m, .82 - .30 * np.clip(((c.xx - x) * .6 + (c.yy - y) * .8) / r, -1, 1), mat)
    if craters:
        for dx, dy, cr in ((-.35, -.2, .22), (.25, .3, .28), (.38, -.35, .14), (-.1, .55, .13), (-.55, .28, .1), (.05, -.6, .1)):
            k = c.ell(x + dx * r, y + dy * r, cr * r, cr * r * .85) & m
            c.add(k, -.16)
            c.add(k & ~c.shift(k, 1, 1), -.08)


def clouds(c, y, h, seed, gain=.25, cut=.55, sx=120):
    n = c.noise(sx, 14, 4, seed)
    band = np.exp(-((c.yy - y) / h) ** 2)
    v = np.clip((n * band - cut * band.max() * .62) * 5, 0, 1)
    c.tone += v * gain


# ------------------------------------------------------------------ crypt --
def crypt():
    s = sky_canvas(ramp("07070f", "0b0b18", "101226", "171a38", "20264d", "2d3868"), ramp("1b2a5a", "2f56a0", "4f8fd6", "9fd6f5", "e6fbff"),
                   ramp("4a1f5c", "8a3a8e", "d06ab0"), seed=2)
    s.tone = .36 + .30 * s.glow(320, 120, 330) - .16 * (s.yy / H) + .05 * (s.noise(40, 40, 3, 1) - .5)
    # Far wall coursing and ribs of the vault.
    s.tone[(s.yy % 16 == 15)] -= .05
    for i in range(-4, 5):
        s.add(s.curve((320 + i * 26, 200), (320 + i * 60, 60), (320 + i * 130, -10), 3, 7), .07)
    # The rose window.
    cx, cy, r = 320, 112, 58
    rose_at = (cx, cy)
    s.put(s.ell(cx, cy, r + 7, r + 7), .62)
    s.bevel(s.ell(cx, cy, r + 7, r + 7), .12, .2, 2)
    s.put(s.ell(cx, cy, r + 2, r + 2), .1)
    ang = np.arctan2(s.yy - cy, s.xx - cx)
    rad = np.hypot(s.xx - cx, s.yy - cy)
    petal = np.abs(((ang / (2 * np.pi) * 12) % 1) - .5) * 2
    glass = (rad < r) & (petal < .82) & (rad > 15) & (np.abs(rad - 36) > 1.6)
    s.put(glass, .75 - .35 * rad / r + .16 * (((ang / (2 * np.pi) * 12).astype(int)) % 2), 1)
    rose = (rad < r) & (rad > 37.6) & (petal < .42)
    s.put(rose, .8 - .4 * (rad - 38) / 20, 2)
    s.put(rad < 13, .8 - rad / 40, 1)
    # Light falling from it.
    for k, off in enumerate((-120, -40, 40, 120)):
        beam = s.poly([(cx + off * .3 - 12, cy + 40), (cx + off * .3 + 12, cy + 40), (cx + off * 1.9 + 46, H), (cx + off * 1.9 - 46, H)])
        s.add(beam & (s.mat == 0), .11 * (1 - (s.yy - cy) / 260))

    f = Canvas(FAR_W, H, [ramp("06060d", "0a0a17", "10111f", "181a30", "242844", "343a5e", "474f78"), ramp("20407c", "4b86c8", "a5dcf4")], seed=3)
    full = f.rect(0, 0, FAR_W, H)
    f.put(full, .52 + .1 * (f.noise(30, 30, 3, 4) - .5) - .22 * np.clip((90 - f.yy) / 90, 0, 1))
    row = (f.yy // 10).astype(int)
    f.add(((f.yy % 10) == 9) | (((f.xx + (row % 2) * 10) % 20) == 19), -.09)
    f.add(f.noise(14, 10, 1, 8) > .8, .06)
    for i in range(5):
        cx = 80 + i * 160
        big = f.arch(cx, 52, 56, H)
        f.put(f.arch(cx, 42, 65, H), .74)
        f.bevel(f.arch(cx, 42, 65, H), .16, .22, 2)
        f.put(f.arch(cx, 48, 59, H), .30)
        f.erase(big)
        # Tracery: two lancets and an oculus.
        for m in (f.arch(cx - 28, 104, 26, H), f.arch(cx + 28, 104, 26, H)):
            rim = m & ~f.shift(m, 3, 0) | m & ~f.shift(m, -3, 0) | m & ~f.shift(m, 0, 3)
            f.put(rim, .5)
        o = f.ell(cx, 84, 13, 13) & ~f.ell(cx, 84, 10, 10)
        f.put(o, .55)
        f.bevel(o, .1, .1)
        # Clustered pier between bays.
        px = cx + 80
        for dx, w in ((-11, 8), (11, 8), (0, 14)):
            m = f.rect(px + dx - w // 2, 60, w, H)
            f.put(m, .55)
            f.round_shade(m, px + dx, w / 2, .5)
        for y in (58, 200, 262):
            m = f.rect(px - 18, y, 36, 6)
            f.put(m, .72)
            f.bevel(m, .15, .25)

    m_ = Canvas(MID_W, H, [ramp("040409", "08080f", "0e0e1b", "17182b", "23253f", "343859", "4b5178"), ramp("5a2418", "a04a22", "f09a3c", "ffe0a0"),
                           ramp("1c0a18", "3a1230", "641f45", "96345c")], seed=5)
    c = m_
    for i, x in enumerate((90, 350, 610, 870)):
        # A fat round column with drum joints.
        col = c.rect(x - 17, 30, 34, H)
        c.put(col, .46 + .08 * (c.noise(10, 16, 2, 11) - .5))
        c.round_shade(col, x, 17, .55)
        for y in range(62, H, 38):
            c.add(c.rect(x - 17, y, 34, 1), -.25)
            c.add(c.rect(x - 17, y + 1, 34, 1), .12)
        for k, (w, y, h) in enumerate(((54, 14, 9), (46, 23, 7), (40, 30, 5))):
            r_ = c.rect(x - w // 2, y, w, h)
            c.put(r_, .52 - .05 * k)
            c.bevel(r_, .18, .25)
        c.put(c.rect(x - 40, 0, 80, 14), .3)
        # Ribs springing off to the next column.
        for sgn in (-1, 1):
            rib = c.curve((x + sgn * 24, 18), (x + sgn * 70, 2), (x + sgn * 130, -14), 9, 7)
            c.put(rib, .34)
            c.add(rib & ~c.shift(rib, 0, -2), -.15)
        if i % 2 == 0:  # hooded mourner
            sx = x + 130
            base = c.rect(sx - 17, 236, 34, 90)
            c.put(base, .42)
            c.bevel(base, .16, .2)
            c.put(c.rect(sx - 21, 230, 42, 7), .56)
            c.bevel(c.rect(sx - 21, 230, 42, 7), .15, .2)
            robe = c.poly([(sx - 15, 230), (sx - 11, 186), (sx - 6, 170), (sx, 163), (sx + 6, 170), (sx + 11, 186), (sx + 15, 230)])
            c.put(robe, .48)
            c.round_shade(robe, sx, 14, .5)
            for k in (-7, -2, 4, 9):
                c.add(c.line([(sx + k * .5, 192), (sx + k, 229)]), -.14)
            c.put(c.ell(sx, 174, 4, 6), .02)
            c.put(c.rect(sx - 6, 194, 12, 4), .62)
        else:  # tattered banner
            sx = x + 130
            c.put(c.rect(sx - 20, 60, 40, 3), .6)
            b = c.poly([(sx - 17, 62), (sx + 17, 62), (sx + 17, 150), (sx + 9, 138), (sx + 2, 156), (sx - 6, 140), (sx - 17, 152)])
            c.put(b, .52 + .16 * np.sin((c.xx - sx) / 4.2), 2)
            c.put(c.ell(sx, 92, 8, 7) & b, .95, 2)
            c.put((c.rect(sx - 5, 97, 10, 6)) & b, .95, 2)
            c.put((c.rect(sx - 5, 91, 3, 4) | c.rect(sx + 2, 91, 3, 4)) & b, .1, 2)
    # Chandeliers.
    for sx in (220, 740):
        c.put(c.line([(sx, 0), (sx, 74)]), .5)
        c.put(c.curve((sx - 26, 78), (sx, 94), (sx + 26, 78), 3), .55)
        for k in (-26, -9, 9, 26):
            y = 76 if abs(k) > 20 else 84
            c.put(c.rect(sx + k - 1, y - 5, 3, 6), .8)
            c.put(c.rect(sx + k, y - 9, 1, 3), .9, 1)
            c.put(c.rect(sx + k, y - 8, 1, 2), 1.0, 1)
            c.marks.append(("glow", sx + k, y - 7, 13, "ffb050", abs(k) % 2))
    s.marks += [("glow", *rose_at, 92, "5f9fe8", 0), ("glow", *rose_at, 60, "d070c0", 1)]
    return s, f, m_


# ------------------------------------------------- forest over black water --
def gnarled(c, x, base, height, w, tone, lean=0, seed=0, twigs=True, roots=True):
    rng = np.random.default_rng(seed + 50)
    top = base - height
    trunk = c.curve((x, base + 10), (x + lean * .2 + rng.uniform(-6, 6), base - height * .5), (x + lean, top), w, w * .45, 40)
    parts = [trunk]
    if roots:
        for k in (-1, 1):
            for j in range(2):
                parts.append(c.curve((x + k * w * .2, base - 16 - j * 9), (x + k * w * .7, base - 8), (x + k * (w * (1.0 + .5 * j) + 4), base + 12), w * .34, 2))
    n = 5 if twigs else 3
    for i in range(n):
        k = -1 if (i + seed) % 2 else 1
        y = top + height * (.02 + .13 * i)
        L = rng.uniform(.28, .5) * height * (1 - .1 * i)
        x0 = x + lean * (1 - (y - top) / height)
        tip = (x0 + k * L, y - rng.uniform(.05, .4) * L)
        parts.append(c.curve((x0, y + 8), (x0 + k * L * .5, y + rng.uniform(-6, 10)), tip, w * .34, 1.4))
        if twigs:
            for j in range(3):
                t = .4 + .2 * j
                bx, by = x0 + k * L * t, y + 4 + (tip[1] - y) * t
                parts.append(c.curve((bx, by), (bx + k * 5, by - 8), (bx + k * rng.uniform(4, 16), by - rng.uniform(12, 26)), 2.4, 1))
    m = np.logical_or.reduce(parts)
    c.put(m, tone)
    return m, trunk


def forest():
    s = sky_canvas(ramp("050b14", "081420", "0c2030", "123044", "1c465a", "2f6470", "58908c"), ramp("7fa79c", "b9d3bb", "e4eccf", "fbfbe8"),
                   ramp("3d6a72", "9ccabf", "f0fff0"), seed=4)
    s.tone = .10 + .42 * (s.yy / H) ** 1.5 + .62 * s.glow(430, 104, 230) ** 1.7 + .03 * (s.noise(60, 40, 3, 2) - .5)
    stars(s, 150, 190, 2)
    moon(s, 430, 104, 40, 1)
    clouds(s, 108, 26, 9, .16, .55, 200)
    s.marks.append(("glow", 430, 104, 74, "cfe8d0", 0))
    clouds(s, 200, 40, 12, .20, .5, 260)

    f = Canvas(FAR_W, H, [ramp("0a1a26", "102834", "17384a", "22505c", "336c70", "4c8a84")], seed=6)
    for depth, (n, tone, w) in enumerate(((17, .46, 6), (11, .32, 9), (7, .16, 13))):
        for i in range(n):
            x = (i + f.rng.uniform(.1, .9)) * FAR_W / n
            lean = f.rng.uniform(-22, 22)
            m = f.curve((x, H), (x + lean * .3, 160), (x + lean, -10), w * f.rng.uniform(.7, 1.3), w * .5, 30)
            fog = np.clip((f.yy - 150) / 170, 0, 1) * (.30 - .06 * depth)
            f.put(m, tone + fog)
            for j in range(2):
                y = f.rng.uniform(20, 150)
                k = f.rng.choice([-1, 1])
                L = f.rng.uniform(20, 54)
                f.put(f.curve((x + lean * (1 - y / H), y), (x + k * L * .5, y - 4), (x + k * L, y - f.rng.uniform(8, 34)), w * .36, 1), tone + .02)
        # Undergrowth hump.
        hump = f.yy > 268 + 12 * depth - 16 * f.noise(90, 400, 2, 30 + depth)[0][None, :]
        f.put(hump, tone + .10)

    c = Canvas(MID_W, H, [ramp("03070b", "060d13", "0a161d", "10232b", "19353b", "284f4d", "3f7065"), ramp("6a4a14", "d99a2c", "ffe58a"),
                          ramp("0a1a16", "12302a", "1f4a3a", "34694a")], seed=8)
    for i, (x, h, w, lean) in enumerate(((110, 300, 34, 30), (400, 280, 26, -36), (640, 310, 40, 22), (900, 270, 24, -18))):
        m, trunk = gnarled(c, x, 300, h, w, .34, lean, seed=i)
        c.round_shade(m & c.rect(x - 60, 0, 120, H), x + lean * .3, w, .34, .5)
        bark = c.noise(5, 40, 2, 21 + i) > .58
        c.add(m & bark, -.13)
        c.add(m & ~c.shift(m, -1, 0), .20)  # moon side
        # Hollow with something looking out.
        if i in (0, 2):
            hx, hy = x + lean * .35, 196
            c.put(c.ell(hx, hy, 6, 9), .0)
            for dx in (-3, 2):
                c.put(c.rect(hx + dx, hy - 1, 2, 2), .9, 1)
                c.marks.append(("rect", int(hx + dx), int(hy - 1), 2, 2, "fff6b0", i))
        # Hanging moss.
        for _ in range(26):
            mx = int(x + c.rng.uniform(-95, 95))
            col = np.nonzero(m[: 220, mx % MID_W])[0]
            if len(col):
                y = int(col[-1]) + 1
                L = int(c.rng.uniform(6, 30))
                c.put(c.line([(mx, y), (mx + c.rng.integers(-1, 2), y + L)]), .55 - .2 * c.rng.random(), 2)
    # Canopy closing over the top.
    canopy = c.noise(46, 30, 4, 40) * 60 + 22 * np.sin(c.xx / MID_W * 2 * np.pi * 3) ** 2
    leaf = c.yy < canopy - 4
    c.put(leaf, .16 + .28 * c.noise(7, 6, 2, 41), 0)
    c.add(leaf & ~c.shift(leaf, 0, -2), .10)
    # Reeds in the shallows.
    for _ in range(70):
        x = c.rng.uniform(0, MID_W)
        L = c.rng.uniform(16, 46)
        k = c.rng.uniform(-7, 7)
        c.put(c.curve((x, 312), (x, 312 - L * .6), (x + k, 312 - L), 1.6, 1), .30 + .25 * c.rng.random(), 2)
        if c.rng.random() < .3:
            c.put(c.rect(round(x + k) - 1, round(312 - L) - 6, 2, 7), .4)
    return s, f, c


# ----------------------------------------------------------------- grotto --
def shroom(c, x, base, h, r, stem_mat, cap_mat, glow_mat, lean=0, tone=.5):
    top = base - h
    st = c.curve((x, base + 4), (x + lean * .2, base - h * .5), (x + lean, top), r * .42, r * .24, 30)
    c.put(st, tone * .9, stem_mat)
    c.round_shade(st, x + lean * .5, r * .3, .5)
    cx = x + lean
    cap = c.ell(cx, top, r, r * .62) & (c.yy <= top + 1)
    under = c.ell(cx, top, r * .96, r * .2) & (c.yy >= top)
    c.put(under, .55, glow_mat)
    gill = ((c.xx - cx) * 9 / r).astype(int) % 2 == 0
    c.add(under & gill, .3)
    c.put(cap, tone + .1, cap_mat)
    u = (c.xx - cx) / r
    v = (top - c.yy) / (r * .62)
    c.add(cap, .30 * v - .22 * u)
    c.add(cap & (c.yy > top - 3), -.18)
    c.marks.append(("glow", int(cx % c.w), int(top - r * .2), int(r * 1.5), "60f0dc" if cap_mat == 1 or cap_mat == 3 else "f088e0", int(x) // 40))
    rng = np.random.default_rng(int(x * 7 + h))
    for _ in range(int(3 + r / 6)):
        a, b = rng.uniform(-.7, .7), rng.uniform(.15, .8)
        k = c.ell(cx + a * r * (1 - b * .4), top - b * r * .55, r * .10 + 1, r * .07 + 1) & cap
        c.put(k, .85, glow_mat)


def grotto():
    s = sky_canvas(ramp("08060f", "0d0a1a", "140f2a", "1c1840", "242858", "2c4070", "3a6488"), seed=5)
    s.tone = .16 + .62 * s.glow(380, 236, 320, .8) + .34 * s.glow(110, 150, 190) + .13 * (s.noise(70, 50, 4, 3) - .5)
    for i in range(16):
        x, w = s.rng.uniform(0, 640), s.rng.uniform(10, 34)
        L = s.rng.uniform(50, 170)
        s.add(s.poly([(x - w, 0), (x + w, 0), (x + 2, L), (x - 1, L + 12)]), -.10)

    f = Canvas(FAR_W, H, [ramp("0a0816", "110d24", "1a1436", "261d4a", "352a60", "493c78"), ramp("0f4a5c", "1f8f96", "5fe0cc", "d8fff0"), ramp("3a1450", "6e2a86", "b455b8", "f0a0e0")], seed=7)
    n = f.noise(26, 60, 3, 5)
    for i in range(9):
        x = i * FAR_W / 9 + f.rng.uniform(-18, 18)
        w = f.rng.uniform(12, 30)
        waist = 150 + f.rng.uniform(-30, 30)
        d = np.minimum(np.abs(f.xx - x), FAR_W - np.abs(f.xx - x))
        m = d < w * (.45 + (np.abs(f.yy - waist) / 150) ** 2.2) + (n - .5) * 10
        f.put(m, .42)
        f.add(m, .20 * (n - .5) * 2)
        f.add(m & ~f.shift(m, 1, 0), .25)
        f.add(m & ((f.yy + n * 14).astype(int) % 11 == 0), -.10)
    roof = f.yy < 26 + 34 * f.noise(60, 400, 3, 9)[0][None, :] + 44 * np.clip(f.noise(16, 400, 1, 13)[0][None, :] - .6, 0, 1) * 2.5
    f.put(roof, .30 + .15 * n)
    f.add(roof & ~f.shift(roof, 0, -1), .22)
    floor = f.yy > 276 - 30 * f.noise(80, 400, 3, 15)[0][None, :]
    f.put(floor, .34 + .15 * n)
    f.add(floor & ~f.shift(floor, 0, 1), .25)
    for x, y, r in ((70, 235, 70), (275, 205, 110), (470, 220, 80), (655, 200, 120), (770, 245, 60)):
        f.add(f.a, .55 * f.glow(x, y, r) ** 1.5)
    for x, b, h, r in ((60, 268, 40, 14), (92, 272, 26, 9), (260, 262, 58, 18), (300, 268, 30, 10), (470, 266, 46, 15), (640, 262, 66, 20), (680, 268, 34, 11), (770, 270, 28, 9)):
        shroom(f, x, b, h, r, 0, 2 if int(x) % 3 == 0 else 1, 1, 0, .42)

    c = Canvas(MID_W, H, [ramp("06050d", "0c0918", "151026", "221a38", "33284e", "4a3c68"), ramp("0c3f52", "168090", "3fd0c0", "b8ffe8"),
                          ramp("2c0e40", "5c2074", "a040a0", "e884d0", "ffd0f0"), ramp("17304a", "245a78", "3c94a8")], seed=9)
    for x, b, h, r, l, cap in ((120, 306, 190, 52, 16, 2), (205, 310, 104, 30, -8, 3), (430, 308, 150, 40, -20, 3), (520, 312, 72, 22, 8, 2), (690, 306, 214, 60, 12, 2), (800, 310, 118, 32, 14, 3), (960, 308, 160, 44, -12, 2)):
        shroom(c, x, b, h, r, 0, cap, 1, l, .44)
    for _ in range(40):  # threads from the roof
        x, L = c.rng.uniform(0, MID_W), c.rng.uniform(20, 120)
        c.put(c.line([(x, 0), (x + c.rng.uniform(-2, 2), L)]), .5)
        c.put(c.rect(int(x), int(L), 1, 2), .85, 1)
    return s, f, c


# ---------------------------------------------------------------- foundry --
def gear(c, x, y, r, teeth, tone, mat=0, hub=True):
    ang = np.arctan2(c.yy - y, c.xx - x)
    dx = c.xx - x
    if c.wrap:
        dx = (dx + c.w / 2) % c.w - c.w / 2
        ang = np.arctan2(c.yy - y, dx)
    d = np.hypot(dx, c.yy - y)
    t = ((ang / (2 * np.pi) * teeth) % 1) < .52
    m = (d < r * .86) | ((d < r) & t)
    spokes = (np.abs(((ang / (2 * np.pi) * 6) % 1) - .5) < .10 + 2.0 / np.maximum(d, 1))
    hole = (d < r * .66) & (d > r * .26) & ~spokes
    m &= ~hole
    c.put(m, tone + .10 * ((c.noise(9, 9, 2, 77) - .5)), mat)
    c.bevel(m, .16, .18)
    c.add(m & (np.abs(d - r * .78) < 1), -.14)
    if hub:
        c.put(d < r * .12, .05, mat)
    return m


GEARS = ((130, 214, 74, 16), (232, 262, 42, 10), (560, 176, 58, 13), (880, 236, 88, 18), (772, 156, 34, 9))
GEAR_RAMP = ramp("070405", "100809", "1c0e0d", "2d1812", "44261a", "633a26", "8a5634")


def gear_sprites():
    out = {}
    for _, _, r, t in GEARS:
        c = Canvas(r * 2 + 6, r * 2 + 6, [GEAR_RAMP], wrap=False, seed=r)
        gear(c, r + 3, r + 3, r, t, .46)
        out[r] = c.image()
    return out


def foundry():
    s = sky_canvas(ramp("0c0506", "18090a", "260e0c", "3a160e", "561f10", "7e3012", "b04a16", "e07a26"), seed=6)
    s.tone = .10 + .62 * (s.yy / H) ** 2.0 + .20 * s.glow(200, 330, 260) + .18 * s.glow(520, 330, 220) + .09 * (s.noise(80, 40, 4, 6) - .5)
    clouds(s, 130, 60, 5, .10, .5, 150)

    f = Canvas(FAR_W, H, [ramp("0c0607", "170b0b", "24110f", "361a14", "4c261a", "673722"), ramp("7a2408", "d4560e", "ffa62e", "fff0a8")], seed=8)
    f.put(f.yy > 214, .30)
    x = 0
    while x < FAR_W - 20:
        w = int(f.rng.integers(44, 92))
        w = min(w, FAR_W - x)
        h = int(f.rng.integers(70, 180))
        b = f.rect(x, H - h, w, h)
        f.put(b, .34 + .06 * f.rng.random())
        f.bevel(b, .12, .14, 2)
        for yy in range(H - h + 10, H, 14):
            f.add(f.rect(x, yy, w, 1) & b, -.08)
        kind = f.rng.integers(0, 3)
        if kind == 0:  # stacks
            for k in range(2):
                sx = x + 10 + k * (w // 2)
                st = f.rect(sx, H - h - 62 - 22 * k, 13, 70 + 22 * k)
                f.put(st, .36)
                f.round_shade(st, sx + 6, 7, .4)
                f.put(f.rect(sx - 2, H - h - 64 - 22 * k, 17, 5), .55)
                f.put(f.rect(sx + 1, H - h - 66 - 22 * k, 11, 2), .6, 1)
        elif kind == 1:  # furnace mouth
            cx, cy = x + w // 2, H - 46
            f.put(f.arch(cx, cy - 22, 17, cy + 22, False), .5)
            f.put(f.arch(cx, cy - 17, 13, cy + 22, False), .45 + .5 * (f.yy - cy + 22) / 44, 1)
            for k in range(-9, 10, 6):
                f.put(f.rect(cx + k, cy - 14, 2, 36), .15)
            f.marks.append(("glow", cx, cy, 30, "ff8a30", len(f.marks)))
        else:  # lit slots
            for yy in range(H - h + 16, H - 30, 26):
                for xx in range(x + 9, x + w - 9, 16):
                    if f.rng.random() < .6:
                        f.put(f.rect(xx, yy, 7, 10), .35 + .5 * f.rng.random(), 1)
                        f.marks.append(("rect", xx, yy, 7, 10, "ffe08a", len(f.marks)))
        x += w
    for y in (96, 150):  # pipe runs
        p = f.rect(0, y, FAR_W, 7)
        f.put(p, .44 - .16 * (f.yy - y) / 7 * 1.4)
        for k in range(0, FAR_W, 80):
            f.put(f.rect(k + (y % 40), y - 2, 6, 11), .55)

    c = Canvas(MID_W, H, [ramp("070405", "100809", "1c0e0d", "2d1812", "44261a", "633a26", "8a5634"), ramp("8a2a08", "e8680f", "ffbe45", "fff6c0")], seed=10)
    # Gears turn on the beat, so the game draws them; see gear_sprites().
    for k, (gx, gy, gr, t) in enumerate(GEARS):
        c.marks.append(("gear", gx, gy, gr, t, 1 if k % 2 else -1))
    for x in (30, 360, 690, 1000):  # riveted girders
        g = c.rect(x - 10, 0, 20, H)
        c.put(g, .36)
        c.bevel(g, .2, .2, 2)
        for y in range(8, H, 22):
            c.put(c.rect(x - 6, y, 2, 2) | c.rect(x + 5, y, 2, 2), .85)
            c.add(c.line([(x - 8, y + 4), (x + 8, y + 18)], 2), -.12)
    b = c.rect(0, 26, MID_W, 16)
    c.put(b, .34)
    c.bevel(b, .2, .2, 2)
    for x in range(6, MID_W, 26):
        c.put(c.rect(x, 33, 2, 2), .85)
    for x, L in ((95, 120), (300, 170), (470, 96), (640, 140), (820, 90), (940, 150)):  # chains and crucibles
        for y in range(42, L, 6):
            c.put(c.rect(x - 1, y, 3, 4), .55)
            c.put(c.rect(x, y + 1, 1, 2), .1)
        if L > 130:
            cr = c.poly([(x - 20, L), (x + 20, L), (x + 14, L + 28), (x - 14, L + 28)])
            c.put(cr, .42)
            c.round_shade(cr, x, 18, .5)
            c.put(c.rect(x - 21, L - 3, 42, 5), .62)
            c.put(c.rect(x - 17, L - 4, 34, 2), .9, 1)
            c.marks.append(("glow", x, L - 4, 24, "ffb040", x // 100))
            c.put(c.rect(x + 10, L + 1, 2, 12), .7, 1)
        else:
            c.put(c.curve((x, L), (x + 9, L + 8), (x, L + 15), 3), .6)
    return s, f, c


# ------------------------------------------------------------------ frost --
def frost():
    s = sky_canvas(ramp("060a1c", "0a1230", "101d48", "183063", "28508a", "4a80b0", "86b8d0"), ramp("0e2a4c", "17605f", "2fae88", "8cf0b4"), ramp("1a2050", "40348c", "8a5cc4", "e0a8f0"),
                   ramp("5a7ab0", "b8d4f0", "ffffff"), seed=7)
    s.tone = .12 + .52 * (s.yy / H) ** 1.5 + .02 * s.noise(60, 60, 2, 3)
    stars(s, 220, 200, 3)
    for k, (base, amp, mat, sd) in enumerate(((112, 34, 1, 5), (74, 26, 2, 8), (148, 22, 1, 11))):  # aurora
        y0 = base + amp * np.sin(s.xx / 640 * 2 * np.pi * (1.1 + .4 * k) + k * 2) + 16 * (s.noise(90, 400, 2, sd)[0][None, :] - .5) * 2
        d = y0 - s.yy
        stri = .65 + .7 * (s.noise(7, 500, 2, sd + 1)[0][None, :] - .3)
        v = np.where(d > 0, np.exp(-d / (44 - 8 * k)), np.exp(d / 5)) * stri
        dith = np.tile(np.array([[.12, .62], [.87, .37]]), (160, 320))
        m = v * 1.15 > .22 + .45 * dith
        s.put(m & (s.yy < 230), np.clip(v, 0, 1), mat)

    f = Canvas(FAR_W, H, [ramp("0e1c3e", "17305c", "244c7e", "3c74a4", "6aa4c8", "a8d4e8", "e8f8ff")], seed=9)
    for d, (n, hh, base, tone) in enumerate(((6, 170, 300, .42), (8, 120, 320, .24))):
        for i in range(n):
            x = (i + f.rng.uniform(.2, .8)) * FAR_W / n
            h, w = hh * f.rng.uniform(.65, 1.05), hh * f.rng.uniform(.62, .95)
            peak = (x, base - h)
            m = f.poly([(x - w, H), (x - w * .52, base - h * .42), (x - w * .3, base - h * .56), peak, (x + w * .25, base - h * .66), (x + w * .5, base - h * .36), (x + w, H)])
            f.put(m, tone)
            n1 = f.noise(24, 30, 3, 60 + i + d * 9)
            ridge = x + (n1 - .5) * 44 + (f.yy - peak[1]) * .10
            f.add(m & (f.xx < ridge), .20)  # moonlit face
            snow = m & (f.yy < peak[1] + h * .34 + (n1 - .5) * 60)
            f.add(snow, .30)
            f.add(m, .16 * np.clip((f.yy - 200) / 120, 0, 1))

    c = Canvas(MID_W, H, [ramp("050b1c", "0a1730", "12284a", "1d4068", "33668e", "5e9ab8", "a4d2e2", "eefaff")], seed=11)
    # A broken aqueduct trailing icicles.
    for i in range(3):
        x = 380 + i * 92
        c.put(c.rect(x - 46, 128, 92, 26), .30)
        pier = c.rect(x - 46 - 10, 128, 20, H)
        c.put(pier, .30)
        c.round_shade(pier, x - 46, 11, .3)
    deck = c.rect(324, 122, 290, 12)
    c.put(deck, .38)
    for i in range(3):
        x = 380 + i * 92
        c.erase(c.arch(x, 140, 35, H, False) & c.rect(x - 35, 134, 70, H))
    end = c.poly([(604, 100), (640, 100), (640, H), (616, H), (606, 210), (612, 170), (600, 140)])
    c.erase(end)
    block = c.a & c.rect(310, 118, 320, H)
    c.add(block & (((c.yy % 9) == 8) | (((c.xx + ((c.yy // 9) % 2) * 9) % 18) == 17)), -.10)
    c.put(c.rect(322, 118, 284, 4) & ~end, .92)
    for x in range(326, 604, 5):
        L = c.rng.uniform(3, 17)
        c.put(c.poly([(x, 134), (x + 3, 134), (x + 1, 134 + L)]), .70 + .2 * c.rng.random())
    # Snow-laden pines.
    for x, h, w in ((40, 190, 46), (110, 140, 34), (190, 230, 56), (268, 120, 30), (700, 210, 52), (770, 150, 36), (850, 250, 60), (930, 160, 38), (1000, 120, 30)):
        c.put(c.rect(x - 3, 300 - 20, 6, 40), .15)
        tiers = 6
        for t in range(tiers):
            y0 = 306 - h + t * h / tiers * .92
            ww = w * (t + 1.6) / (tiers + .6)
            hh = h / tiers * 1.75
            m = c.poly([(x, y0), (x + ww, y0 + hh), (x + ww * .45, y0 + hh - 4), (x, y0 + hh + 3), (x - ww * .5, y0 + hh - 4), (x - ww, y0 + hh)])
            c.put(m, .22 - .12 * (c.xx - x) / w)
            top = m & ~c.shift(m, 0, 3 + t % 2)
            c.put(top & (c.noise(9, 9, 2, int(x) + t) > .36), .80 - .34 * (c.xx - x) / w)
    drift = c.yy > 296 - 16 * c.noise(110, 400, 2, 71)[0][None, :]
    c.put(drift, .50)
    c.add(drift & ~c.shift(drift, 0, 2), .35)
    return s, f, c


# ----------------------------------------------------------------- hallow --
def house(c, x, base, w, h, tone, lit, mat=0, glow=1, steep=1.0, steeple=False):
    b = c.rect(x, base - h, w, h + 40)
    c.put(b, tone, mat)
    c.bevel(b, .05, .10, 2)
    rh = w * .62 * steep
    roof = c.poly([(x - 5, base - h + 2), (x + w * .5, base - h - rh), (x + w + 5, base - h + 2)])
    c.put(roof, tone - .10, mat)
    c.add(roof & ~c.shift(roof, 1, 1), .20)
    c.add(roof & (c.yy.astype(int) % 5 == 0), -.06)
    if steeple:
        c.put(c.line([(x + w * .5, base - h - rh - 14), (x + w * .5, base - h - rh)]), tone, mat)
        c.put(c.line([(x + w * .5 - 4, base - h - rh - 9), (x + w * .5 + 4, base - h - rh - 9)]), tone, mat)
    else:
        c.put(c.rect(x + w * .72, base - h - rh * .75, 6, rh * .6), tone - .05, mat)
    for wy in range(int(base - h + 9), int(base - 10), 20):
        for wx in range(int(x + 7), int(x + w - 9), 15):
            on = lit and c.rng.random() < .62
            m = c.rect(wx, wy, 7, 9)
            c.put(m, .75 if on else .05, glow if on else mat)
            if lit:
                c.marks.append(("rect", int(wx), int(wy), 7, 9, "fff0a0", len(c.marks)))
            c.put(c.rect(wx + 3, wy, 1, 9) | c.rect(wx, wy + 4, 7, 1), tone - .08, mat)


def hallow():
    s = sky_canvas(ramp("0b0820", "160f34", "28184c", "442560", "6b356c", "9c4a68", "d06e5e", "f0a262"), ramp("c8843c", "f0bc5c", "ffe49a", "fffbe0"), ramp("7a5a8c", "e0b8c8", "ffffff"), seed=8)
    s.tone = .06 + .62 * (s.yy / H) ** 1.35 + .46 * s.glow(212, 156, 250) ** 1.6 + .02 * s.noise(50, 50, 2, 4)
    stars(s, 150, 150, 2)
    moon(s, 212, 156, 74, 1)
    s.marks.append(("glow", 212, 156, 118, "f0a860", 0))
    clouds(s, 150, 40, 21, .18, .58, 240)
    band = (np.exp(-((s.yy - 178) / 9) ** 2) * s.noise(170, 12, 3, 33)) > .42
    s.put(band, .42)
    band = (np.exp(-((s.yy - 128) / 6) ** 2) * s.noise(150, 12, 3, 35)) > .47
    s.put(band, .36)

    f = Canvas(FAR_W, H, [ramp("100a26", "1c1038", "2e1a4c", "47275c", "68365f"), ramp("c06a20", "f8b040", "fff0a0")], seed=12)
    hill = f.yy > 224 - 40 * np.sin(f.xx / FAR_W * 2 * np.pi - .6) - 14 * f.noise(120, 400, 2, 14)[0][None, :]
    f.put(hill, .62)
    top = np.argmax(hill, 0)
    for x, w, h, st in ((60, 34, 30, 0), (104, 26, 40, 0), (142, 44, 28, 0), (196, 22, 74, 1), (222, 48, 34, 0), (284, 30, 40, 0), (326, 40, 26, 0), (690, 32, 26, 0), (740, 26, 34, 0)):
        house(f, x, top[x] + 12, w, h, .42, True, steep=2.0 if st else 1.0, steeple=bool(st))
    # Windmill on the far rise.
    wx = 520
    wy = top[wx] + 6
    f.put(f.poly([(wx - 14, wy), (wx - 8, wy - 52), (wx + 8, wy - 52), (wx + 14, wy)]), .42)
    f.put(f.poly([(wx - 10, wy - 52), (wx, wy - 64), (wx + 10, wy - 52)]), .30)
    for a in (.5, .5 + np.pi / 2, .5 + np.pi, .5 + 1.5 * np.pi):
        ex, ey = wx + np.cos(a) * 38, wy - 52 + np.sin(a) * 38
        f.put(f.line([(wx, wy - 52), (ex, ey)], 2), .28)
        nx, ny = -np.sin(a) * 8, np.cos(a) * 8
        f.put(f.poly([(wx + np.cos(a) * 10, wy - 52 + np.sin(a) * 10), (ex, ey), (ex + nx, ey + ny), (wx + np.cos(a) * 10 + nx, wy - 52 + np.sin(a) * 10 + ny)]) & (((f.xx + f.yy).astype(int) % 3) > 0), .34)
    near = f.yy > 286 - 26 * f.noise(140, 400, 2, 19)[0][None, :]
    f.put(near, .34)
    f.add(near & ~f.shift(near, 0, 1), .22)

    c = Canvas(MID_W, H, [ramp("07050f", "0d0819", "160e27", "241638", "38214a", "543058"), ramp("a04a10", "f09828", "ffe890")], seed=14)
    ground = c.yy > 296 - 24 * c.noise(130, 400, 2, 23)[0][None, :]
    gtop = np.argmax(ground, 0)
    for i, (x, h, w, l) in enumerate(((120, 210, 24, 34), (560, 240, 30, -40), (880, 180, 20, 24))):
        m, _ = gnarled(c, x, gtop[x] + 4, h, w, .24, l, seed=20 + i)
        c.add(m & ~c.shift(m, 1, 0), .20)
        c.add(m & (c.noise(5, 30, 2, 90 + i) > .6), -.08)
    # Mausoleum.
    x, b = 320, gtop[320] + 6
    m = c.rect(x - 40, b - 74, 80, 80)
    c.put(m, .38)
    c.add(m & (((c.yy % 10) == 9) | (((c.xx + ((c.yy // 10) % 2) * 9) % 18) == 17)), -.09)
    roof = c.poly([(x - 50, b - 74), (x, b - 104), (x + 50, b - 74)])
    c.put(roof, .46)
    c.bevel(roof, .16, .2, 2)
    for k in (-34, -16, 10, 28):
        col = c.rect(x + k, b - 70, 7, 72)
        c.put(col, .55)
        c.round_shade(col, x + k + 3, 4, .4)
    c.put(c.arch(x, b - 58, 9, b + 6, False), .02)
    for k in (-6, -2, 2, 6):
        c.put(c.rect(x + k, b - 50, 1, 52), .42)
    # Headstones and crosses all along the rise.
    for i in range(26):
        x = int(c.rng.uniform(0, MID_W))
        if 262 < x < 378:
            continue
        b, w, h = gtop[x] + 4, c.rng.integers(10, 17), c.rng.integers(14, 27)
        if c.rng.random() < .3:
            m = c.rect(x - 2, b - h - 6, 4, h + 8) | c.rect(x - 7, b - h, 14, 4)
        else:
            m = c.rect(x - w // 2, b - h + 5, w, h) | c.ell(x, b - h + 5, w / 2 - .5, 6)
        c.put(m, .36 + .08 * c.rng.random())
        c.bevel(m, .18, .16)
    c.put(ground, .20 + .10 * c.noise(20, 14, 2, 25))
    c.add(ground & ~c.shift(ground, 0, 1), .26)
    # Iron railings in front.
    for x in range(420, 800, 8):
        y = gtop[x % MID_W] - 22
        c.put(c.rect(x, y, 1, 40), .10)
        c.put(c.rect(x - 1, y - 2, 3, 2), .16)
    for x in range(420, 796):
        for dy in (-16, 6):
            c.put(c.rect(x, gtop[x] + dy, 1, 1), .12)
    return s, f, c


PLACES = dict(crypt=crypt, forest=forest, grotto=grotto, foundry=foundry, frost=frost, hallow=hallow)
