"""Terrain tiles: one 320x64 sheet per place.

Columns of 64px: cut stone, natural ground, iron, crumbling stone, dressing.
Dressing rows 0-3 stand up out of the ground, 4-15 lie on it, 17-31 hang from
undersides. The terrain shader does edges, depth and light."""
import numpy as np
from pix import Canvas, mix, ramp

W = 64


def blocks(c, bw, bh, tone=.5, var=.22, mortar=.0, chip=True, seed=0):
    rng = np.random.default_rng(seed)
    y, row = 0, 0
    while y < W:
        x = (row % 2) * (bw // 2)
        while x < W + (row % 2) * (bw // 2):
            w = bw
            m = c.rect(x % W, y, w - 1, bh - 1)
            m &= c.yy < y + bh - 1
            t = tone + rng.uniform(-var, var) * .6
            c.put(m, t)
            c.add(m & (c.yy == y), .13)
            c.add(m & (c.yy == y + bh - 2), -.12)
            c.add(m & ~c.shift(m, 1, 0), .08)
            c.add(m & ~c.shift(m, -1, 0), -.10)
            if chip and rng.random() < .5:  # a crack or a knocked corner
                cx, cy = x + rng.integers(2, max(3, w - 3)), y + rng.integers(1, bh - 2)
                c.add(c.line([(cx, cy), (cx + rng.integers(-3, 4), cy + rng.integers(1, 4))]) & m, -.2)
            x += bw
        y += bh
        row += 1
    c.add(c.a, .10 * (c.noise(5, 5, 2, seed + 3) - .5))


def strata(c, tone, seed, scale=12, squash=.45, facets=True):
    n = c.noise(scale, scale * squash, 3, seed)
    big = c.noise(26, 18, 2, seed + 9)
    c.tone += tone + .42 * (n - .5) + .20 * (big - .5)
    if facets:
        g = n - c.shift(n * 1.0, 1, 1) if False else n - np.roll(np.roll(n, 1, 0), 1, 1)
        c.tone += np.clip(g * 3.2, -.16, .16)


def pebbles(c, n, seed, lo=.55, hi=.85, mat=0, rmax=3):
    rng = np.random.default_rng(seed)
    for _ in range(n):
        x, y, r = rng.uniform(0, W), rng.uniform(4, W - 4), rng.uniform(1.2, rmax)
        m = c.ell(x, y, r * 1.25, r)
        c.put(m, rng.uniform(lo, hi), mat)
        c.add(m & ~c.shift(m, 0, 1), .12)
        c.add(m & ~c.shift(m, 0, -1), -.22)


def skull(c, x, y, tone=.8, mat=1):
    c.put(c.ell(x, y, 3, 2.6) | c.rect(x - 1, y + 2, 4, 2), tone, mat)
    c.put(c.rect(x - 2, y, 1, 1) | c.rect(x + 1, y, 1, 1) | c.rect(x, y + 2, 1, 1), .0, mat)


def bone(c, x, y, L, ang, tone=.75, mat=1):
    ex, ey = x + np.cos(ang) * L, y + np.sin(ang) * L
    c.put(c.line([(x, y), (ex, ey)]), tone, mat)
    for px, py in ((x, y), (ex, ey)):
        c.put(c.rect(round(px) - 0, round(py) - 1, 2, 2), tone + .1, mat)


def fringe(c, up, lie, tone_hi, tone_lo, mat=0, blade=True, seed=0, solid=2):
    """Growth on top: `up` px tall blades, `lie` px of drape."""
    rng = np.random.default_rng(seed)
    h = up * (rng.random(W) ** 1.3)
    h = np.where(rng.random(W) < (.75 if blade else 1), h, 0)
    d = solid + lie * np.convolve(np.r_[rng.random(W), rng.random(4)], np.ones(5) / 5, "same")[:W] ** 1.4 * 1.6
    m = (c.yy >= 4 - h[None, :]) & (c.yy < 4 + d[None, :]) & (c.yy < 16)
    c.put(m, tone_hi + (tone_lo - tone_hi) * np.clip((c.yy - 3) / 9, 0, 1) + rng.uniform(-.12, .12, W)[None, :], mat)


def strands(c, n, longest, tone, mat=0, seed=0, tip=None, tipmat=0, wide=1):
    rng = np.random.default_rng(seed)
    for _ in range(n):
        x, L = int(rng.integers(0, W)), int(rng.integers(3, longest))
        c.put(c.rect(x, 17, wide, L), tone + rng.uniform(-.15, .1), mat)
        if wide > 1:
            c.put(c.rect(x, 17 + L // 2, 1, L - L // 2), tone, mat)
            c.erase(c.rect(x + 1, 17 + L // 2, wide - 1, L))
        if tip is not None:
            c.put(c.rect(x, 17 + L - 1, 1, 2), tip, tipmat)


def iron(ramps, seed, rust=.0):
    c = Canvas(W, W, ramps, seed=seed, dither=.3)
    c.a[:] = True
    c.tone[:] = .42 + .08 * (c.noise(9, 9, 2, seed) - .5)
    for y in range(0, W, 16):
        for x in range(0, W, 32):
            ox = 16 if (y // 16) % 2 else 0
            m = c.rect((x + ox) % W, y, 31, 15)
            m &= c.yy < y + 15
            c.bevel(m, .24, .20)
            for dx in (3, 27):
                for dy in (3, 11):
                    c.put(c.rect((x + ox + dx) % W, y + dy, 2, 2), .92)
                    c.put(c.rect((x + ox + dx + 1) % W, y + dy + 1, 1, 1), .3)
            c.add(c.line([(x + ox + 9, y + 12), (x + ox + 14, y + 3)]) | c.line([(x + ox + 15, y + 12), (x + ox + 20, y + 3)]), .10)
    c.tone[(c.yy % 16) == 15] = .06
    return c


def crumble(ramps, seed):
    c = Canvas(W, W, ramps, seed=seed, dither=.3)
    c.a[:] = True
    n = c.noise(9, 9, 2, seed)
    c.tone[:] = .55 + .3 * (n - .5)
    rng = np.random.default_rng(seed)
    pts = rng.uniform(0, W, (46, 2))
    d = np.stack([np.hypot(np.minimum(np.abs(c.xx - x), W - np.abs(c.xx - x)), np.minimum(np.abs(c.yy - y), W - np.abs(c.yy - y))) for x, y in pts])
    s = np.sort(d, 0)
    c.tone += (np.argmin(d, 0) % 5 - 2) * .06
    c.tone[(s[1] - s[0]) < 1.25] = .0
    edge = (s[1] - s[0] >= 1.25) & (s[1] - s[0] < 2.4)
    c.tone[edge] += .10
    return c


def sheet(stone, rock, steel, crum, dress):
    return [stone, rock, steel, crum, dress]


def base(ramps, seed, dither=.38):
    c = Canvas(W, W, ramps, seed=seed, dither=dither)
    c.a[:] = True
    return c


def crypt():
    st = ramp("16152a", "24243f", "363759", "4c4f77", "686d96", "8d94b8", "b6bdd6")
    bn = ramp("3a3348", "857a80", "c9bda6", "f0e8d2")
    a = base([st, bn], 1)
    blocks(a, 16, 8, .52, .20, seed=1)
    skull(a, 23, 19, .7)
    skull(a, 55, 51, .7)
    r = base([ramp("15131f", "252233", "3a3549", "544d62", "736a7d", "968c9a"), bn], 2)
    strata(r, .46, 4, 13, .6)
    pebbles(r, 10, 5)
    bone(r, 14, 40, 8, .4, .6)
    bone(r, 44, 20, 7, 2.6, .6)
    skull(r, 34, 50, .6)
    d = Canvas(W, W, [ramp("20352c", "33563c", "4f7a4a", "7da35c", "b4cf80")], seed=3)
    fringe(d, 2.4, 3.2, .8, .25, seed=6, solid=1)
    strands(d, 7, 9, .35, seed=8)
    return a, r, iron([ramp("10131c", "202735", "354052", "526073", "7e8ea0", "b9c7d2")], 3), crumble([ramp("1c1322", "3d2f45", "5e4b64", "836e86", "a894a6")], 5), d


def forest():
    bn = ramp("2b2a24", "6d6a54", "b3ac88", "e6dfbc")
    a = base([ramp("0d1518", "1a282b", "2b3f40", "425a57", "5f7a71", "86a091", "b5c9b4"), ramp("1f3a24", "3c6636", "6b9a48")], 1)  # mossy old ruin
    blocks(a, 21, 9, .48, .22, seed=11)
    moss = a.noise(12, 9, 2, 31) > .60
    a.put(moss, .3 + .6 * a.noise(4, 4, 1, 32), 1)
    r = base([ramp("100d0c", "1f1815", "33271f", "4b392b", "68503a", "8a6d4d"), bn, ramp("2a1d12", "4e3620", "7a5836", "a98455")], 2)  # leaf-dark soil and roots
    strata(r, .42, 14, 8, .5)
    pebbles(r, 14, 15, .4, .7)
    for p in (((0, 14), (20, 24), (40, 12)), ((30, 44), (50, 34), (66, 46)), ((8, 60), (16, 40), (6, 26))):
        m = r.curve(*p, 3.4, 1.4)
        r.put(m, .5, 2)
        r.add(m & ~r.shift(m, 0, 1), .3)
        r.add(m & ~r.shift(m, 0, -1), -.3)
    skull(r, 48, 20, .6)
    d = Canvas(W, W, [ramp("12301f", "1f4d2b", "35723a", "5fa04b", "a4cf6c"), ramp("3c2a14", "6e5230", "a48352")], seed=3)
    fringe(d, 4, 5.5, .85, .15, seed=16, solid=2)
    strands(d, 15, 14, .35, 0, 18)
    strands(d, 5, 11, .5, 1, 19)
    return a, r, iron([ramp("0f1513", "1f2b28", "33443f", "50655c", "7d9384", "b7c9b2")], 13), crumble([ramp("15120d", "30291d", "4f4531", "726549", "9a8b68")], 15), d


def grotto():
    gl = ramp("0d4a58", "1f9a9a", "6ff0d8", "e8fff6")
    a = base([ramp("120f24", "211b3c", "352c58", "4e4377", "6d6098", "9486ba", "bfb3da")], 1)  # hexagonal basalt
    rng = np.random.default_rng(5)
    x = 0
    while x < W:
        w = 8
        m = a.rect(x, 0, w, W)
        a.put(m, .50 + rng.uniform(-.1, .1))
        a.add(m & (a.xx < x + 2), .16)
        a.add(m & (a.xx >= x + w - 2), -.18)
        for y in rng.integers(0, W, 3):
            a.add(a.rect(x, y, w, 1), -.25)
            a.add(a.rect(x, y + 1, w, 1), .16)
        x += w
    a.add(a.a, .10 * (a.noise(4, 6, 2, 3) - .5))
    r = base([ramp("0f0c1c", "1c1631", "2d2449", "433663", "5e4d80", "8270a0"), gl, ramp("4a1a5a", "9a3f9a", "f0a0e4")], 2)
    strata(r, .44, 24, 14, .8)
    pebbles(r, 8, 25)
    rng = np.random.default_rng(9)
    for _ in range(5):  # little crystal seams
        x, y = rng.uniform(6, 58), rng.uniform(8, 56)
        for k in range(3):
            m = r.poly([(x + k * 3 - 1, y + 3), (x + k * 3, y - 3 - k % 2 * 2), (x + k * 3 + 2, y + 3)])
            r.put(m, .5 + .2 * k, 1 if _ % 2 else 2)
    d = Canvas(W, W, [ramp("123c4c", "1c6670", "2f9a92", "68d6b8", "c6ffe4"), gl, ramp("4a1a5a", "9a3f9a", "f0a0e4")], seed=3)
    fringe(d, 1.6, 4.5, .85, .2, seed=26, blade=False, solid=1)
    for x in (6, 21, 37, 52):  # button mushrooms
        d.put(d.rect(x, 2, 1, 3), .9, 0)
        d.put(d.rect(x - 1, 1, 3, 1), .8, 2 if x % 2 else 1)
    strands(d, 12, 13, .3, 0, 28, tip=.9, tipmat=1)
    return a, r, iron([ramp("100f1e", "201f38", "353554", "545578", "8486a6", "c0c2d8")], 23), crumble([ramp("1a0f22", "39213f", "5b3a5c", "83597d", "b086a4")], 25), d


def foundry():
    hot = ramp("5a1606", "c24a0c", "ff9a2a", "ffe890")
    a = base([ramp("170b09", "2c1511", "48231a", "6a3625", "8e4d33", "b46d49", "d89a6e")], 1)
    blocks(a, 13, 7, .46, .26, seed=41)
    r = base([ramp("0e0909", "1c1312", "2e2120", "453332", "614b48", "836a63"), hot], 2)
    strata(r, .42, 34, 11, .9)
    n = r.noise(15, 13, 3, 36)
    vein = np.abs(n - .5) < .012
    r.put(vein, .45 + .5 * r.noise(12, 12, 1, 37), 1)
    pebbles(r, 7, 35)
    d = Canvas(W, W, [ramp("241614", "47302a", "6f5146", "a0806c"), hot], seed=3)
    fringe(d, 1.2, 2.6, .8, .3, seed=36, blade=False, solid=1)
    rng = np.random.default_rng(4)
    for _ in range(9):
        d.put(d.rect(int(rng.integers(0, W)), int(rng.integers(4, 6)), 1, 1), rng.uniform(.5, .9), 1)
    strands(d, 8, 7, .45, 0, 38)
    return a, r, iron([ramp("130e0e", "261d1c", "3f3330", "61514b", "94817a", "cdbdb0")], 33), crumble([ramp("1f0b06", "432016", "6b3a29", "965a40", "c08664")], 35), d


def frost():
    ice = ramp("173a66", "2f6a9c", "5ca4cc", "a4dcf0", "f0feff")
    a = base([ramp("101a34", "1c2d52", "2f4a78", "4a6d9c", "6f95bd", "9dc0da", "d2e8f4"), ice], 1)
    blocks(a, 18, 10, .46, .18, seed=51)
    fr = a.noise(10, 10, 2, 52) > .66
    a.put(fr, .5 + .4 * a.noise(4, 4, 1, 53), 1)
    r = base([ramp("0f1c3c", "1a3260", "2c5288", "4a7cae", "78abce", "b0d8ea", "e6f8ff")], 2)  # blue ice, faceted
    rng = np.random.default_rng(12)
    pts = rng.uniform(0, W, (20, 2))
    dd = np.stack([np.hypot(np.minimum(np.abs(r.xx - x), W - np.abs(r.xx - x)), 1.4 * np.minimum(np.abs(r.yy - y), W - np.abs(r.yy - y))) for x, y in pts])
    idx, s = np.argmin(dd, 0), np.sort(dd, 0)
    r.tone[:] = .30 + rng.uniform(0, .30, 20)[idx] + .10 * (r.noise(8, 8, 2, 3) - .5)
    r.tone[(s[1] - s[0]) < 1.0] += .20
    r.tone[((r.xx + r.yy * 2).astype(int) % 23 < 2) & (idx % 3 == 0)] += .14
    d = Canvas(W, W, [ramp("5c8cb8", "94c0dc", "cfe8f4", "ffffff"), ice], seed=3)
    fringe(d, 2.4, 6.5, 1.0, .3, seed=56, blade=False, solid=4)
    strands(d, 15, 13, .72, 1, 58, wide=2)
    return a, r, iron([ramp("0d1526", "1b2a44", "304566", "506a8c", "839fba", "cbdeea")], 43), crumble([ramp("172848", "315080", "5880ae", "8cb4d2", "c8e4f0")], 45), d


def hallow():
    bn = ramp("3a2c3c", "8c7676", "cfbd9e", "f4ead0")
    a = base([ramp("15101e", "261d34", "3d3050", "584a6c", "796a8b", "a092ad", "cbc0d0")], 1)
    blocks(a, 15, 8, .50, .24, seed=61)
    r = base([ramp("140b14", "271522", "3f2331", "5c3640", "7d4f50", "a27264"), bn, ramp("3a1f1c", "6a3f30", "a06c4c")], 2)
    strata(r, .44, 64, 9, .5)
    pebbles(r, 12, 65)
    bone(r, 10, 22, 9, .3)
    bone(r, 40, 44, 8, 2.2)
    bone(r, 52, 14, 6, 1.0)
    skull(r, 26, 36, .8)
    skull(r, 57, 56, .7)
    m = r.curve((0, 52), (18, 44), (34, 60), 2.6, 1.2)
    r.put(m, .6, 2)
    d = Canvas(W, W, [ramp("2a2440", "4a3a5a", "7a5a5c", "b88a54", "f0c668"), ramp("7a2c10", "d8701c", "ffc048")], seed=3)
    fringe(d, 4, 4.6, .9, .15, seed=66, solid=2)
    for x in (9, 30, 47):  # fallen leaves
        d.put(d.rect(x, 3, 2, 1) | d.rect(x + 1, 4, 1, 1), .7, 1)
    strands(d, 11, 9, .35, 0, 68)
    return a, r, iron([ramp("110d18", "221c2e", "382f48", "57496a", "887898", "c4b6cc")], 53), crumble([ramp("1c1018", "3e2834", "644654", "8c6a74", "b69498")], 55), d


PLACES = dict(crypt=crypt, forest=forest, grotto=grotto, foundry=foundry, frost=frost, hallow=hallow)
