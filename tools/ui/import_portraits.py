"""Turn delivered select-screen portraits into game files (godot/assets/portraits/<id>.jpg).

    conda run -n pygame python tools/ui/import_portraits.py

Gemini names its files after the picture ("Wrestler_holding_club_..."), so PORTRAITS maps each fighter to its
delivered file. Each one is centre-cropped to a square and saved at 768x768 (the VS screen shows them ~440 px
tall in the 1200x700 design, so 768 stays sharp on a 2x phone). UiKit.portrait() picks them up; a fighter
without a file shows its animated rig instead. A better delivery = change the path here and re-run.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot/assets/portraits"
SIZE = 768
SRC = ROOT / "inbox/gemini/2026-12-11"

PORTRAITS = {
    "hamza": SRC / "Hamza_holding_kite_pole_65b2850f_2K.jpg",
    "mahnaz": SRC / "Woman_posing_in_fighting_guard_ce8f162e_2K.jpg",
    "ali": SRC / "Karate_teacher_gathering_energy_987f7c9b_2K.jpg",
    "bashir": SRC / "Wrestler_holding_club_c9e3adb6_2K.jpg",
    "sana": SRC / "Woman_posing_for_fighting_game_88b9dc38_2K.jpg",
    "palwasha": SRC / "Squash_player_holding_racquet_6128a9c9_2K.jpg",
}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for cid, src in PORTRAITS.items():
        im = Image.open(src).convert("RGB")
        side = min(im.size)
        left, top = (im.width - side) // 2, (im.height - side) // 2
        im = im.crop((left, top, left + side, top + side)).resize((SIZE, SIZE), Image.LANCZOS)
        dst = OUT / f"{cid}.jpg"
        im.save(dst, quality=90)
        print(f"{cid}: {src.name} -> {dst.relative_to(ROOT)} ({dst.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
