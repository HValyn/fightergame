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
G15 = ROOT / "inbox/gemini/2026-12-15"

# 2026-12-15: the new art (tools/rig_art/prompts/STORY_PROMPTS.md, part 4); the old ones are in git history
PORTRAITS = {
    "hamza": G15 / "Character_holding_bamboo_pole_po…_1b9b1913_2K.jpg",
    "mahnaz": G15 / "Character_portrait_for_fighting_…_a8818fc1_2K.jpg",
    "ali": G15 / "Fighting_game_character_art_port…_3d05599a_2K.jpg",
    "bashir": G15 / "Character_art_for_fighting_game_41092325_2K.jpg",
    "sana": G15 / "Character_portrait_for_fighting_…_cfe28811_2K.jpg",
    "palwasha": G15 / "Character_portrait_holding_squas…_8b6b9737_2K.jpg",
    "jalal": G15 / "Character_portrait_for_fighting_…_a5eafbe6_2K.jpg",     # story mode boss
    "pahar": G15 / "Character_holding_gurz_portrait_1607e809_2K.jpg",        # story mode champion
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
