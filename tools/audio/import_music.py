"""Turn a delivered music file (any format ffmpeg reads, e.g. Gemini's .mp4) into a looping game track.

    conda run -n pygame python tools/audio/import_music.py

The game plays the file from the start and, at its end, jumps back to `loop_start` (Godot's `loop_offset`, set in
`sound_director.gd` LOOP_OFFSETS: keep the two in step). The cut points were found by comparing 2 s of spectrum
before each candidate point (the most similar pair = the least audible jump) and checked against the tempo:
basant: 135 BPM, loop 23.85 s -> 52.30 s = 28.45 s = 64 beats = 16 bars. The last 30 ms crossfade into the audio just
before the loop start, so the jump has no click.

ffmpeg: not in the `pygame` env; this uses the one in `whiteaurat` (or $FFMPEG).
"""
from __future__ import annotations

import os
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
FFMPEG = os.environ.get("FFMPEG", str(Path.home() / "miniconda3/envs/whiteaurat/bin/ffmpeg"))
SR = 44100
XFADE_S = 0.03

TRACKS = {
    # name: (source, loop_start_s, loop_end_s)
    "basant": (ROOT / "inbox/gemini/2026-12-10/audio/final_round_at_sunrise.mp4", 23.85, 52.30),
}
OUT = ROOT / "godot/assets/audio/music"


def decode(src: Path) -> np.ndarray:
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", str(src), "-vn", "-ac", "2", "-ar", str(SR), "-f", "s16le",
                          "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.int16).reshape(-1, 2).astype(np.float32) / 32768.0


def main() -> None:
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
