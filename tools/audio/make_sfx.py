#!/usr/bin/env python3
"""Synthesise every sound effect and ambience bed.

Struck things (bone, stone, iron) are modal: a click of noise exciting a few
decaying partials. Voices are a tiny formant synth. Several events get
variants so a busy crowd never machine-guns one sample.

    python3 tools/audio/make_sfx.py            # everything
    python3 tools/audio/make_sfx.py blast pick # just these
"""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

ROOT = Path(__file__).resolve().parents[2]
SFX = ROOT / "assets/audio/sfx"
AMB = ROOT / "assets/audio/ambience"
SR = 44100
rng = np.random.default_rng(7)


def T(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return rng.normal(size=int(sec * SR))


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def lp(x, f, order=2):
    return sosfilt(butter(order, f, fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return sosfilt(butter(order, f, "high", fs=SR, output="sos"), x)


def dec(sec, tau, attack=0.001):
    t = T(sec)
    return np.exp(-t / tau) * np.minimum(1, t / attack)


def sweep(sec, f0, f1, curve=1.0):
    t = T(sec)
    f = f0 + (f1 - f0) * (t / sec) ** curve
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def modal(sec, f, partials, click=0.25, tone=5000):
    """partials: (ratio, gain, tau)"""
    t = T(sec)
    out = np.zeros_like(t)
    for ratio, g, tau in partials:
        out += g * np.sin(2 * np.pi * f * ratio * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    c = lp(noise(sec), tone) * np.exp(-t / 0.003)
    return (out + click * c) * np.minimum(1, t / 0.0006)


BONE = [(1, 1, .040), (2.71, .55, .022), (5.15, .3, .012), (8.4, .15, .007)]
STONE = [(1, 1, .035), (1.58, .7, .028), (2.9, .4, .014), (4.3, .2, .008)]
IRON = [(1, .8, .30), (1.52, .6, .22), (2.41, .55, .17), (3.63, .4, .11), (5.1, .25, .06)]
BELL = [(.5, .3, .9), (1, 1, .8), (1.19, .5, .6), (2.0, .5, .45), (2.74, .3, .3), (4.1, .18, .18)]


def place(total, *items):
    out = np.zeros(int(total * SR))
    for at, x, g in items:
        i = int(at * SR)
        n = min(len(x), len(out) - i)
        if n > 0:
            out[i:i + n] += x[:n] * g
    return out


def verb(x, sec=0.7, mix=0.2, damp=3500, pad=0.4):
    x = np.concatenate([x, np.zeros(int(pad * SR))])
    n = int(sec * SR)
    ir = lp(rng.normal(size=n) * np.exp(-6 * np.arange(n) / n), damp)
    ir /= np.sqrt((ir ** 2).sum())
    return x + mix * fftconvolve(x, ir)[: len(x)]


def grit(sec, density, lo, hi, tau=.006):
    """Scattered little debris ticks."""
    out = np.zeros(int(sec * SR))
    for _ in range(int(density * sec)):
        at = rng.uniform(0, sec * .92)
        tick = modal(.05, rng.uniform(lo, hi), [(1, 1, tau), (2.3, .5, tau * .6)], .4)
        i = int(at * SR)
        n = min(len(tick), len(out) - i)
        out[i:i + n] += tick[:n] * rng.uniform(.2, 1) * (1 - at / sec)
    return out


# ---- voices ----
VOWELS = {"a": (850, 1250, 2700), "o": (480, 900, 2500), "u": (350, 750, 2400), "i": (320, 2300, 3000),
          "e": (530, 1900, 2600), "uh": (650, 1150, 2500)}


def voice(segments, breath=.05, gravel=.12):
    """segments: (seconds, f0 start, f0 end, vowel start, vowel end, gain)"""
    parts = []
    for sec, f0, f1, v0, v1, g in segments:
        n = int(sec * SR)
        if v0 is None:
            parts.append(np.zeros(n))
            continue
        u = np.linspace(0, 1, n)
        f = f0 + (f1 - f0) * u + 5 * np.sin(2 * np.pi * 27 * u * sec)
        ph = np.cumsum(f) / SR
        src = 2 * (ph % 1) - 1
        src = np.sign(src) * np.abs(src) ** 1.6
        src *= 1 + gravel * np.sin(2 * np.pi * 63 * u * sec)
        src = src + breath * rng.normal(size=n)
        out = np.zeros(n)
        for k, amp in enumerate((1, .7, .28)):
            a, b = VOWELS[v0][k] * 1.25, VOWELS[v1][k] * 1.25  # small heads: raised formants
            x0, x1 = bp(src, a * .88, a * 1.12, 1), bp(src, b * .88, b * 1.12, 1)
            out += amp * (x0 * (1 - u) + x1 * u)
        env = np.minimum(1, u * sec / .012) * np.minimum(1, (1 - u) * sec / .035)
        parts.append(out * env * g)
    return np.concatenate(parts)


# ---- effects ----
def bone_step(k):
    return modal(.09, [900, 1040, 820, 1160][k], BONE, .2) * .7


def job_select():
    return place(.16, (0, modal(.12, 1320, BONE, .15), .7), (.045, modal(.11, 1760, BONE, .1), .8))


def ui_hover():
    return modal(.05, 1900, [(1, 1, .010)], .1)


def ui_click():
    return place(.18, (0, modal(.1, 880, BONE, .3), 1), (.03, modal(.1, 660, BONE, .2), .6))


def denied():
    return place(.24, (0, modal(.14, 230, STONE, .3), 1), (.085, modal(.14, 190, STONE, .3), .9))


def yes_boss(k):
    seg = [[(.07, 330, 420, "u", "a", 1), (.06, 430, 390, "a", "uh", .8)],
           [(.05, 400, 470, "i", "e", 1), (.08, 470, 350, "e", "o", .9)],
           [(.11, 300, 460, "o", "i", 1)],
           [(.05, 380, 380, "uh", "a", 1), (.025, 0, 0, None, None, 0), (.075, 470, 420, "a", "o", 1)]][k]
    v = voice(seg)
    return verb(place(len(v) / SR + .1, (0, v, 1), (.0, modal(.08, 1100, BONE, .2), .25)), .3, .12, pad=.12)


def uh_oh():
    return verb(voice([(.12, 470, 455, "uh", "uh", 1), (.07, 0, 0, None, None, 0), (.26, 400, 300, "o", "u", 1)]), .4, .15, pad=.2)


def brick(k):
    f = [520, 585, 560][k]
    return place(.16, (0, modal(.14, f, BONE, .3), 1), (.028, modal(.1, f * 1.5, BONE, .1), .45))


def brick_last():
    return place(.2, (0, modal(.16, 780, BONE, .3), 1), (.035, modal(.14, 1170, BONE, .1), .7))


def shrug():
    return verb(voice([(.10, 330, 300, "uh", "uh", .8), (.05, 0, 0, None, None, 0), (.16, 300, 420, "u", "uh", .9)]), .3, .1, pad=.12)


def scrape(k):
    s = .17
    x = bp(noise(s), 700 + 180 * k, 3200 + 300 * k) * dec(s, .045, .012)
    return place(.26, (0, x, .5), (.01, modal(.12, 170 + 22 * k, STONE, .4), .8), (.05, grit(.2, 55, 900, 2600), .4))


def pick(k):
    f = [1500, 1660, 1390][k]
    return place(.3, (0, modal(.1, f, [(1, 1, .03), (1.61, .6, .02), (2.8, .4, .012)], .5), .55),
                 (.004, modal(.16, 185 + 25 * k, STONE, .6), 1), (.04, grit(.24, 60, 800, 2400), .45))


def break_through():
    return place(.55, (0, modal(.2, 120, STONE, .7), 1), (.02, lp(noise(.3), 1400) * dec(.3, .07), .5), (.05, grit(.48, 80, 500, 1900), .7))


def iron_clang():
    return verb(place(.6, (0, modal(.6, 640, IRON, .5), .8), (.002, modal(.2, 1720, IRON, .3), .3)), .5, .2)


def blast():
    boom = sweep(.9, 120, 32, .35) * dec(.9, .22, .002)
    crack = lp(noise(.5), 6500) * dec(.5, .05, .0005)
    body = lp(noise(.9), 900) * dec(.9, .17)
    return verb(np.tanh(2.2 * place(1.2, (0, boom, 1), (0, crack, .75), (0, body, .9), (.12, grit(1.0, 85, 350, 2100), .55))), .9, .28, 2600)


def trap_snap():
    return verb(place(.45, (0, modal(.3, 410, IRON, .6), .7), (.004, modal(.12, 150, STONE, .8), 1), (.03, modal(.1, 900, BONE, .3), .7), (.07, modal(.1, 690, BONE, .3), .5)), .4, .15)


def uplight():
    out = place(.9, *[(i * .055, modal(.6, f, [(1, 1, .22), (2, .3, .1)], 0) * np.minimum(1, T(.6) / .02), .4) for i, f in enumerate((440, 587, 740, 880, 1175))])
    air = bp(noise(.9), 900, 4200) * np.sin(np.pi * T(.9) / .9) ** 2
    return verb(out + .06 * air, .9, .35, 5000)


def feather_chime():
    return verb(place(.6, *[(i * .06, modal(.5, f, [(1, 1, .16), (2.76, .3, .06)], .03), .5) for i, f in enumerate((1175, 1480, 1760, 2349))]), .7, .25, 6000)


def blocker_brace():
    v = voice([(.13, 250, 210, "a", "uh", 1)], gravel=.3)
    return place(.35, (0, modal(.2, 125, STONE, .6), 1), (.02, modal(.12, 620, BONE, .4), .6), (.03, v, .5))


def resume_march():
    return place(.24, (0, modal(.12, 660, BONE, .3), .8), (.06, modal(.12, 880, BONE, .2), .8), (.12, modal(.1, 990, BONE, .2), .7))


def bone_splash():
    items = [(0, modal(.2, 160, STONE, .8), .9)]
    for _ in range(13):
        at = rng.uniform(.0, .5) ** 1.3
        items.append((at, modal(.13, rng.uniform(560, 1500), BONE, .3), rng.uniform(.3, .8) * (1 - at)))
    return verb(place(.8, *items), .5, .15)


def styx_impact():
    plop = sweep(.22, 260, 70, .5) * dec(.22, .07, .004)
    wash = bp(noise(.7), 350, 2600) * dec(.7, .16, .01)
    items = [(0, plop, 1), (.015, wash, .42)]
    for i in range(7):
        s = rng.uniform(.03, .06)
        items.append((.16 + i * .07 + rng.uniform(0, .03), sweep(s, rng.uniform(300, 500), rng.uniform(700, 1100)) * dec(s, s / 2.4, .004), .3 * (1 - i / 9)))
    return verb(place(.9, *items), .7, .2, 2600)


def magma_hiss():
    hiss = hp(noise(1.0), 2600) * dec(1.0, .26, .02)
    glug = sweep(.3, 150, 55, .6) * dec(.3, .1, .005)
    return verb(place(1.1, (0, glug, 1), (.03, hiss, .4), (.05, grit(.8, 45, 1500, 4000, .003), .5)), .5, .12)


def death_yelp(k):
    return verb(voice([[(.09, 520, 640, "a", "a", 1), (.17, 640, 300, "a", "o", 1)],
                       [(.05, 600, 690, "i", "e", 1), (.20, 690, 330, "e", "uh", 1)],
                       [(.22, 480, 250, "o", "u", 1)],
                       [(.08, 700, 560, "e", "a", 1), (.03, 0, 0, None, None, 0), (.13, 540, 340, "a", "uh", .9)]][k], gravel=.2), .5, .2, pad=.25)


def exit_rescue():
    return verb(place(.8, (0, modal(.7, 784, BELL, .03), .45), (.075, modal(.7, 1175, BELL, .02), .4)), .8, .3, 5200)


def portal_whoosh():
    creak = sum(np.sin(2 * np.pi * np.cumsum(f + 14 * np.sin(2 * np.pi * 9 * T(.5))) / SR) * g for f, g in ((210, .5), (437, .3), (690, .2))) * np.sin(np.pi * T(.5) / .5)
    return verb(place(1.0, (0, creak, .35), (.42, modal(.3, 95, STONE, .9), 1), (.43, modal(.4, 330, IRON, .3), .3), (.45, grit(.4, 40, 600, 1500), .4)), .7, .25)


def crumble_warning():
    return place(.7, (0, modal(.25, 88, STONE, .5), .9), (.09, modal(.15, 240, STONE, .5), .5), (.1, grit(.58, 60, 600, 2200), .8))


def collapse():
    return verb(place(1.2, (0, lp(noise(1.0), 520) * dec(1.0, .28, .02), 1), (0, modal(.4, 62, STONE, .8), 1), (.02, grit(1.1, 110, 300, 1700), .9)), .7, .2, 2200)


def rewind():
    s = .5
    t = T(s)
    f = 300 + 900 * (t / s)
    w = np.sin(2 * np.pi * np.cumsum(f) / SR) * (.5 + .5 * np.sign(np.sin(2 * np.pi * (14 + 22 * t / s) * t)))
    return lp(w * .4 + bp(noise(s), 1200, 4000) * .12, 4500) * np.sin(np.pi * t / s) ** .7


def star(k):
    f = [1047, 1319, 1568][k]
    return verb(place(.7, (0, modal(.6, f, BELL, .1), .6), (.03, modal(.5, f * 2, [(1, 1, .12)], 0), .25)), .7, .25, 6000)


def new_tool():
    return verb(place(.7, *[(i * .07, modal(.4, f, BONE, .2) + .5 * modal(.4, f, [(1, 1, .15)], 0), .6) for i, f in enumerate((587, 740, 880, 1175))]), .6, .2, 5000)


VARIANTS = dict(bone_step=4, yes_boss=4, brick=3, scrape=3, pick=3, death_yelp=4, star=3)
SINGLES = [job_select, ui_hover, ui_click, denied, uh_oh, brick_last, shrug, break_through, iron_clang, blast, trap_snap, uplight,
           feather_chime, blocker_brace, resume_march, bone_splash, styx_impact, magma_hiss, exit_rescue, portal_whoosh,
           crumble_warning, collapse, rewind, new_tool]
# Peak level per sound: the crowd's constant noises sit well under the events.
PEAK = dict(bone_step=.3, ui_hover=.25, brick=.5, brick_last=.62, scrape=.5, pick=.55, blast=.95, death_yelp=.55, yes_boss=.5,
            shrug=.42, collapse=.8, exit_rescue=.55, uplight=.5, rewind=.5)


def save(name, x):
    x = np.asarray(x, float)
    # Trim dead air, then fade the last 10 ms so nothing clicks.
    loud = np.nonzero(np.abs(x) > np.abs(x).max() * .002)[0]
    x = x[: loud[-1] + 1]
    n = min(len(x), 441)
    x[-n:] *= np.linspace(1, 0, n)
    base = name.rstrip("0123456789").rstrip("_")
    x *= PEAK.get(base, .7) / np.abs(x).max()
    SFX.mkdir(parents=True, exist_ok=True)
    wavfile.write(SFX / f"{name}.wav", SR, (x * 32767).astype(np.int16))


# ---- ambience: 16 s stereo beds, crossfaded into loops ----
def bed(name, make, level):
    L, X = 16.0, 2.0
    chans = []
    for c in (0, 1):
        x = make(L + X, c)
        n, m = int(L * SR), int(X * SR)
        f = np.linspace(0, 1, m)
        head = x[:m] * np.sqrt(f) + x[n:n + m] * np.sqrt(1 - f)
        chans.append(np.concatenate([head, x[m:n]]))
    s = np.stack(chans, 1)
    s *= 10 ** (level / 20) / np.sqrt((s ** 2).mean())
    s = np.tanh(s)
    AMB.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wavfile.write(f"{td}/a.wav", SR, (s * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f"{td}/a.wav", "-c:a", "libvorbis", "-q:a", "1", str(AMB / f"{name}.ogg")], check=True)
    print("ambience", name)


def slow(sec, rate, lo=.3, hi=1.0):
    k = max(4, int(sec * rate))
    return np.interp(np.linspace(0, k - 1, int(sec * SR)), np.arange(k), rng.uniform(lo, hi, k))


def wind(sec, lo, hi, rate=.35):
    return bp(noise(sec), lo, hi, 1) * slow(sec, rate) ** 2


def drips(sec, per_sec, f0, f1, chan):
    out = np.zeros(int(sec * SR))
    for _ in range(int(per_sec * sec)):
        s = rng.uniform(.03, .07)
        f = rng.uniform(f0, f1)
        d = sweep(s, f, f * 1.5) * dec(s, s / 3, .002)
        at = int(rng.uniform(0, sec - .1) * SR)
        out[at:at + len(d)] += d * rng.uniform(.2, 1)
    n = int(1.4 * SR)
    ir = lp(rng.normal(size=n) * np.exp(-5 * np.arange(n) / n), 3000)
    ir /= np.sqrt((ir ** 2).sum())
    return out + .7 * fftconvolve(out, ir)[: len(out)]


def crickets(sec, f, rate, chan):
    t = T(sec)
    chirp = (np.sin(2 * np.pi * rate * t) > .2) * (.5 + .5 * np.sin(2 * np.pi * 38 * t))
    gate = slow(sec, .4, 0, 1) > .45
    return lp(np.sin(2 * np.pi * f * t) * chirp * lp(gate.astype(float), 6), 6500)


def amb_crypt(s, c):
    return lp(noise(s), 160) * 3 * slow(s, .3) + wind(s, 200, 500) * .5 + drips(s, .7, 700, 1500, c) * .25


def amb_forest(s, c):
    frogs = np.zeros(int(s * SR))
    for _ in range(5):
        at = int(rng.uniform(0, s - .6) * SR)
        for j in range(2):
            g = bp(np.sign(np.sin(2 * np.pi * rng.uniform(85, 110) * T(.13))), 300, 900) * np.sin(np.pi * T(.13) / .13)
            i = at + int(j * .2 * SR)
            frogs[i:i + len(g)] += g * .5
    return wind(s, 180, 900) * .9 + crickets(s, 3900 + 260 * c, 2.3 + .3 * c, c) * .035 + frogs * .10 + drips(s, .35, 400, 800, c) * .15


def amb_grotto(s, c):
    return lp(noise(s), 240) * 1.6 * slow(s, .25) + drips(s, 2.6, 800, 2600, c) * .3


def amb_foundry(s, c):
    t = T(s)
    clank = np.zeros(len(t))
    for _ in range(5):
        at = int(rng.uniform(0, s - 1) * SR)
        m = modal(.8, rng.uniform(300, 520), IRON, .4)
        clank[at:at + len(m)] += m * rng.uniform(.2, .6)
    return lp(noise(s), 130) * 5 * slow(s, .6, .6) + bp(noise(s), 250, 700, 1) * .5 * slow(s, 1.2) + lp(clank, 1500) * .3 + grit(s, 5, 1800, 4000, .002) * .10


def amb_frost(s, c):
    return wind(s, 350, 1100, .5) * 1.3 + bp(noise(s), 1500, 2100, 2) * slow(s, .5, 0, 1) ** 4 * .5


def amb_hallow(s, c):
    return wind(s, 200, 800, .35) + crickets(s, 4300 + 200 * c, 1.7, c) * .03


BEDS = dict(crypt=(amb_crypt, -33), forest=(amb_forest, -32), grotto=(amb_grotto, -33), foundry=(amb_foundry, -31), frost=(amb_frost, -30), hallow=(amb_hallow, -33))

if __name__ == "__main__":
    only = set(sys.argv[1:])
    for name, count in VARIANTS.items():
        if not only or name in only:
            for k in range(count):
                save(f"{name}_{k + 1}", globals()[name](k))
    for fn in SINGLES:
        if not only or fn.__name__ in only:
            save(fn.__name__, fn())
    for name, (fn, level) in BEDS.items():
        if not only or "ambience" in only or name in only:
            bed(name, fn, level)
    print("done")
