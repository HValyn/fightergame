"""Turn delivered arcade-ending paintings into game files (godot/assets/endings/<id>.jpg).

    conda run -n pygame python tools/ui/import_endings.py

Gemini names its files after the picture, so ENDINGS maps each fighter to its delivered file. Each one is
centre-cropped to 16:9 and saved 2400 px wide as JPEG (the ending screen scales it to cover the screen, so 2400
stays sharp on a 2x phone; JPEG keeps the six at ~3 MB in the APK instead of ~30 as PNG). EndingScreen shows it
on the last panel. A better delivery = change the path here and re-run, then `godot --headless --path godot --import`.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot/assets/endings"
WIDTH, HEIGHT = 2400, 1350
SRC = ROOT / "inbox/gemini/2026-12-11"

ENDINGS = {
    "hamza": "Hamza_flying_kites_with_children_*.jpg",
    "ali": "Students_bow_to_karate_instructor_*.jpg",
    "bashir": "Bashir_watching_wrestlers_*.jpg",
    "sana": "Women_riding_motorbikes_at_sunset_*.jpg",
    "palwasha": "Palwasha_hits_winning_squash_shot_*.jpg",
    "mahnaz": "Mahnaz_diving_with_sea_turtle_*.jpg",
}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for cid, pattern in ENDINGS.items():
        matches = sorted(SRC.glob(pattern))
        if len(matches) != 1:
            raise SystemExit(f"{cid}: expected one file for {pattern}, found {len(matches)}")
        src = matches[0]
        im = Image.open(src).convert("RGB")
        w = min(im.width, im.height * WIDTH // HEIGHT)
        h = w * HEIGHT // WIDTH
        left, top = (im.width - w) // 2, (im.height - h) // 2
        im = im.crop((left, top, left + w, top + h)).resize((WIDTH, HEIGHT), Image.LANCZOS)
        dst = OUT / f"{cid}.jpg"
        im.save(dst, quality=88)
        print(f"{cid}: {src.name} -> {dst.relative_to(ROOT)} ({dst.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
