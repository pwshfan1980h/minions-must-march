#!/usr/bin/env python3
"""Arrange and render the songbook: one looping, beat-exact track per chamber.

Each track is 32 bars that build: beat and bass; then chords; then the hook;
a breakdown; and everything at once. Drums, basses and square leads are
synthesised here; the acoustic colours come from the FluidR3 GM soundfont (MIT).
Bar 1 beat 1 is sample 0 and the loop is a whole number of bars, because the
game locks footsteps, spawns and scenery to it.

    apt install fluidsynth fluid-soundfont-gm ; pip install mido numpy scipy
    python3 tools/audio/make_music.py          # everything
    python3 tools/audio/make_music.py 4 title  # just these
"""
import random
import re
import subprocess
import sys
import tempfile
from multiprocessing import Pool
from pathlib import Path

import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, lfilter, sosfilt

sys.path.insert(0, str(Path(__file__).parent))
from songbook import SONGS, TITLE

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/audio/music"
SF2 = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
SR = 44100
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
QUAL = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11), "dim": (0, 3, 6)}
MODES = {"aeolian": (0, 2, 3, 5, 7, 8, 10), "dorian": (0, 2, 3, 5, 7, 9, 10), "phrygian": (0, 1, 3, 5, 7, 8, 10), "lydian": (0, 2, 4, 6, 7, 9, 11),
         "ionian": (0, 2, 4, 5, 7, 9, 11), "harmonic": (0, 2, 3, 5, 7, 8, 11)}
# name: (GM program, gain, pan, reverb send)
GM = dict(pizz=(45, 1.0, -.2, .25), harpsi=(6, .62, .3, .22), celesta=(8, .85, .35, .4), xylo=(13, .75, .4, .25), marimba=(12, 1.0, -.3, .3), kalimba=(108, .9, .3, .35),
          harp=(46, .9, -.3, .4), musicbox=(10, .8, .3, .45), bell=(9, .5, .35, .5), tubular=(14, .6, .2, .5), vibes=(11, .85, .1, .45), bassoon=(70, .95, 0, .25),
          clarinet=(71, .85, .05, .28), ocarina=(79, .75, .1, .5), panflute=(75, .85, .05, .45), flute=(73, .9, .05, .45), trumpet=(59, .75, -.1, .3), accordion=(21, .55, -.25, .2),
          tuba=(58, 1.15, 0, .1), upright=(32, 1.3, 0, .08), strings=(48, .5, 0, .5), choir=(52, .5, 0, .6), organ=(19, .32, 0, .4), warm=(89, .5, 0, .4))
rng = np.random.default_rng(5)


def pc(s):
    return (NAMES[s[0]] + (1 if "#" in s[1:] else -1 if "b" in s[1:] else 0)) % 12


def chord(sym):
    m = re.fullmatch(r"([A-G][#b]?)(.*)", sym)
    return pc(m[1]), [(pc(m[1]) + q) % 12 for q in QUAL[m[2]]]


def bar_scale(key, mode, sym):
    """The key's scale, bent so that every chord tone belongs to it."""
    root, tones = chord(sym)
    scale = [(pc(key) + s) % 12 for s in MODES[mode]]
    for t in tones:
        if t not in scale:
            i = min(range(7), key=lambda k: min((scale[k] - t) % 12, (t - scale[k]) % 12) + (50 if scale[k] in tones else 0))
            scale[i] = t
    scale = sorted(set(scale), key=lambda p: (p - root) % 12)
    return root, scale


def pitch(key, mode, sym, step, centre):
    root, scale = bar_scale(key, mode, sym)
    n = len(scale)
    base = min((o * 12 + root for o in range(11)), key=lambda p: abs(p - centre))
    octave, k = divmod(step * n // 7 if n != 7 else step, n)
    return base + octave * 12 + (scale[k] - root) % 12


# ------------------------------------------------------------ drum voices --
def T(sec):
    return np.arange(int(sec * SR)) / SR


def filt(x, kind, f, order=2):
    return sosfilt(butter(order, f, kind, fs=SR, output="sos"), x)


def drum(v):
    n = lambda s: rng.normal(size=int(s * SR))
    if v == "k":
        t = T(.34)
        body = np.sin(2 * np.pi * np.cumsum(46 + 110 * np.exp(-t / .018)) / SR) * np.exp(-t / .115)
        return np.tanh(1.7 * body) * .95 + .10 * filt(n(.34), "low", 3500) * np.exp(-t / .004)
    if v == "s":   # a snare made of knuckles
        t = T(.26)
        bones = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) * g for f, d, g in ((196, .05, .5), (531, .028, .35), (1240, .016, .3)))
        return bones + .5 * filt(n(.26), "band", (1400, 7800)) * np.exp(-t / .055)
    if v == "c":
        t = T(.24)
        env = sum(np.exp(-np.maximum(0, t - d) / .008) * (t >= d) for d in (0, .011, .021)) * .5 + np.exp(-t / .06) * .5
        return .5 * filt(n(.24), "band", (900, 5200)) * env
    if v in "ho":
        d = .028 if v == "h" else .14
        t = T(d * 6)
        return .34 * filt(n(d * 6), "high", 7200) * np.exp(-t / d)
    if v in "tT":
        t = T(.36)
        f = 92 if v == "t" else 138
        return np.sin(2 * np.pi * np.cumsum(f * (1 + .6 * np.exp(-t / .03))) / SR) * np.exp(-t / .12) * .8 + .05 * filt(n(.36), "low", 1800) * np.exp(-t / .02)
    partial = lambda s, parts, click=.12: sum(g * np.sin(2 * np.pi * f * T(s)) * np.exp(-T(s) / d) for f, g, d in parts) + click * n(s) * np.exp(-T(s) / .002)
    if v == "b":
        return .55 * partial(.12, ((1180, 1, .022), (2960, .5, .012), (5400, .25, .006)))
    if v == "w":
        return .55 * partial(.14, ((760, 1, .030), (1530, .4, .014)))
    if v == "a":   # anvil
        return .38 * partial(.6, ((1330, 1, .16), (2210, .7, .12), (3480, .5, .08), (5120, .3, .04)))
    if v == "i":
        return .32 * partial(.3, ((3950, 1, .05), (6120, .5, .03)), .05)
    if v == "d":
        t = T(.09)
        return .55 * np.sin(2 * np.pi * np.cumsum(620 + 9000 * t) / SR) * np.exp(-t / .022)
    if v == "g":   # frog-guiro
        t = T(.17)
        teeth = (np.sin(2 * np.pi * 62 * t) > .2) * 1.0
        return .8 * filt(n(.17) * teeth, "band", (380, 1500)) * np.sin(np.pi * t / .17)
    raise KeyError(v)


DRUM_GAIN = dict(k=1.0, s=.62, c=.5, h=.42, o=.32, t=.6, T=.5, b=.46, w=.42, a=.42, i=.36, d=.44, g=.42)
DRUM_PAN = dict(k=0, s=0, c=.05, h=.25, o=-.25, t=-.3, T=.3, b=.35, w=-.35, a=.4, i=-.4, d=-.45, g=.3)
DRUM_REV = dict(k=.02, s=.16, c=.18, h=.05, o=.08, t=.15, T=.18, b=.2, w=.22, a=.35, i=.4, d=.45, g=.2)


# ------------------------------------------------------------ synth voices --
def osc(kind, f, sec):
    t = T(sec)
    ph = f * t
    if kind == "square":
        x = np.zeros_like(t)
        for h in range(1, 14, 2):
            if f * h < SR * .42:
                x += np.sin(2 * np.pi * h * ph) / h
        return x * .9
    x = np.zeros_like(t)
    for h in range(1, 26):
        if f * h < SR * .42:
            x += np.sin(2 * np.pi * h * ph) / h * (1 if kind != "tri" else (h % 2) / h)
    return x * .6


def synth_note(kind, midi, dur, vel):
    f = 440 * 2 ** ((midi - 69) / 12)
    sec = dur + .16
    t = T(sec)
    gate = np.minimum(1, t / .004) * np.where(t < dur, 1, np.exp(-(t - dur) / .035))
    if kind == "sub":
        x = np.sin(2 * np.pi * f * t) + .28 * np.sin(4 * np.pi * f * t) + .10 * np.sin(6 * np.pi * f * t)
        return np.tanh(1.3 * x) * gate * np.exp(-t / 1.4) * vel
    if kind == "pluck":
        x = osc("saw", f, sec) + .6 * np.sin(2 * np.pi * f * t)
        return filt(x, "low", min(1700, f * 9)) * gate * np.exp(-t / .28) * vel
    if kind == "saw":
        x = osc("saw", f, sec) * .8 + osc("saw", f * 1.006, sec) * .5 + .7 * np.sin(2 * np.pi * f * t)
        bright, dark = filt(x, "low", min(2400, f * 14)), filt(x, "low", min(620, f * 5))
        e = np.exp(-t / .10)
        return (bright * e + dark * (1 - e)) * gate * vel
    if kind == "acid":
        x = osc("saw", f, sec)
        fc = 300 + 2100 * np.exp(-t / .07)
        y = np.zeros_like(x)
        for a, b, w in ((300, 700, .5), (700, 1400, .3), (1400, 2600, .2)):
            y += filt(x, "low", b, 2) * np.clip((fc - a) / (b - a), 0, 1) * w
        return (y * 1.6 + .6 * np.sin(2 * np.pi * f * t)) * gate * vel
    if kind == "stab":
        x = osc("saw", f, sec) + osc("saw", f * 1.008, sec)
        return filt(x, "low", 2600) * gate * np.exp(-t / .12) * vel * .5
    if kind == "square":
        vib = 1 + .004 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - .14) / .1, 0, 1)
        ph = np.cumsum(f * vib) / SR
        x = sum(np.sin(2 * np.pi * h * ph) / h for h in range(1, 12, 2) if f * h < 16000)
        return filt(x, "low", 4200) * gate * (.55 + .45 * np.exp(-t / .16)) * vel * .55
    raise KeyError(kind)


SYNTH = dict(sub=(1.0, 0, .0), pluck=(.85, 0, .06), saw=(.62, 0, .04), acid=(.72, 0, .06), stab=(.42, -.2, .3), square=(.42, .06, .3))
SYNTH_CACHE = {}


# Every part is levelled by how loud it is while it plays, so a tuba and a
# music box sit in the same place whatever their samples are like.
TARGET = dict(drums=-12.5, bass=-15.5, lead=-15.5, comp=-20.0, double=-22.0, pad=-24.0, arp=-23.0)


def loudness(x):
    n = int(.05 * SR)
    w = np.sqrt((x[: len(x) // n * n].reshape(-1, n, 2) ** 2).mean((1, 2)))
    w = w[w > 1e-5]
    return 20 * np.log10(np.percentile(w, 90)) if len(w) else -60


class Track:
    def __init__(self, song, bars=32):
        self.s, self.bars = song, bars
        self.meter = song.get("meter", 4)
        self.spb = 60 / song["bpm"]
        self.beats = bars * self.meter
        self.total = int(round(self.beats * self.spb * SR))
        self.notes = {}   # voice -> [(beat, dur, midi, vel)]
        self.kicks = []
        self.dry = np.zeros((self.total, 2))
        self.wet = np.zeros((self.total, 2))
        self.drums = np.zeros((self.total, 2))

    def swing(self, beat):
        """Delays off-sixteenth or off-eighth steps for a lilt."""
        sw = self.s["swing"]
        return beat + (sw * .5 if abs((beat * 2) % 2 - 1) < .01 else sw * .5 if (beat * 4) % 2 == 1 else 0)

    def put(self, buf, at, x, gain, pan):
        """Adds a sound, wrapping its tail round the loop."""
        a = np.cos((pan + 1) * np.pi / 4) * 1.414, np.sin((pan + 1) * np.pi / 4) * 1.414
        i = int(round(at)) % self.total
        while len(x):
            n = min(len(x), self.total - i)
            buf[i:i + n, 0] += x[:n] * gain * a[0]
            buf[i:i + n, 1] += x[:n] * gain * a[1]
            x, i = x[n:], 0

    def add(self, voice, beat, dur, midi, vel):
        self.notes.setdefault(voice, []).append((self.swing(beat), dur, midi, vel))

    # -------------------------------------------------------- arrangement --
    def arrange(self):
        s, m = self.s, self.meter
        prog, prog_b = s["prog"].split(), s["prog_b"].split()
        for bar in range(self.bars):
            sec = bar // 4            # eight four-bar sections
            breakdown = sec == 4
            build = sec == 5
            full = sec >= 6
            sym = prog_b[bar % 4] if breakdown or build else prog[bar % 8]
            t0 = bar * m
            self.bar_drums(bar, t0, sec, breakdown, build, full)
            # Bass: in from the start, holds long notes in the breakdown.
            kind, line = s["bass"]
            if breakdown:
                self.add(("bass", kind), t0, m * .95, pitch(s["key"], s["mode"], sym, 0, 38), .75)
            else:
                for b, d, st in line:
                    if b < m:
                        self.add(("bass", kind), t0 + b, d * .9, pitch(s["key"], s["mode"], sym, st, 38), .95 if b == 0 else .8)
            # Chords join in section two.
            if sec >= 1 and not breakdown:
                kind, pat = s["comp"]
                for b, steps in pat:
                    for st in steps:
                        self.add(("comp", kind), t0 + b, .42, pitch(s["key"], s["mode"], sym, st, 60), .62 if not full else .7)
            if breakdown or build or full:
                root, tones = chord(sym)
                for k, p in enumerate(tones[:3]):
                    self.add(("pad", s["pad"]), t0, m * .98, min((o * 12 + p for o in range(11)), key=lambda q: abs(q - 60 - k * 4)), .5 if full else .62)
            # The hook: bars 9-16 plain, breakdown fragment, then doubled.
            cell = s["turn"] if bar % 8 == 7 else (s["hook"] if bar % 2 == 0 else s["answer"])
            if sec in (2, 3) or full:
                for b, d, st in cell:
                    if b < m:
                        p = pitch(s["key"], s["mode"], sym, st, s["centre"])
                        self.add(("lead", s["lead"]), t0 + b, d * .88, p, .88 if b % 1 == 0 else .76)
                        if full:
                            self.add(("double", s["double"]), t0 + b, d * .6, p + 12, .62)
                        elif sec == 3 and bar % 2 == 1:
                            self.add(("double", s["double"]), t0 + b, d * .6, p + 12, .45)
            if breakdown and bar % 2 == 0:
                for b, d, st in s["hook"][:4]:
                    if b < m:
                        self.add(("double", s["double"]), t0 + b, d, pitch(s["key"], s["mode"], sym, st, s["centre"]) + 12, .6)
            if build:  # a climbing arpeggio
                for k in range(m * 2 if bar % 4 < 2 else m * 4):
                    step = m / (m * 2 if bar % 4 < 2 else m * 4)
                    self.add(("arp", s["comp"][0]), t0 + k * step, step * .8, pitch(s["key"], s["mode"], sym, (0, 2, 4, 7)[k % 4] + (bar % 4) * 2, 64), .4 + .05 * (bar % 4))

    def bar_drums(self, bar, t0, sec, breakdown, build, full):
        g = self.s["groove"]
        steps = self.meter * 4
        kit = {0: "khbwid", 1: "kshbwidgtT"}.get(sec, "kschobwidgtTa")
        if breakdown:
            kit = "hbwid"
        last = bar % 8 == 7
        for v, line in g.items():
            if v not in kit and not (sec == 0 and bar >= 2 and v in "sa"):
                continue
            pat = line[(bar * steps) % len(line):][:steps] if len(line) > steps else line
            for i, ch in enumerate(pat[:steps]):
                if ch == "." or (last and v in "ksc" and i >= steps - 4 and not breakdown):
                    continue
                vel = {"X": 1.0, "x": .72, "-": .34}[ch] * (.7 if breakdown else 1)
                self.hit(v, t0 + i / 4, vel)
        if last and not breakdown:  # fill
            for i, (v, vel) in enumerate((("T", .7), ("s", .6), ("t", .8), ("s", .95))):
                self.hit(v, t0 + self.meter - 1 + i / 4, vel)
        if build:
            dens = 2 if bar % 4 < 2 else 4
            for i in range(self.meter * dens):
                self.hit("s", t0 + i / dens, .16 + .07 * (bar % 4) + .25 * i / (self.meter * dens) * (bar % 4 == 3))
        if full and bar % 4 == 0:
            crash = filt(rng.normal(size=int(1.6 * SR)), "high", 4200) * np.exp(-T(1.6) / .42)
            self.put(self.drums, t0 * self.spb * SR, crash, .11, .1)
            self.put(self.wet, t0 * self.spb * SR, crash, .03, .1)

    def hit(self, v, beat, vel):
        key = ("drum", v)
        if key not in SYNTH_CACHE:
            SYNTH_CACHE[key] = drum(v)
        at = self.swing(beat) * self.spb * SR
        x = SYNTH_CACHE[key] * vel
        if v == "k":
            self.kicks.append(at)
        self.put(self.drums, at, x, DRUM_GAIN[v], DRUM_PAN[v])
        self.put(self.wet, at, x, DRUM_GAIN[v] * DRUM_REV[v], DRUM_PAN[v])

    # ------------------------------------------------------------- render --
    def render(self):
        self.arrange()
        for (role, name), notes in self.notes.items():
            if name in SYNTH:
                gain, pan, rev = SYNTH[name]
                buf = np.zeros((self.total, 2))
                for b, d, p, v in notes:
                    key = (name, p, round(d, 3), self.s["bpm"])
                    if key not in SYNTH_CACHE:
                        SYNTH_CACHE[key] = synth_note(name, p, d * self.spb, 1.0)
                    self.put(buf, b * self.spb * SR, SYNTH_CACHE[key] * v, 1, pan)
            else:
                prog, gain, pan, rev = GM[name]
                buf = self.sampled(prog, notes)
                a = np.array([np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)]) * 1.414
                buf *= a * 3.4
            buf *= 10 ** ((TARGET[role] - loudness(buf)) / 20)
            self.dry += buf
            self.wet += buf * rev
        SYNTH_CACHE_KEYS = [k for k in SYNTH_CACHE if k[0] != "drum"]
        for k in SYNTH_CACHE_KEYS:
            del SYNTH_CACHE[k]
        # The kick leans on everything else: that is the bounce.
        duck = np.ones(self.total)
        shape = 1 - .42 * np.exp(-T(.30) / .085)
        for k in self.kicks:
            i = int(k) % self.total
            n = min(len(shape), self.total - i)
            duck[i:i + n] = np.minimum(duck[i:i + n], shape[:n])
        music = (self.dry + self.room()) * duck[:, None]
        return music + self.drums * 10 ** ((TARGET["drums"] - loudness(self.drums)) / 20)

    def sampled(self, prog, notes):
        """Plays the part twice and keeps the second pass, so tails wrap."""
        mid = mido.MidiFile(ticks_per_beat=960)
        tr = mido.MidiTrack()
        mid.tracks.append(tr)
        tr.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.s["bpm"]), time=0))
        tr.append(mido.Message("program_change", program=prog, time=0))
        for cc, v in ((7, 100), (10, 64), (91, 0), (93, 0)):
            tr.append(mido.Message("control_change", control=cc, value=v, time=0))
        r = random.Random(prog)
        ev = []
        for rep in (0, 1):
            for b, d, p, v in notes:
                on = int((b + rep * self.beats) * 960)
                ev.append((on, 1, p, max(1, min(127, int(v * 118) + r.randint(-4, 4)))))
                ev.append((on + max(60, int(d * 960)), 0, p, 0))
        ev.sort()
        now = 0
        for t, on, p, v in ev:
            tr.append(mido.Message("note_on" if on else "note_off", note=p, velocity=v, time=t - now))
            now = t
        with tempfile.TemporaryDirectory() as td:
            mid.save(f"{td}/a.mid")
            subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.5", "-R", "0", "-C", "0", "-r", str(SR), "-F", f"{td}/a.wav", SF2, f"{td}/a.mid"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            _, a = wavfile.read(f"{td}/a.wav")
        a = a.astype(float) / 32768
        a = np.vstack([a, np.zeros((max(0, 2 * self.total + SR - len(a)), 2))])
        return a[self.total: 2 * self.total].copy()

    def room(self):
        n = int(1.7 * SR)
        t = np.arange(n) / SR
        out = np.zeros_like(self.wet)
        r = np.random.default_rng(3)
        for c in (0, 1):
            ir = r.normal(size=n) * np.exp(-6.2 * t / 1.7)
            ir[: int(.012 * SR)] *= .2
            ir = filt(filt(ir, "low", 4200), "high", 220)
            ir /= np.sqrt((ir ** 2).sum())
            y = fftconvolve(np.concatenate([self.wet[:, c], self.wet[:, c]]), ir)  # circular
            out[:, c] = y[self.total: 2 * self.total]
        return out


def master(x, level=-15.5):
    y = np.concatenate([x, x])
    y = filt(y.T, "high", 32, 1).T[len(x):]
    # Gentle glue: follow the envelope over ~120 ms and even out 2:1 above it.
    env = np.sqrt(np.maximum(1e-9, lfilter([1 - .9998], [1, -.9998], np.concatenate([y, y]).mean(1) ** 2)))[len(y):]
    ref = np.median(env)
    y *= np.minimum(1.4, (np.maximum(env, 1e-4) / ref) ** -.25)[:, None]
    # The build: eight sections, each with its own level, ramped at the joins.
    levels = np.array([.62, .74, .86, .92, .66, .84, 1.0, 1.0])
    curve = np.repeat(levels, int(np.ceil(len(y) / 8)))[: len(y)]
    k = int(.06 * SR)
    curve = np.convolve(np.concatenate([curve[-k:], curve, curve[:k]]), np.ones(k) / k, "same")[k:-k]
    y *= curve[:, None]
    y *= 10 ** (level / 20) / np.sqrt((y ** 2).mean())
    return np.tanh(y * 1.1) / 1.1 * .93


def make(job):
    name, song = job
    global SYNTH_CACHE
    SYNTH_CACHE = {}
    tr = Track(song)
    x = master(tr.render())
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wavfile.write(f"{td}/m.wav", SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f"{td}/m.wav", "-c:a", "libvorbis", "-q:a", "1.5", str(OUT / f"{name}.ogg")], check=True)
    q = [np.sqrt((x[int(len(x) * k / 8): int(len(x) * (k + 1) / 8)] ** 2).mean()) for k in range(8)]
    return f"{name:9s} {song['bpm']} bpm {len(x)/SR:5.1f}s peak {np.abs(x).max():.2f} build {' '.join('%5.1f' % (20*np.log10(v)) for v in q)} {(OUT/(name+'.ogg')).stat().st_size//1024} KB  {song['name']}"


def write_table():
    """scripts/audio/song_table.gd: what the game needs to know to keep time."""
    rows = ["class_name SongTable", "extends RefCounted", "", "# Generated by tools/audio/make_music.py. Do not edit by hand.",
            "# bpm and meter keep the march on the beat; notes is the key's pentatonic, for bricks and bells.", "", "const SONGS := {"]
    for name, s in [("title", TITLE)] + [(f"song_{n:02d}", s) for n, s in SONGS.items()]:
        sc = MODES[s["mode"]]
        minor = sc[2] == 3
        pent = [0, 3, 5, 7, 10] if minor else [0, 2, 4, 7, 9]
        root = pc(s["key"])
        rows.append(f'\t"{name}": {{"bpm": {s["bpm"]}, "meter": {s.get("meter", 4)}, "root": {root}, "notes": {pent}}},')
    rows += ["}", ""]
    (ROOT / "scripts/audio/song_table.gd").write_text("\n".join(rows))


if __name__ == "__main__":
    want = [a for a in sys.argv[1:] if a != "-v"]
    jobs = [("title", TITLE)] + [(f"song_{n:02d}", s) for n, s in SONGS.items()]
    if want:
        jobs = [j for j in jobs if j[0] in want or j[0].replace("song_", "").lstrip("0") in want]
    write_table()
    with Pool(2) as pool:
        for line in pool.imap(make, jobs):
            print(line, flush=True)
