"""Turn a delivered music file (any format ffmpeg reads, e.g. Gemini's .mp4) into a looping game track.

    conda run -n pygame python tools/audio/import_music.py
    conda run -n pygame python tools/audio/import_music.py --find <file>    # suggest loop points for a new track

The game plays the file from the start and, at its end, jumps back to `loop_start` (Godot's `loop_offset`, set in
`sound_director.gd` LOOP_OFFSETS: keep the two in step). The cut points were found by comparing 2 s of spectrum
before each candidate point (the most similar pair = the least audible jump) and checked against the tempo:
basant: 135 BPM, loop 23.85 s -> 52.30 s = 28.45 s = 64 beats = 16 bars. The last 30 ms crossfade into the audio just
before the loop start, so the jump has no click.

--find: the loop end is searched in the last 30 s (before any ending), the start at least 30 s earlier; the score is
how alike the 3 s of spectrum before each point are (so the jump is inaudible), refined to the sample by waveform
correlation. Check the result by ear.

ffmpeg: the system one (or $FFMPEG).
"""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
FFMPEG = os.environ.get("FFMPEG", "ffmpeg")
SR = 44100
XFADE_S = 0.03

G15 = ROOT / "inbox/gemini/2026-12-15"
TRACKS = {
    # name: (source, loop_start_s, loop_end_s)
    "basant": (ROOT / "inbox/gemini/2026-12-10/audio/final_round_at_sunrise.mp4", 23.85, 52.30),
    # 2026-12-15, Gemini, from docs/archive/PROMPTS_STAGES_MUSIC.md. Loop points from --find; every loop is a whole number of
    # bars at the tempo the prompt asked for (e.g. Coastal Clash: 40.00 s = 20 bars at 120 BPM).
    "menu": (G15 / "Basant Battle.wav", 28.288, 89.397),                 # ~110 BPM, kite-festival menu loop
    "stage_karachi": (G15 / "Street Fighter Lyari.wav", 25.240, 80.097),  # 140 BPM
    "stage_gwadar": (G15 / "Coastal Clash.wav", 55.655, 95.655),          # 120 BPM
    "stage_akhara": (G15 / "Lahore Showdown.wav", 38.417, 84.497),        # 125 BPM
    "stage_quetta": (G15 / "Mountain Duel.wav", 42.653, 101.750),         # 130 BPM
    "stage_peshawar": (G15 / "Fight Ready.wav", 32.531, 89.420),          # 135 BPM
    "street_brawl": (G15 / "Street Brawl.wav", 29.897, 95.039),           # 140 BPM: a second Karachi take, spare
    "stage_studio": (G15 / "Arena Showdown.wav", 32.202, 80.202),         # 145 BPM, 29 bars: story finale
}
OUT = ROOT / "godot/assets/audio/music"


def decode(src: Path) -> np.ndarray:
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", str(src), "-vn", "-ac", "2", "-ar", str(SR), "-f", "s16le",
                          "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.int16).reshape(-1, 2).astype(np.float32) / 32768.0


def features(x: np.ndarray, hop: int = 512) -> np.ndarray:
    """Log band energies per hop (mono), 48 log-spaced bands 60 Hz .. 12 kHz, each frame normalised."""
    m = x.mean(1)
    n = 2048
    frames = np.lib.stride_tricks.sliding_window_view(m, n)[::hop] * np.hanning(n)
    spec = np.abs(np.fft.rfft(frames, axis=1))
    freqs = np.fft.rfftfreq(n, 1 / SR)
    edges = np.geomspace(60, 12000, 49)
    bands = np.stack([spec[:, (freqs >= a) & (freqs < b)].sum(1) for a, b in zip(edges[:-1], edges[1:])], 1)
    f = np.log1p(bands)
    f -= f.mean(1, keepdims=True)
    return f / (np.linalg.norm(f, axis=1, keepdims=True) + 1e-9)


def find_loop(x: np.ndarray, min_len: float = 30.0, tail: float = 30.0, ctx: float = 3.0) -> tuple[float, float, float]:
    hop = 512
    f = features(x, hop)
    fps = SR / hop
    w = int(ctx * fps)
    S = f @ f.T                                       # frame-to-frame similarity
    n = len(f)
    best = (-1.0, 0, 0)
    for e in range(int(n - tail * fps), int(n - 1.0 * fps), 2):
        top = int(e - min_len * fps)
        if top <= w:
            continue
        # score[s] = mean over the w frames before s and before e of their similarity
        acc = np.zeros(top - w)
        for k in range(1, w + 1):
            acc += S[w - k:top - k, e - k]
        i = int(np.argmax(acc))
        if acc[i] / w > best[0]:
            best = (float(acc[i] / w), i + w, e)
    score, s, e = best
    s_smp, e_smp = s * hop, e * hop
    # refine the start to the sample: correlate the 50 ms before the end with the audio around the start
    m = x.mean(1)
    seg = m[e_smp - 2400:e_smp]
    lo, hi = s_smp - 2400 - 1200, s_smp - 2400 + 1200
    c = np.correlate(m[lo:hi + 2400], seg, "valid")
    s_smp = lo + int(np.argmax(c)) + 2400
    return s_smp / SR, e_smp / SR, score


def main() -> None:
    if "--find" in sys.argv:
        for path in sys.argv[sys.argv.index("--find") + 1:]:
            x = decode(Path(path))
            s, e, score = find_loop(x)
            print(f"{Path(path).name}: {len(x) / SR:.2f} s, loop {s:.3f} -> {e:.3f} ({e - s:.2f} s), match {score:.3f}")
        return
    for name, (src, loop_start, loop_end) in TRACKS.items():
        x = decode(src)
        s, e, xf = int(loop_start * SR), int(loop_end * SR), int(XFADE_S * SR)
        out = x[:e].copy()
        ramp = np.linspace(0.0, 1.0, xf)[:, None]
        # the tail fades into what precedes the loop start, so playback continues smoothly from there
        out[e - xf:e] = out[e - xf:e] * (1 - ramp) + x[s - xf:s] * ramp
        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d) / "x.wav"
            with wave.open(str(tmp), "wb") as w:
                w.setnchannels(2)
                w.setsampwidth(2)
                w.setframerate(SR)
                w.writeframes((np.clip(out, -1, 1) * 32767).astype(np.int16).tobytes())
            subprocess.run([FFMPEG, "-y", "-v", "error", "-i", str(tmp), "-c:a", "libvorbis", "-q:a", "5",
                            str(OUT / f"{name}.ogg")], check=True)
        print(f"{name}: {len(out) / SR:.2f} s, loops back to {loop_start:.2f} s")


if __name__ == "__main__":
    main()
