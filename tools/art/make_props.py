#!/usr/bin/env python3
"""Bake props, doors, hatches and traps into one sheet, plus the GDScript table
(scripts/art/prop_sheet.gd) that says where each one is and what light it gives."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
from pix import Canvas, ramp

ROOT = Path(__file__).resolve().parents[2]
INK = ramp("0d0a12")
BONE = ramp("4a4038", "8c8068", "c9bd9c", "f2ead0")
FIRE = ramp("8a2a08", "f0801c", "ffd060", "fffbe0")
MINT = ramp("0f4a3c", "2f9c7a", "7ff0c1", "f0fff8")
WOOD = ramp("1e130e", "3a251a", "5c3d28", "86603e", "b48a5c")
IRON = ramp("14161e", "2a2e3a", "474e5e", "707a8c", "a8b2c0")
STONES = dict(crypt=ramp("1c1b32", "33345a", "525580", "787da8", "a8aed0"), forest=ramp("14201f", "2a3f3c", "46605a", "6c8a7c", "a0b8a4"),
              grotto=ramp("1a1430", "33284f", "524275", "7a679c", "ab9ac8"), foundry=ramp("24120d", "4a271b", "74402b", "a26244", "d0926a"),
              frost=ramp("15264a", "2b4a7a", "4e7cac", "86b4d4", "d4eef8"), hallow=ramp("1c1426", "382a46", "5a4868", "84708e", "b8a6bc"))
PROPS = {}
ORDER = []


def prop(name, w, h, ramps, draw, light=None, hang=False, outline=True, place=None):
    c = Canvas(w, h, ramps + [INK], wrap=False, seed=len(ORDER) + 1, dither=.3)
    draw(c)
    if outline:
        c.outline(len(ramps))
    PROPS[name] = dict(img=c.image(), light=light, hang=hang)
    ORDER.append(name)


# ---- crypt ----
def candelabra(c):
    c.put(c.rect(12, 14, 2, 22), .6)
    c.put(c.rect(8, 35, 10, 2) | c.rect(10, 33, 6, 2), .7)
    c.put(c.curve((4, 12), (5, 20), (13, 20), 2) | c.curve((21, 12), (20, 20), (12, 20), 2), .6)
    for x in (3, 12, 20):
        y = 6 if x == 12 else 8
        c.put(c.rect(x, y, 2, 6), .9, 1)
        c.put(c.rect(x, y - 2, 1, 2), .8, 2)
        c.put(c.rect(x, y - 3, 1, 1), .5, 2)


def urn(c):
    m = c.ell(8, 12, 6, 6) | c.rect(5, 4, 7, 3) | c.rect(4, 3, 9, 2) | c.rect(5, 17, 7, 3)
    c.put(m, .55)
    c.round_shade(m, 8, 7, .6)
    c.put(c.rect(3, 11, 11, 1), .2)


def skullpile(c):
    for x, y in ((5, 17), (12, 18), (19, 17), (26, 18), (8, 12), (16, 12), (23, 12), (13, 7)):
        c.put(c.ell(x, y, 3.6, 3.2) | c.rect(x - 2, y + 2, 5, 3), .62 + .2 * c.rng.random(), 0)
        c.add(c.ell(x - 1, y - 1, 2, 2), .15)
        c.put(c.rect(x - 2, y, 2, 2) | c.rect(x + 1, y, 2, 2) | c.rect(x, y + 3, 1, 1), .0, 1)


def sarcophagus(c):
    b = c.rect(3, 14, 42, 16)
    c.put(b, .45)
    c.bevel(b, .2, .2, 2)
    lid = c.poly([(1, 13), (6, 7), (42, 7), (47, 13), (47, 15), (1, 15)])
    c.put(lid, .62)
    c.bevel(lid, .2, .15)
    for x in range(9, 42, 8):
        c.put(c.rect(x, 18, 4, 8), .22)
    c.put(c.ell(12, 6, 4, 3), .8)
    c.put(c.rect(16, 5, 20, 3), .7)


def headstone(w, h, cross=False, crooked=0, mat=0):
    def go(c):
        x = c.w // 2
        if cross:
            m = c.poly([(x - 2 + crooked, 2), (x + 2 + crooked, 2), (x + 2, h + 2), (x - 2, h + 2)]) | c.rect(x - 6 + crooked, 8, 13, 4)
        else:
            m = c.rect(x - w // 2, 8, w, h) | c.ell(x - .5, 8, w / 2 - .5, 6)
            c.put(c.rect(x - w // 2 - 2, h + 2, w + 4, 4), .5)
        c.put(m, .55)
        c.bevel(m, .22, .22)
        if not cross:
            for k, L in ((9, w - 6), (12, w - 8), (15, w - 6)):
                c.put(c.rect(x - L // 2, k, L, 1), .2)
    return go


# ---- forest ----
def lantern_post(c):
    c.put(c.curve((6, 44), (5, 24), (8, 6), 3, 2), .55)
    c.put(c.curve((7, 8), (12, 3), (18, 8), 2, 1), .55)
    c.put(c.rect(17, 9, 1, 3), .5)
    c.put(c.rect(14, 12, 7, 9), .25)
    c.put(c.rect(15, 13, 5, 7), .8, 1)
    c.put(c.rect(16, 14, 3, 5), 1, 1)
    c.put(c.rect(13, 11, 9, 1) | c.rect(13, 21, 9, 1), .6)


def stump(c):
    m = c.poly([(6, 8), (22, 8), (24, 20), (29, 25), (0, 25), (4, 20)])
    c.put(m, .42)
    c.round_shade(m, 14, 12, .5)
    c.put(c.ell(14, 8, 8, 3), .8)
    c.put(c.ell(14, 8, 5, 2) & ~c.ell(14, 8, 4, 1), .5)
    c.put(c.rect(20, 4, 2, 5), .9, 1)
    c.put(c.ell(21, 4, 3, 2), .7, 1)


def reeds(c):
    for i in range(11):
        x = 3 + i * 2.2
        L = c.rng.uniform(12, 28)
        c.put(c.curve((x, 32), (x, 32 - L * .6), (x + c.rng.uniform(-5, 5), 32 - L), 1.6, 1), .3 + .5 * c.rng.random())
    for x, y in ((7, 6), (15, 3), (21, 8)):
        c.put(c.rect(x, y, 2, 7), .6, 1)


def root_arch(c):
    c.put(c.curve((3, 30), (8, 2), (26, 6), 6, 5) | c.curve((26, 6), (42, 8), (45, 30), 5, 4) | c.curve((20, 6), (22, 18), (16, 30), 3, 2), .45)
    c.add(c.a & ~c.shift(c.a, 0, 1), .3)
    c.add(c.a & ~c.shift(c.a, 0, -1), -.2)
    c.put(c.a & (c.noise(5, 5, 1, 3) > .7), .6, 1)


# ---- grotto ----
def cap(r, h, mat):
    def go(c):
        x = c.w // 2
        top = c.h - 1 - h
        st = c.curve((x, c.h), (x - 1, top + h / 2), (x, top), max(2, r * .5), max(2, r * .32))
        c.put(st, .6, 0)
        c.round_shade(st, x, r * .4, .4)
        m = c.ell(x, top, r, r * .72) & (c.yy <= top + .5)
        c.put(c.rect(x - r + 1, top + 1, 2 * r - 1, 2), .8, 3 - mat if mat == 1 else 1)
        c.put(m, .55 + .35 * (top - c.yy) / (r * .72), mat)
        c.add(m & ~c.shift(m, 1, 1), .2)
        for k in range(3 + r // 3):
            c.put(c.ell(x + c.rng.uniform(-.6, .6) * r, top - c.rng.uniform(.2, .55) * r, 1.2, .9) & m, 1.0, mat)
    return go


def crystal(c):
    for x, b, w, h, lean in ((8, 26, 4, 18, -4), (15, 27, 5, 25, 1), (22, 26, 4, 15, 5)):
        m = c.poly([(x - w, b), (x - w + lean, b - h + 5), (x + lean, b - h), (x + w + lean, b - h + 5), (x + w, b)])
        c.put(m, .45)
        c.add(m & (c.xx < x + lean * (b - c.yy) / h), .3)
        c.put(c.line([(x + lean, b - h), (x, b)]) & m, 1.0)


def stalagmite(c):
    for x, w, h in ((7, 6, 18), (16, 8, 30), (25, 5, 13)):
        m = c.poly([(x - w, 33), (x - 1, 33 - h), (x + 1, 33 - h), (x + w, 33)])
        c.put(m, .5)
        c.round_shade(m, x, w, .5)
        for y in range(33 - h + 4, 33, 5):
            c.add(c.rect(x - w, y, 2 * w, 1) & m, -.15)


# ---- foundry ----
def anvil(c):
    m = c.poly([(2, 5), (28, 5), (28, 9), (20, 11), (18, 15), (22, 20), (8, 20), (12, 15), (10, 11), (6, 10)])
    c.put(m, .5)
    c.bevel(m, .3, .2)
    c.put(c.rect(16, 2, 9, 3), .8, 1)


def barrel(c):
    m = c.rect(3, 3, 14, 20) | c.rect(2, 6, 16, 14)
    c.put(m, .5)
    c.round_shade(m, 10, 9, .6)
    for y in (6, 13, 19):
        c.put(c.rect(2, y, 16, 2), .55, 1)


def brazier(c):
    c.put(c.line([(10, 18), (5, 33)], 2) | c.line([(12, 18), (17, 33)], 2) | c.rect(10, 18, 2, 14), .45)
    m = c.poly([(2, 12), (20, 12), (16, 20), (6, 20)])
    c.put(m, .5)
    c.bevel(m, .25, .2)
    c.put(c.rect(4, 11, 15, 2), .7, 1)


def hook(c):
    for y in range(0, 34, 6):
        c.put(c.rect(7, y, 3, 4), .7)
        c.put(c.rect(8, y + 1, 1, 2), .1)
    c.put(c.curve((8, 34), (17, 44), (7, 47), 3) | c.curve((7, 47), (2, 46), (2, 41), 3, 1.5), .65)


def gauge(c):
    c.put(c.rect(9, 14, 5, 25), .45)
    c.round_shade(c.rect(9, 14, 5, 25), 11, 3, .6)
    c.put(c.rect(7, 22, 9, 3) | c.rect(7, 36, 9, 3), .65)
    c.put(c.ell(11, 9, 8, 8), .7)
    c.put(c.ell(11, 9, 6, 6), .95, 1)
    c.put(c.line([(11, 9), (14, 5)]), .0, 2)


# ---- frost ----
def pine(c):
    c.put(c.rect(14, 38, 4, 9), .5, 1)
    for i, (y, w) in enumerate(((2, 7), (11, 10), (21, 13))):
        m = c.poly([(16, y), (16 + w, y + 17), (16 + w * .4, y + 15), (16, y + 19), (16 - w * .4, y + 15), (16 - w, y + 17)])
        c.put(m, .45 - .02 * (c.xx - 16))
        c.put(m & ~c.shift(m, 0, 3), .95, 0)


def frozen_lantern(c):
    m = c.poly([(4, 34), (6, 12), (12, 4), (20, 9), (23, 34)])
    c.put(m, .55)
    c.add(m & (c.xx < 12), .2)
    c.put(c.rect(10, 17, 8, 11), .1)
    c.put(c.rect(11, 18, 6, 9), .8, 1)
    c.put(c.rect(12, 20, 4, 5), 1, 1)
    c.put(c.line([(7, 12), (13, 32)]) & m, 1.0)


def snowskull(c):
    for y, r in ((26, 9), (14, 7)):
        m = c.ell(12, y, r, r * .9)
        c.put(m, .85)
        c.add(m & (c.xx + c.yy > 12 + y + 3), -.25)
    c.put(c.rect(8, 12, 3, 3) | c.rect(14, 12, 3, 3) | c.rect(12, 16, 1, 2), .0, 1)
    c.put(c.rect(9, 19, 1, 1) | c.rect(11, 19, 1, 1) | c.rect(13, 19, 1, 1) | c.rect(15, 19, 1, 1), .0, 1)
    c.put(c.line([(19, 23), (26, 15)]) | c.line([(24, 17), (27, 19)]) | c.line([(5, 23), (0, 17)]), .5, 1)


def signpost(c):
    c.put(c.rect(10, 6, 3, 30), .5)
    m = c.poly([(2, 9), (19, 7), (24, 11), (19, 16), (2, 16)])
    c.put(m, .65)
    c.bevel(m, .2, .2)
    c.put(c.rect(6, 11, 9, 1) | c.rect(13, 10, 1, 3), .1)


# ---- hallow ----
def pumpkin(c):
    m = c.ell(9, 11, 7, 6)
    c.put(m, .55)
    c.round_shade(m, 9, 9, .5)
    for k in (-4, 0, 4):
        c.add(c.ell(9 + k, 11, 1, 6) & m, -.12)
    c.put(c.rect(9, 3, 2, 3), .4, 2)
    c.put(c.poly([(4, 9), (7, 9), (6, 7)]) | c.poly([(11, 9), (14, 9), (12, 7)]) | c.rect(5, 12, 9, 2), 1, 1)
    c.put(c.rect(7, 12, 1, 1) | c.rect(11, 13, 1, 1), .4)


def lamp_post(c):
    c.put(c.rect(8, 16, 3, 40), .45)
    c.put(c.rect(6, 52, 7, 4) | c.rect(7, 30, 5, 2), .6)
    c.put(c.poly([(4, 5), (15, 5), (13, 16), (6, 16)]), .2)
    c.put(c.poly([(6, 6), (13, 6), (12, 14), (7, 14)]), .85, 1)
    c.put(c.rect(8, 8, 3, 5), 1, 1)
    c.put(c.poly([(2, 5), (9, 0), (17, 5)]), .5)


def fence(c):
    for x in range(2, 47, 6):
        c.put(c.rect(x, 5, 2, 20), .5)
        c.put(c.poly([(x - 1, 5), (x + 1, 1), (x + 3, 5)]), .7)
    c.put(c.rect(0, 9, 48, 2) | c.rect(0, 19, 48, 2), .5)
    c.add(c.a & ~c.shift(c.a, 1, 1), .2)


def crow(c):
    c.put(c.ell(9, 7, 5, 3) | c.ell(14, 4, 2.5, 2.5) | c.poly([(1, 9), (6, 5), (7, 9)]), .35)
    c.add(c.ell(8, 6, 4, 2), .3)
    c.put(c.rect(16, 4, 3, 1), .8, 1)
    c.put(c.rect(14, 3, 1, 1), 1, 1)
    c.put(c.rect(9, 10, 1, 2) | c.rect(11, 10, 1, 2), .6, 1)


def bench(c):
    c.put(c.rect(2, 9, 28, 3) | c.rect(2, 3, 28, 2), .6)
    c.put(c.rect(4, 3, 2, 14) | c.rect(26, 3, 2, 14), .4)
    c.add(c.a & ~c.shift(c.a, 0, 1), .2)


def banner(c):
    c.put(c.rect(1, 1, 22, 2), .8, 1)
    m = c.poly([(3, 3), (21, 3), (21, 42), (16, 36), (12, 44), (8, 37), (3, 41)])
    c.put(m, .45 + .15 * np.sin(c.xx / 2.6))
    c.put((c.ell(12, 14, 4, 4) | c.rect(10, 17, 5, 3)) & m, .95, 2)
    c.put(c.rect(10, 13, 2, 2) | c.rect(13, 13, 2, 2), .1)


# ---- doors, hatch, trap ----
def exit_gate(c):
    x, b = 24, 55
    body = c.rect(6, 18, 37, 38)
    c.put(body, .42)
    c.add(body & (((c.yy % 7) == 6) | (((c.xx + ((c.yy // 7) % 2) * 6) % 12) == 11)), -.16)
    roof = c.poly([(2, 19), (24, 3), (47, 19)])
    c.put(roof, .55)
    c.bevel(roof, .2, .25, 2)
    for px in (7, 37):
        m = c.rect(px, 21, 6, 35)
        c.put(m, .62)
        c.round_shade(m, px + 3, 3.5, .5)
        c.put(c.rect(px - 1, 19, 8, 3) | c.rect(px - 1, 53, 8, 3), .8)
    c.put(c.arch(24.5, 24, 10, b + 1, False), .85)
    c.put(c.arch(24.5, 26, 8, b + 1, False), .06, 1)
    # A grinning keystone.
    c.put(c.ell(24, 14, 4, 3.4) | c.rect(22, 16, 5, 3), .8, 2)
    c.put(c.rect(22, 13, 2, 2) | c.rect(25, 13, 2, 2), .0, 2)
    c.put(c.rect(22, 18, 1, 1) | c.rect(24, 18, 1, 1) | c.rect(26, 18, 1, 1), .0, 2)


def hatch(c):
    m = c.poly([(3, 6), (9, 1), (35, 1), (41, 6), (41, 20), (3, 20)])
    c.put(m, .45)
    c.bevel(m, .25, .2, 2)
    c.put(c.rect(9, 8, 26, 13), .02)
    c.put(c.rect(3, 6, 39, 2), .75)
    c.put(c.ell(22, 4, 4, 3) | c.rect(20, 6, 5, 2), .85, 1)
    c.put(c.rect(20, 3, 2, 2) | c.rect(23, 3, 2, 2), .0, 1)
    for x in (5, 38):
        c.put(c.rect(x, 11, 2, 2) | c.rect(x, 16, 2, 2), .9)


def jaw(open_):
    def go(c):
        x = 13
        c.put(c.rect(2, 13, 23, 4), .4)
        c.add(c.rect(2, 13, 23, 1), .3)
        for s in (-1, 1):
            if open_:
                m = c.curve((x + s * 9, 14), (x + s * 13, 10), (x + s * 11, 5), 3, 2)
                teeth = [(x + s * 10, 11), (x + s * 9, 8), (x + s * 9, 5)]
            else:
                m = c.curve((x + s * 9, 14), (x + s * 9, 4), (x + s * 1, 3), 3, 2)
                teeth = [(x + s * 6, 9), (x + s * 4, 7), (x + s * 2, 6)]
            c.put(m, .7)
            for tx, ty in teeth:
                c.put(c.rect(round(tx), round(ty), 1, 3), 1.0, 1)
        c.put(c.rect(x - 2, 12, 5, 1), .9, 2)
    return go


S = STONES
prop("candelabra", 27, 38, [IRON, BONE, FIRE], candelabra, light=(0, -30, 58, "ffb050"))
prop("urn", 18, 21, [S["crypt"]], urn)
prop("skullpile", 33, 23, [BONE, INK], skullpile)
prop("sarcophagus", 49, 31, [S["crypt"]], sarcophagus)
prop("banner", 25, 46, [ramp("2c0e22", "5a1c3c", "8c3058", "b85078"), IRON, BONE], banner, hang=True)
prop("lantern_post", 24, 45, [WOOD, FIRE], lantern_post, light=(5, -29, 72, "ffc060"))
prop("stump", 31, 27, [WOOD, ramp("7a2418", "c84a30", "f09a70")], stump)
prop("reeds", 30, 33, [ramp("16331f", "2c5a30", "5a8a40", "9cbc5c"), WOOD], reeds)
prop("root_arch", 50, 32, [ramp("1a120c", "38271a", "5c4430", "886a48"), ramp("1f4a26", "3f7a38", "7ab050")], root_arch)
prop("headstone_moss", 19, 24, [S["forest"]], headstone(13, 15))
CAPR = [ramp("3a3450", "6c6088", "a89cc4"), ramp("0f5a68", "28b0a8", "80f4dc", "f0fffa"), ramp("5a1c6c", "a83ca8", "f08ce0", "ffe0fa"), ramp("1f9a9a", "6ff0d8")]
prop("glowcap_big", 35, 42, CAPR, cap(15, 28, 1), light=(0, -30, 66, "4fe8d0"))
prop("glowcap_pink", 27, 30, CAPR, cap(11, 18, 2), light=(0, -20, 48, "e070e0"))
prop("glowcap_small", 17, 17, CAPR, cap(6, 10, 1), light=(0, -11, 26, "4fe8d0"))
prop("crystal", 31, 29, [ramp("2a2470", "5a50c8", "9c98ff", "e8e8ff")], crystal, light=(0, -14, 44, "8880ff"))
prop("stalagmite", 33, 34, [S["grotto"]], stalagmite)
prop("anvil", 31, 21, [IRON, FIRE], anvil)
prop("barrel", 20, 24, [WOOD, IRON], barrel)
prop("brazier", 23, 34, [IRON, FIRE], brazier, light=(0, -24, 74, "ff8830"))
prop("hook", 19, 50, [IRON], hook, hang=True)
prop("gauge", 23, 40, [ramp("3a1c10", "7a4424", "b87838", "f0b860"), ramp("a89878", "f4ecd0"), INK], gauge)
prop("pine", 32, 48, [ramp("0c2438", "1c4a5c", "3c7c84", "a8dce0", "f4feff"), WOOD], pine)
prop("frozen_lantern", 28, 35, [ramp("2a5a90", "5a9cc8", "a4dcf0", "f4feff"), FIRE], frozen_lantern, light=(0, -13, 64, "ffc878"))
prop("snowskull", 29, 36, [ramp("4a78a8", "98c4e0", "dff2fa", "ffffff"), ramp("1c1420", "6a4a30")], snowskull)
prop("signpost", 27, 37, [WOOD], signpost)
prop("ice_crystal", 31, 29, [ramp("2468a8", "58b0e0", "b0ecff", "ffffff")], crystal, light=(0, -14, 40, "70c8ff"))
prop("headstone", 19, 26, [S["hallow"]], headstone(13, 17))
prop("cross", 17, 27, [S["hallow"]], headstone(0, 23, True, 2))
prop("pumpkin", 19, 19, [ramp("6a2408", "b84c10", "f0881c", "ffc050"), FIRE, ramp("2c4a1c", "5c8a30")], pumpkin, light=(0, -8, 40, "ffa030"))
prop("lamp_post", 19, 57, [IRON, FIRE], lamp_post, light=(0, -46, 84, "ffd070"))
prop("fence", 48, 26, [IRON], fence)
prop("crow", 20, 13, [ramp("0c0a18", "1e1a34", "3c3860", "6a68a0"), ramp("8a5a20", "f0b040")], crow)
prop("bench", 32, 18, [WOOD], bench)
for place in STONES:
    prop(f"exit_{place}", 49, 57, [STONES[place], MINT, BONE], exit_gate)
    prop(f"hatch_{place}", 45, 22, [STONES[place], BONE], hatch)
prop("trap_open", 27, 18, [IRON, BONE, FIRE], jaw(True))
prop("trap_shut", 27, 18, [IRON, BONE, FIRE], jaw(False))

# ---- pack ----
W = 512
x = y = rowh = 0
rects = {}
for n in sorted(ORDER, key=lambda n: -PROPS[n]["img"].height):
    im = PROPS[n]["img"]
    if x + im.width + 1 > W:
        x, y, rowh = 0, y + rowh + 1, 0
    rects[n] = (x, y, im.width, im.height)
    x += im.width + 1
    rowh = max(rowh, im.height)
sheet = Image.new("RGBA", (W, y + rowh))
for n, (px, py, w, h) in rects.items():
    sheet.paste(PROPS[n]["img"], (px, py))
sheet.save(ROOT / "assets/art/props.png")
out = ["class_name PropSheet", "extends RefCounted", "", "# Generated by tools/art/make_props.py. Do not edit by hand.",
       "# rect: where it sits in props.png; light: [dx, dy from its foot, radius, colour]; hang: drawn down from its anchor.", "",
       'const TEXTURE := preload("res://assets/art/props.png")', "", "const PROPS := {"]
for n in ORDER:
    r, p = rects[n], PROPS[n]
    bits = [f'"rect": Rect2({r[0]}, {r[1]}, {r[2]}, {r[3]})']
    if p["light"]:
        dx, dy, rad, col = p["light"]
        bits.append(f'"light": [{dx}, {dy}, {rad}, Color("{col}")]')
    if p["hang"]:
        bits.append('"hang": true')
    out.append(f'\t"{n}": {{{", ".join(bits)}}},')
out += ["}", ""]
(ROOT / "scripts/art/prop_sheet.gd").write_text("\n".join(out))
print(sheet.size, len(ORDER), "props")
