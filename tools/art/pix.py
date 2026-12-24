"""A small pixel-art canvas: shapes are drawn as tones on colour ramps, then
quantised with ordered dithering, so everything shares one crisp look."""
import numpy as np
from PIL import Image, ImageDraw

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 + 1 / 32


def ramp(*hexes):
    return np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for h in hexes], float)


def mix(a, b, t):
    pa, pb = ramp(a)[0], ramp(b)[0]
    return "%02x%02x%02x" % tuple(int(round(x)) for x in pa + (pb - pa) * t)


class Canvas:
    def __init__(self, w, h, ramps, wrap=True, seed=1, dither=0.42):
        self.w, self.h, self.ramps, self.wrap, self.dither = w, h, ramps, wrap, dither
        self.tone = np.zeros((h, w))
        self.mat = np.zeros((h, w), int)
        self.a = np.zeros((h, w), bool)
        self.rng = np.random.default_rng(seed)
        self.marks = []   # things that light up on the beat
        self.yy, self.xx = np.mgrid[0:h, 0:w].astype(float)

    # ---- masks ----
    def _raster(self, draw):
        pad = self.w if self.wrap else 0
        im = Image.new("1", (self.w + 2 * pad, self.h))
        draw(ImageDraw.Draw(im), pad)
        m = np.array(im, bool)
        return (m[:, :pad] | m[:, pad:2 * pad] | m[:, 2 * pad:]) if pad else m

    def poly(self, pts):
        return self._raster(lambda d, o: d.polygon([(x + o, y) for x, y in pts], fill=1))

    def rect(self, x, y, w, h):
        return self._raster(lambda d, o: d.rectangle([x + o, y, x + o + w - 1, y + h - 1], fill=1))

    def ell(self, cx, cy, rx, ry):
        return self._raster(lambda d, o: d.ellipse([cx - rx + o, cy - ry, cx + rx + o, cy + ry], fill=1))

    def line(self, pts, w=1):
        return self._raster(lambda d, o: d.line([(x + o, y) for x, y in pts], fill=1, width=w))

    def curve(self, p0, p1, p2, w0, w1=None, n=24):
        """A tapering quadratic stroke: branches, roots, chains, horns."""
        w1 = w0 if w1 is None else w1
        m = np.zeros((self.h, self.w), bool)
        span = np.hypot(p1[0] - p0[0], p1[1] - p0[1]) + np.hypot(p2[0] - p1[0], p2[1] - p1[1])
        n = max(n, int(span / max(.8, min(w0, w1) * .3)))

        def go(d, o):
            for i in range(n + 1):
                t = i / n
                x = (1 - t) ** 2 * p0[0] + 2 * t * (1 - t) * p1[0] + t * t * p2[0] + o
                y = (1 - t) ** 2 * p0[1] + 2 * t * (1 - t) * p1[1] + t * t * p2[1]
                r = (w0 + (w1 - w0) * t) / 2
                if r < .6:
                    d.point([(round(x), round(y))], fill=1)
                else:
                    d.ellipse([x - r, y - r, x + r, y + r], fill=1)
        m |= self._raster(go)
        return m

    def arch(self, cx, top, half, bottom, pointed=True):
        """A gothic (or round) opening."""
        pts = [(cx - half, bottom)]
        rise = half * (1.5 if pointed else 1.0)
        for i in range(17):
            u = -1 + i / 8
            if pointed:
                y = top + rise - rise * np.sqrt(max(0, 1 - ((abs(u) + .55) / 1.55) ** 2)) / np.sqrt(1 - (.55 / 1.55) ** 2)
            else:
                y = top + rise - rise * np.sqrt(max(0, 1 - u * u))
            pts.append((cx + u * half, y))
        pts.append((cx + half, bottom))
        return self.poly(pts)

    # ---- fields ----
    def noise(self, sx, sy, octaves=3, seed=0):
        """Value noise that tiles horizontally."""
        rng = np.random.default_rng(seed * 101 + 7)
        out, amp, tot = np.zeros((self.h, self.w)), 1.0, 0.0
        for o in range(octaves):
            nx, ny = max(2, int(round(self.w / sx * 2 ** o))), max(2, int(round(self.h / sy * 2 ** o)) + 2)
            g = rng.random((ny, nx))
            fx, fy = self.xx / self.w * nx, self.yy / self.h * (ny - 2)
            x0, y0 = fx.astype(int), fy.astype(int)
            tx, ty = fx - x0, fy - y0
            tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
            x1 = (x0 + 1) % nx
            x0 %= nx
            v = (g[y0, x0] * (1 - tx) + g[y0, x1] * tx) * (1 - ty) + (g[y0 + 1, x0] * (1 - tx) + g[y0 + 1, x1] * tx) * ty
            out += v * amp
            tot += amp
            amp *= .5
        return out / tot

    def glow(self, cx, cy, r, squash=1.0):
        dx = np.abs(self.xx - cx)
        if self.wrap:
            dx = np.minimum(dx, self.w - dx)
        return np.clip(1 - np.hypot(dx, (self.yy - cy) / squash) / r, 0, 1)

    # ---- painting ----
    def put(self, m, tone, mat=0):
        t = np.broadcast_to(tone, self.tone.shape)
        self.tone[m] = t[m]
        self.mat[m] = mat
        self.a |= m
        return m

    def add(self, m, dt):
        d = np.broadcast_to(dt, self.tone.shape)
        self.tone[m] += d[m]

    def erase(self, m):
        self.a &= ~m

    def shift(self, m, dx, dy):
        out = np.roll(m, dx, 1)
        if not self.wrap and dx:
            out[:, :dx if dx > 0 else None] = False if dx > 0 else out[:, :None]
        out = np.roll(out, dy, 0)
        if dy > 0:
            out[:dy] = False
        elif dy < 0:
            out[dy:] = False
        return out

    def bevel(self, m, hi=.2, lo=.2, w=1, light=(-1, -1)):
        """Light one side of a shape and shade the other."""
        lx, ly = light
        self.add(m & ~self.shift(m, -lx * w, 0), hi)
        self.add(m & ~self.shift(m, 0, -ly * w), hi)
        self.add(m & ~self.shift(m, lx * w, 0), -lo)
        self.add(m & ~self.shift(m, 0, ly * w), -lo)

    def round_shade(self, m, cx, r, k=.35, bias=-.3):
        """Cylinder shading for trunks and columns."""
        dx = self.xx - cx
        if self.wrap:
            dx = (dx + self.w / 2) % self.w - self.w / 2
        u = np.clip(dx / r, -1.2, 1.2)
        self.add(m, k * (1 - (u - bias) ** 2 * 1.6) - k * .5)

    def outline(self, color_mat, tone=0.0):
        """One dark pixel around everything drawn so far."""
        m = self.a
        o = (self.shift(m, 1, 0) | self.shift(m, -1, 0) | self.shift(m, 0, 1) | self.shift(m, 0, -1)) & ~m
        self.put(o, tone, color_mat)

    def rgb(self):
        out = np.zeros((self.h, self.w, 3))
        b = np.tile(BAYER, (self.h // 4 + 1, self.w // 4 + 1))[: self.h, : self.w]
        b = .5 + (b - .5) * self.dither
        for i, r in enumerate(self.ramps):
            m = self.mat == i
            idx = np.clip(np.floor(self.tone * (len(r) - 1) + b), 0, len(r) - 1).astype(int)
            out[m] = r[idx[m]]
        return out

    def image(self, opaque=False):
        rgba = np.dstack([self.rgb(), np.where(self.a | opaque, 255, 0)]).astype(np.uint8)
        rgba[rgba[..., 3] == 0] = 0
        return Image.fromarray(rgba, "RGBA")
