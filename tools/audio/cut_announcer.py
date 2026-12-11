"""Cut Gemini's announcer recordings into one clip per line.

    conda run -n pygame python tools/audio/cut_announcer.py

The source files hold several lines separated by pauses. Lines are found by loudness (20 ms windows, a pause is
>= 0.3 s below the threshold) and named in order from LINES below. The names were checked with Whisper
(faster-whisper medium, 2026-12-10); if a new recording has a different number of lines the script stops instead of
guessing. SINGLES are one-line takes (2026-12-11: "Bo Kata!", checked with Whisper), trimmed the same way. Output: godot/assets/audio/voice/<name>.wav (mono 16-bit, source rate, 5 ms fades, 40 ms padding).
"""
from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "inbox/gemini/2026-12-10/audio"
OUT = ROOT / "godot/assets/audio/voice"

# Lines in the order they are spoken. None = skip (a duplicate take).
LINES = {
    "announcer_battle_cues.wav": ["round_1", "ready", "fight", "round_2", None, "final_round", None, "ko",
                                  "you_win", "perfect"],
    "announcer_roster_callouts.wav": ["select_your_fighter", "hamza", "bashir", "ali", "sana", "palwasha",
                                      "mahnaz", "versus"],
}
# One line per file: (source, clip name).
SINGLES = [
    (ROOT / "inbox/gemini/2026-12-11/bo_kata_announcer.wav", "bo_kata"),        # every KO
    (ROOT / "inbox/gemini/2026-12-11/bo_kata_hype.wav", "bo_kata_long"),        # the KO that wins the match
]
WIN_S = 0.02
THRESHOLD = 0.01
MIN_PAUSE_S = 0.3
PAD_S = 0.04
FADE_S = 0.005


def read_wav(path: Path) -> tuple[np.ndarray, int]:
    with wave.open(str(path)) as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2, f"{path.name}: expected 16-bit mono"
        sr = w.getframerate()
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    return data, sr


def find_lines(a: np.ndarray, sr: int) -> list[tuple[int, int]]:
    """Return (start, end) sample ranges of the spoken lines."""
    win = int(sr * WIN_S)
    n = len(a) // win
    rms = np.sqrt((a[: n * win].reshape(n, win) ** 2).mean(axis=1))
    loud = rms > THRESHOLD
    lines: list[tuple[int, int]] = []
    start = None
    quiet = 0
    for i, is_loud in enumerate(loud):
        if is_loud:
            if start is None:
                start = i
            quiet = 0
        elif start is not None:
            quiet += 1
            if quiet * WIN_S >= MIN_PAUSE_S:
                lines.append((start * win, (i - quiet + 1) * win))
                start, quiet = None, 0
    if start is not None:
        lines.append((start * win, n * win))
    return lines


def write_wav(path: Path, a: np.ndarray, sr: int) -> None:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())


def cut(a: np.ndarray, sr: int, s: int, e: int, name: str) -> None:
    pad, fade = int(sr * PAD_S), int(sr * FADE_S)
    clip = a[max(0, s - pad): min(len(a), e + pad)].copy()
    ramp = np.linspace(0.0, 1.0, fade)
    clip[:fade] *= ramp
    clip[-fade:] *= ramp[::-1]
    write_wav(OUT / f"{name}.wav", clip, sr)
    print(f"{name:20s} {len(clip) / sr:4.2f} s")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for src, names in LINES.items():
        a, sr = read_wav(SRC / src)
        found = find_lines(a, sr)
        if len(found) != len(names):
            raise SystemExit(f"{src}: found {len(found)} lines, expected {len(names)}; check LINES")
        for name, (s, e) in zip(names, found):
            if name is not None:
                cut(a, sr, s, e, name)
    for src, name in SINGLES:
        a, sr = read_wav(src)
        found = find_lines(a, sr)
        if not found:
            raise SystemExit(f"{src.name}: no speech found")
        cut(a, sr, found[0][0], found[-1][1], name)       # one line, even if it has a short gap inside


if __name__ == "__main__":
    main()
