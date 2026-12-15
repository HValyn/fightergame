"""Synthesize every placeholder sound effect and music loop for the game (docs/RELEASE_PLAN.md, phase 1).

    conda run -n pygame python tools/audio/make_audio.py            # all
    conda run -n pygame python tools/audio/make_audio.py sfx         # effects only
    conda run -n pygame python tools/audio/make_audio.py music       # music only

Writes godot/assets/audio/sfx/<name>.wav (16-bit mono) and godot/assets/audio/music/<name>.ogg (needs ffmpeg).
Everything is generated from numbers here (no samples, no licences). Deterministic: a fixed seed per sound.
These are placeholders that should still sound decent; recorded dhol/voice can replace any file with the same name.

Instruments: dhol (dagga bass head + tilli treble head), tabla-ish taps, Karplus-Strong plucks with a sitar-like
buzz (tumbi/rabab stand-in), a tanpura-style drone, and a sub bass.
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
SFX_DIR = ROOT / "godot/assets/audio/sfx"
MUSIC_DIR = ROOT / "godot/assets/audio/music"


# --------------------------------------------------------------------------- building blocks
def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def env_exp(dur: float, decay: float, attack: float = 0.002) -> np.ndarray:
    t = t_axis(dur)
    e = np.exp(-t / decay)
    a = int(attack * SR)
    if a > 0:
        e[:a] *= np.linspace(0, 1, a)
    return e


def sweep_sine(dur: float, f0: float, f1: float, k: float) -> np.ndarray:
    """Sine whose frequency glides from f0 to f1 exponentially with time constant k (seconds)."""
    t = t_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t / k)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def noise(dur: float, rng: np.random.Generator) -> np.ndarray:
    return rng.uniform(-1, 1, int(dur * SR))


def band(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    sos = butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfilt(sos, x)


def lowpass(x: np.ndarray, f: float, order: int = 2) -> np.ndarray:
    return sosfilt(butter(order, f, btype="low", fs=SR, output="sos"), x)


def highpass(x: np.ndarray, f: float, order: int = 2) -> np.ndarray:
    return sosfilt(butter(order, f, btype="high", fs=SR, output="sos"), x)


def swept_band_noise(dur: float, f_start: float, f_end: float, rng: np.random.Generator, q: float = 1.5,
                     chunk: int = 256) -> np.ndarray:
    """Noise through a band-pass whose centre glides (a whoosh). Filtered in chunks with carried state."""
    x = noise(dur, rng)
    out = np.zeros_like(x)
    n = len(x)
    zi = None
    for i in range(0, n, chunk):
        frac = i / max(1, n - 1)
        fc = f_start * (f_end / f_start) ** frac
        bw = fc / q
        sos = butter(2, [max(30, fc - bw / 2), min(SR / 2 - 100, fc + bw / 2)], btype="band", fs=SR, output="sos")
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        out[i:i + chunk], zi = sosfilt(sos, x[i:i + chunk], zi=zi)
    return out


def mix(*parts: tuple[np.ndarray, float]) -> np.ndarray:
    n = max(len(p) for p, _ in parts)
    out = np.zeros(n)
    for p, g in parts:
        out[:len(p)] += p * g
    return out


def place(buf: np.ndarray, x: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(at * SR)
    if i >= len(buf):
        return
    m = min(len(x), len(buf) - i)
    buf[i:i + m] += x[:m] * gain


def normalize(x: np.ndarray, peak: float = 0.9) -> np.ndarray:
    m = np.max(np.abs(x))
    return x if m == 0 else x * (peak / m)


def fade_out(x: np.ndarray, dur: float = 0.01) -> np.ndarray:
    n = min(len(x), int(dur * SR))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def soft_clip(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


# --------------------------------------------------------------------------- instruments
def dhol_dagga(rng, f0=95.0, dur=0.55, gain=1.0) -> np.ndarray:
    """Bass head, played with the bent stick: a deep boom whose pitch drops, plus a slap."""
    body = sweep_sine(dur, f0 * 1.8, f0, 0.03) * env_exp(dur, 0.18)
    over = sweep_sine(dur, f0 * 3.1, f0 * 2.2, 0.02) * env_exp(dur, 0.05) * 0.3
    slap = band(noise(0.04, rng), 300, 2500) * env_exp(0.04, 0.008)
    return fade_out(soft_clip(mix((body, 1.0), (over, 1.0), (slap, 0.5)), 1.6), dur * 0.4) * gain


def dhol_tilli(rng, dur=0.18, gain=1.0, pitch=1.0) -> np.ndarray:
    """Treble head, played with the thin cane: a dry crack with a short membrane ring."""
    t = t_axis(dur)
    ring = sum(np.sin(2 * np.pi * f * pitch * t) * a for f, a in ((420, 1.0), (690, 0.6), (1010, 0.35)))
    ring = ring * env_exp(dur, 0.04)
    crack = band(noise(dur, rng), 1500, 7000) * env_exp(dur, 0.01)
    return fade_out(mix((ring, 0.6), (crack, 0.9)), dur * 0.3) * gain


def tabla_na(rng, f=520.0, dur=0.3, gain=1.0) -> np.ndarray:
    """Bright ringing stroke (dayan 'na')."""
    t = t_axis(dur)
    tone = sum(np.sin(2 * np.pi * f * k * t) * a for k, a in ((1, 1.0), (2, 0.5), (3, 0.3), (4.2, 0.15)))
    return fade_out(mix((tone * env_exp(dur, 0.09), 0.7), (band(noise(0.02, rng), 2000, 8000) * env_exp(0.02, 0.004), 0.5)), dur * 0.3) * gain


def tabla_ge(rng, dur=0.45, gain=1.0) -> np.ndarray:
    """Bass stroke (bayan 'ge') with the typical upward pitch bend."""
    t = t_axis(dur)
    f = 80 + 40 * (1 - np.exp(-t / 0.08))
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(dur, 0.15)
    return fade_out(tone, dur * 0.3) * gain


def pluck(freq: float, dur: float, rng, bright: float = 0.5, buzz: float = 0.25, gain: float = 1.0) -> np.ndarray:
    """Karplus-Strong string with a light 'jawari' buzz (sitar/rabab/tumbi stand-in)."""
    n = int(dur * SR)
    period = SR / freq
    p = int(period)
    frac = period - p
    seed = rng.uniform(-1, 1, p + 2)
    seed = lowpass(seed, 1500 + 6000 * bright, 1)
    damp = 0.996 - 0.004 * (1 - bright)
    # y[i] = damp * avg of y[i-p], y[i-p-1], y[i-p-2] (fractional delay). Every term is >= p samples back,
    # so a whole period can be computed at once from the previous one.
    total = n + p + 2
    ring = np.zeros(total + p)
    ring[:p + 2] = seed
    i = p + 2
    while i < total:
        j = min(i + p, total)
        a = ring[i - p:j - p]
        b = ring[i - p - 1:j - p - 1]
        c = ring[i - p - 2:j - p - 2]
        ring[i:j] = damp * ((1 - frac) * 0.5 * (a + b) + frac * 0.5 * (b + c))
        i = j
    out = ring[p + 2:p + 2 + n]
    if buzz > 0:
        out = out + buzz * np.sign(out) * out * out * 2.0
    out = highpass(out, 80)
    return fade_out(out * env_exp(dur, dur * 0.6, 0.001), dur * 0.2) * gain


def drone(freq: float, dur: float, rng, gain: float = 1.0) -> np.ndarray:
    """Tanpura-like drone: Sa + Pa + upper Sa, rich harmonics, slow beating, softened by a low-pass."""
    t = t_axis(dur)
    out = np.zeros_like(t)
    for f, a in ((freq, 1.0), (freq * 1.5, 0.6), (freq * 2, 0.5)):
        for det in (-0.7, 0.0, 0.6):
            for h in range(1, 9):
                out += a / h ** 1.2 * np.sin(2 * np.pi * (f + det) * h * t + rng.uniform(0, 6.28))
    out = lowpass(out, 1800, 2)
    lfo = 0.8 + 0.2 * np.sin(2 * np.pi * 0.13 * t)
    return normalize(out * lfo, 1.0) * gain


def sub_bass(freq: float, dur: float, gain: float = 1.0) -> np.ndarray:
    t = t_axis(dur)
    x = np.sin(2 * np.pi * freq * t) + 0.25 * np.sin(4 * np.pi * freq * t)
    e = np.minimum(1, t / 0.01) * np.exp(-t / max(0.08, dur * 0.7))
    return fade_out(x * e, min(0.05, dur * 0.3)) * gain


# --------------------------------------------------------------------------- sound effects
def sfx_all() -> dict[str, np.ndarray]:
    out: dict[str, np.ndarray] = {}

    def R(seed: int) -> np.random.Generator:
        return np.random.default_rng(seed)

    # Hits: a body thump (falling sine), a slap transient, and a crunch layer for heavier hits.
    for name, f0, f1, dur, crunch, drive, seed in (
        ("hit_light", 260, 110, 0.16, 0.25, 1.5, 1),
        ("hit_medium", 200, 80, 0.24, 0.45, 1.7, 2),
        ("hit_heavy", 160, 50, 0.42, 0.7, 1.9, 3),
    ):
        r = R(seed)
        thump = sweep_sine(dur, f0, f1, 0.03) * env_exp(dur, dur * 0.3)
        slap = band(noise(0.05, r), 800, 5000) * env_exp(0.05, 0.007)
        crunch_n = band(noise(dur, r), 150, 1200) * env_exp(dur, 0.025 + 0.03 * crunch) * crunch
        out[name] = normalize(fade_out(soft_clip(mix((thump, 1.0), (slap, 0.8), (crunch_n, 1.0)), drive)), 0.95)

    r = R(4)  # block: hard, short, a little metallic: a forearm guard taking the hit
    t = t_axis(0.2)
    ring = sum(np.sin(2 * np.pi * f * t) * a for f, a in ((1180, 1.0), (2630, 0.5), (3900, 0.25))) * env_exp(0.2, 0.035)
    knock = sweep_sine(0.2, 400, 180, 0.01) * env_exp(0.2, 0.03)
    click = highpass(noise(0.02, r), 3000) * env_exp(0.02, 0.003)
    out["block"] = normalize(fade_out(mix((ring, 0.35), (knock, 0.8), (click, 0.6))), 0.8)

    r = R(5)  # armor: low clang, the hit is absorbed
    t = t_axis(0.6)
    clang = sum(np.sin(2 * np.pi * f * t) * a for f, a in ((180, 1.0), (467, 0.6), (812, 0.4), (1290, 0.2)))
    out["armor"] = normalize(fade_out(mix((clang * env_exp(0.6, 0.15), 0.8),
                                          (sweep_sine(0.6, 150, 60, 0.04) * env_exp(0.6, 0.1), 0.8),
                                          (band(noise(0.04, r), 500, 4000) * env_exp(0.04, 0.008), 0.5))), 0.85)

    # Whooshes: band noise with a rising/falling centre.
    for name, dur, f_a, f_b, seed in (("whoosh_light", 0.13, 900, 2600, 6), ("whoosh_heavy", 0.26, 400, 1700, 7),
                                      ("dash", 0.22, 600, 2000, 8)):
        r = R(seed)
        w = swept_band_noise(dur, f_a, f_b, r, q=1.3)
        t = t_axis(dur)
        shape = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 1.5
        out[name] = normalize(fade_out(w * shape), 0.7)

    r = R(9)  # jump: quick cloth swish + scuff
    sw = swept_band_noise(0.12, 1500, 3500, r, q=1.0) * np.sin(np.pi * np.linspace(0, 1, int(0.12 * SR)))
    scuff = band(noise(0.06, r), 200, 1200) * env_exp(0.06, 0.015)
    out["jump"] = normalize(fade_out(mix((sw, 0.6), (scuff, 0.8))), 0.5)

    r = R(10)  # land: soft thud + dust
    out["land"] = normalize(fade_out(mix((sweep_sine(0.12, 120, 50, 0.02) * env_exp(0.12, 0.03), 1.0),
                                         (band(noise(0.1, r), 300, 3000) * env_exp(0.1, 0.02), 0.4))), 0.55)

    r = R(11)  # knockdown: whole body on the ground
    out["knockdown"] = normalize(fade_out(soft_clip(mix(
        (sweep_sine(0.5, 110, 38, 0.04) * env_exp(0.5, 0.12), 1.0),
        (band(noise(0.45, r), 150, 2500) * env_exp(0.45, 0.07), 0.6),
        (band(noise(0.03, r), 1000, 6000) * env_exp(0.03, 0.006), 0.4)), 2.0)), 0.9)

    r = R(12)  # projectile launch: spinning whirr (charkhi spool / fireball)
    dur = 0.45
    t = t_axis(dur)
    whirr = swept_band_noise(dur, 700, 1400, r, q=3) * (0.6 + 0.4 * np.sin(2 * np.pi * 28 * t))
    tone = np.sin(2 * np.pi * np.cumsum(500 + 200 * t / dur) / SR) * 0.3
    out["projectile"] = normalize(fade_out(mix((whirr, 1.0), (tone, 1.0)) * np.minimum(1, t / 0.02)
                                           * np.exp(-t / 0.25)), 0.7)

    r = R(16)  # squash: racquet strings hitting the ball (a bright "pock" with a short string ring)
    dur = 0.18
    t = t_axis(dur)
    pock = band(noise(dur, r), 1500, 6000) * env_exp(dur, 0.004)
    ring = np.sin(2 * np.pi * 1150 * t) * env_exp(dur, 0.035) * 0.5 + np.sin(2 * np.pi * 2310 * t) * env_exp(dur, 0.02) * 0.25
    body = sweep_sine(dur, 520, 380, 0.01) * env_exp(dur, 0.012)
    out["ball_hit"] = normalize(fade_out(mix((pock, 1.0), (ring, 0.8), (body, 0.7))), 0.7)

    r = R(17)  # squash: ball off the wall (a hollow "tok", lower than the racquet, with a little room echo)
    dur = 0.3
    tok = mix((band(noise(dur, r), 600, 3000) * env_exp(dur, 0.006), 1.0),
              (sweep_sine(dur, 420, 260, 0.015) * env_exp(dur, 0.02), 0.9),
              (sweep_sine(dur, 160, 120, 0.03) * env_exp(dur, 0.03), 0.5))
    buf = np.zeros(int(0.35 * SR))
    place(buf, tok, 0.0)
    place(buf, lowpass(tok, 2000), 0.045, 0.25)
    out["ball_bounce"] = normalize(fade_out(buf), 0.65)

    r = R(13)  # throw: grab (cloth bunching) before the slam
    out["grab"] = normalize(fade_out(mix((band(noise(0.15, r), 400, 2500) * env_exp(0.15, 0.04), 1.0),
                                         (sweep_sine(0.15, 300, 150, 0.02) * env_exp(0.15, 0.03), 0.6))), 0.7)

    r = R(14)  # super start: a fast dhol roll rising into a crash
    buf = np.zeros(int(0.9 * SR))
    for k in range(10):
        place(buf, dhol_tilli(r, pitch=1 + 0.05 * k), k * 0.035, 0.4 + 0.05 * k)
    place(buf, dhol_dagga(r, f0=85), 0.35, 1.2)
    place(buf, band(noise(0.5, r), 2500, 9000) * env_exp(0.5, 0.15), 0.35, 0.5)
    rise = swept_band_noise(0.35, 400, 4000, r, q=2) * np.linspace(0, 1, int(0.35 * SR))
    place(buf, rise, 0.0, 0.5)
    out["super_start"] = normalize(fade_out(buf, 0.1), 0.95)

    r = R(15)  # teleport: a sucked-in whoosh, then a soft pop
    dur = 0.3
    w = swept_band_noise(dur, 3000, 500, r, q=2.5) * np.linspace(0.2, 1, int(dur * SR)) ** 2
    pop = sweep_sine(0.06, 900, 300, 0.01) * env_exp(0.06, 0.012)
    buf = np.zeros(int(0.4 * SR))
    place(buf, w, 0.0, 0.8)
    place(buf, pop, 0.28, 0.6)
    out["teleport"] = normalize(fade_out(buf), 0.6)

    # Round calls (stand-ins until an announcer is recorded): dhol phrases and a gong.
    r = R(20)
    buf = np.zeros(int(1.2 * SR))
    place(buf, dhol_dagga(r), 0.0)
    place(buf, dhol_tilli(r), 0.0, 0.6)
    place(buf, dhol_tilli(r, pitch=1.05), 0.16, 0.5)
    place(buf, dhol_dagga(r, f0=90), 0.32, 1.1)
    out["round"] = normalize(fade_out(buf, 0.1), 0.9)

    r = R(21)
    buf = np.zeros(int(1.0 * SR))
    for i, at in enumerate((0.0, 0.09, 0.18)):
        place(buf, dhol_tilli(r, pitch=1 + 0.04 * i), at, 0.7)
    place(buf, dhol_dagga(r, f0=100), 0.27, 1.2)
    place(buf, dhol_tilli(r), 0.27, 0.8)
    out["fight"] = normalize(fade_out(buf, 0.1), 0.95)

    r = R(22)  # K.O.: a deep gong
    dur = 3.0
    t = t_axis(dur)
    partials = ((65, 1.0, 1.2), (65 * 2.02, 0.6, 0.9), (65 * 2.76, 0.5, 0.7), (65 * 4.07, 0.3, 0.5),
                (65 * 5.43, 0.2, 0.35), (65 * 6.8, 0.12, 0.25))
    gong = sum(a * np.sin(2 * np.pi * f * t * (1 + 0.002 * np.exp(-t))) * np.exp(-t / d) for f, a, d in partials)
    hitn = band(noise(0.08, r), 200, 3000) * env_exp(0.08, 0.02)
    out["ko"] = normalize(fade_out(mix((gong, 1.0), (hitn, 0.4), (dhol_dagga(r, f0=70, dur=0.8), 0.8)), 0.3), 0.95)

    t = t_axis(1.2)  # time up: two bell tones
    bell = lambda f: sum(a * np.sin(2 * np.pi * f * k * t) for k, a in ((1, 1), (2.4, 0.4), (3.9, 0.2))) * env_exp(1.2, 0.35)
    buf = np.zeros(int(1.5 * SR))
    place(buf, bell(880), 0.0)
    place(buf, bell(660), 0.3)
    out["time_up"] = normalize(fade_out(buf, 0.1), 0.7)

    # Menu
    r = R(30)
    out["menu_move"] = normalize(fade_out(pluck(1320, 0.08, r, bright=0.8, buzz=0.0)), 0.35)
    out["menu_select"] = normalize(fade_out(mix((pluck(660, 0.35, r, bright=0.9), 1.0),
                                                (np.concatenate([np.zeros(int(0.06 * SR)), pluck(990, 0.3, r, bright=0.9)]), 0.8))), 0.6)
    out["menu_back"] = normalize(fade_out(pluck(440, 0.25, r, bright=0.5)), 0.5)
    r = R(40)  # parry (Mahnaz's Tide Turn): a bright two-tone "shing" over a water swoosh that falls away
    t = t_axis(0.5)
    shing = sum(np.sin(2 * np.pi * f * (1 + 0.04 * t) * t) * a for f, a in ((1760, 1.0), (2640, 0.6), (3520, 0.3)))
    swoosh = swept_band_noise(0.5, 3200, 500, r, q=1.2) * env_exp(0.5, 0.16, 0.02)
    thud = sweep_sine(0.5, 300, 120, 0.02) * env_exp(0.5, 0.04)
    out["parry"] = normalize(fade_out(mix((shing * env_exp(0.5, 0.12), 0.5), (swoosh, 0.9), (thud, 0.5)), 0.05), 0.85)

    return out


# --------------------------------------------------------------------------- music
NOTE = {"S": 0, "r": 1, "R": 2, "g": 3, "G": 4, "m": 5, "M": 6, "P": 7, "d": 8, "D": 9, "n": 10, "N": 11}


def swara(name: str, sa: float) -> float:
    """'S', 'P', "S'" (upper octave), 'n.' (lower octave) -> frequency for tonic sa."""
    octave = name.count("'") - name.count(".")
    return sa * 2 ** ((NOTE[name.strip("'.")] + 12 * octave) / 12)


def render_loop(bars: int, beats_per_bar: int, bpm: float, fill) -> np.ndarray:
    """fill(buf, beat_seconds) places events; tails past the end wrap to the start for a seamless loop."""
    beat = 60.0 / bpm
    n = int(round(bars * beats_per_bar * beat * SR))
    buf = np.zeros(n + 4 * SR)
    fill(buf, beat)
    loop = buf[:n].copy()
    loop[:len(buf) - n] += buf[n:]
    return loop


def play_melody(buf, phrase: list[tuple[str | None, float]], start: float, beat: float, sa: float, rng,
                gain: float, bright: float = 0.6, buzz: float = 0.3) -> float:
    t = start
    for note, beats in phrase:
        if note:
            place(buf, pluck(swara(note, sa), min(1.6, beats * beat * 1.8), rng, bright, buzz), t, gain)
        t += beats * beat
    return t


def music_menu() -> np.ndarray:
    """Calm, warm: tanpura drone, slow tabla theka, a rabab-like melody (Raag Yaman flavour)."""
    rng = np.random.default_rng(100)
    sa = 146.83  # D3
    bars, bpb, bpm = 16, 4, 84

    def fill(buf, beat):
        total = bars * bpb * beat
        place(buf, drone(sa / 2, total + 1, rng), 0, 0.22)
        for b in range(bars * bpb):
            at = b * beat
            if b % 4 == 0:
                place(buf, tabla_ge(rng), at, 0.55)
            place(buf, tabla_na(rng, f=sa * 4), at + (0.5 * beat if b % 2 else 0), 0.25)
            if b % 4 == 2:
                place(buf, tabla_ge(rng, dur=0.3), at + 0.5 * beat, 0.3)
        A = [("G", 1), ("M", 0.5), ("D", 0.5), ("N", 1), ("D", 1), ("P", 2), (None, 1), ("M", 0.5), ("G", 0.5)]
        B = [("R", 1), ("G", 1), ("M", 1), ("P", 1), ("G", 2), ("R", 1), ("S", 1)]
        C = [("N.", 1), ("R", 1), ("G", 1), ("M", 0.5), ("D", 0.5), ("N", 2), ("S'", 2)]
        D = [("N", 1), ("D", 1), ("P", 1), ("M", 1), ("G", 1), ("R", 1), ("S", 2)]
        t = 4 * beat * 2  # two bars of drone and tabla first
        for ph in (A, B, C, D, A, B):
            t = play_melody(buf, ph, t, beat, sa * 2, rng, 0.32, bright=0.55, buzz=0.35)
            if t >= total:
                break

    return render_loop(bars, bpb, bpm, fill)


def bhangra_beat(buf, beat, bars, bpb, rng, gain=1.0):
    """Dhol chaal: the bouncing 'dha-na-dha-dha' with the dagga on the swung off-beats."""
    for bar in range(bars):
        for b in range(bpb):
            at = (bar * bpb + b) * beat
            place(buf, dhol_dagga(rng, f0=92), at, 0.9 * gain)
            place(buf, dhol_tilli(rng), at + beat * 0.5, 0.55 * gain)
            place(buf, dhol_tilli(rng, pitch=1.04), at + beat * 0.75, 0.4 * gain)
            if b % 2 == 1:
                place(buf, dhol_dagga(rng, f0=100, dur=0.3), at + beat * 0.66, 0.6 * gain)
        if bar % 4 == 3:  # fill
            at = (bar * bpb + bpb - 1) * beat
            for k in range(4):
                place(buf, dhol_tilli(rng, pitch=1 + 0.03 * k), at + k * beat / 4, 0.6 * gain)


def music_lahore() -> np.ndarray:
    """Basant rooftop: fast bhangra dhol, tumbi riff, kite-festival energy."""
    rng = np.random.default_rng(200)
    sa = 196.0  # G3
    bars, bpb, bpm = 16, 4, 148

    def fill(buf, beat):
        bhangra_beat(buf, beat, bars, bpb, rng)
        for bar in range(bars):
            root = (0, 0, 5, 7)[bar % 4]
            for b in range(bpb):
                place(buf, sub_bass(sa / 2 * 2 ** (root / 12), beat * 0.9), (bar * bpb + b) * beat, 0.35)
        riff = [("S'", 0.5), ("S'", 0.5), ("n", 0.5), ("P", 0.5), ("m", 0.5), ("P", 0.5), ("n", 0.5), ("S'", 0.5)]
        riff2 = [("R'", 0.5), ("S'", 0.5), ("n", 0.5), ("S'", 0.5), ("P", 1), ("m", 0.5), ("g", 0.5)]
        t = 0.0
        for k in range(bars * bpb // 4):
            ph = riff if k % 4 in (0, 1, 2) else riff2
            if k >= 4:
                t = play_melody(buf, ph, t, beat, sa, rng, 0.38, bright=0.9, buzz=0.15)
            else:
                t += 4 * beat

    return render_loop(bars, bpb, bpm, fill)


def music_karachi() -> np.ndarray:
    """Lyari street: heavier, half-time groove, sub bass and a dark rabab line (Raag Bhairav flavour)."""
    rng = np.random.default_rng(300)
    sa = 138.59  # C#3
    bars, bpb, bpm = 16, 4, 128

    def fill(buf, beat):
        for bar in range(bars):
            for b in range(bpb):
                at = (bar * bpb + b) * beat
                if b in (0, 2):
                    place(buf, dhol_dagga(rng, f0=75, dur=0.7), at, 1.0)
                if b in (1, 3):
                    place(buf, dhol_tilli(rng, pitch=0.9), at, 0.8)
                    place(buf, band(noise(0.15, rng), 1500, 6000) * env_exp(0.15, 0.04), at, 0.25)
                place(buf, dhol_tilli(rng, pitch=1.1), at + beat * 0.5, 0.3)
            notes = ("S", "S", "r", "S") if bar % 2 == 0 else ("d.", "d.", "N.", "S")
            for b, nn in enumerate(notes):
                place(buf, sub_bass(swara(nn, sa / 2), beat * 0.95), (bar * bpb + b) * beat, 0.45)
        line = [("S", 1), ("r", 0.5), ("G", 0.5), ("m", 1), ("G", 0.5), ("r", 0.5), ("S", 2), (None, 2),
                ("P", 1), ("d", 0.5), ("P", 0.5), ("m", 1), ("G", 1), ("r", 2), ("S", 2)]
        play_melody(buf, line, 4 * bpb * beat, beat, sa * 2, rng, 0.35, bright=0.5, buzz=0.45)
        play_melody(buf, line, 12 * bpb * beat, beat, sa * 2, rng, 0.35, bright=0.6, buzz=0.45)

    return render_loop(bars, bpb, bpm, fill)


def music_gwadar() -> np.ndarray:
    """Gwadar coast: a rolling 6/8 (Balochi lewa feel), drone like the sea, bright plucked melody."""
    rng = np.random.default_rng(400)
    sa = 164.81  # E3
    bars, bpb, bpm = 16, 6, 300  # 6 eighth notes per bar at a brisk pace

    def fill(buf, beat):
        total = bars * bpb * beat
        place(buf, drone(sa / 2, total + 1, rng), 0, 0.15)
        for bar in range(bars):
            at = bar * bpb * beat
            place(buf, dhol_dagga(rng, f0=85), at, 0.9)
            place(buf, dhol_dagga(rng, f0=95, dur=0.35), at + 3 * beat, 0.6)
            for k in (1, 2, 4, 5):
                place(buf, tabla_na(rng, f=sa * 3), at + k * beat, 0.2 if k in (1, 4) else 0.3)
            place(buf, dhol_tilli(rng), at + 5 * beat, 0.4)
        line = [("S", 2), ("R", 1), ("g", 2), ("m", 1), ("P", 3), ("g", 3),
                ("m", 2), ("P", 1), ("n", 2), ("P", 1), ("m", 3), ("g", 3),
                ("R", 2), ("g", 1), ("m", 2), ("g", 1), ("R", 3), ("S", 3),
                ("n.", 2), ("S", 1), ("R", 2), ("g", 1), ("S", 6)]
        t = 2 * bpb * beat
        while t < total - 1:
            t = play_melody(buf, line, t, beat, sa * 2, rng, 0.33, bright=0.75, buzz=0.2)
            t += 4 * bpb * beat

    return render_loop(bars, bpb, bpm, fill)


# Every track is recorded now (Gemini, tools/audio/import_music.py; Karachi and Gwadar since 2026-12-15), so nothing
# is synthesized by default; the music_* functions stay in case a fallback is wanted (`make_audio.py music`).
MUSIC = {"stage_karachi": music_karachi, "stage_gwadar": music_gwadar}


# --------------------------------------------------------------------------- output
def write_wav(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    wavfile.write(path, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))


def write_ogg(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        tmp = Path(d) / "x.wav"
        write_wav(tmp, x)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(tmp), "-c:a", "libvorbis", "-q:a", "4",
                        str(path)], check=True)


def main(argv: list[str]) -> None:
    what = set(argv) or {"sfx"}          # "music" would overwrite the recorded Karachi and Gwadar tracks
    if "sfx" in what:
        for name, x in sfx_all().items():
            write_wav(SFX_DIR / f"{name}.wav", x)
            print(f"sfx   {name:13s} {len(x) / SR:5.2f}s")
    if "music" in what:
        for name, fn in MUSIC.items():
            x = fn()
            x = lowpass(x, 14000, 2)
            x = normalize(soft_clip(normalize(x, 1.0), 1.3), 0.85)
            write_ogg(MUSIC_DIR / f"{name}.ogg", x)
            print(f"music {name:13s} {len(x) / SR:5.1f}s loop")


if __name__ == "__main__":
    main(sys.argv[1:])
