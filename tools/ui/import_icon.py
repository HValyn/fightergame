"""Turn the delivered app icon and itch.io cover into game/store files.

    conda run -n pygame python tools/ui/import_icon.py

Icon (Hamza's face, Gemini 2026-12-15) ->
  godot/icon.png                          project/window icon (512)
  godot/assets/icon/android_192.png       Android legacy launcher icon
  godot/assets/icon/android_fg_432.png    Android adaptive foreground (full-bleed picture)
  godot/assets/icon/android_bg_432.png    Android adaptive background (plain navy)
  godot/assets/icon/nokjhok.ico           Windows .exe icon
  store/play_icon_512.png                 Google Play listing icon
Cover (the six on a Lahore rooftop) -> store/itch/cover.png (630x500) and cover_2x.png (1260x1000).

Android masks the adaptive foreground to roughly its centre two thirds (circle, squircle...), so the crop is
centred on the face with hair and scarf at the edges; the legacy 192 icon uses that centre two thirds.
A better delivery = change the path or crop here and re-run, then `godot --headless --path godot --import`.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "inbox/gemini/2026-12-15"
ICON_SRC = "Grinning_character_with_yellow_kite_*.jpg"
COVER_SRC = "Fighters_posing_on_Lahore_rooftop_*.jpg"

# Square crop of the icon picture (source pixels, 2048 x 2048): centre and side.
ICON_CX, ICON_CY, ICON_SIDE = 1090, 880, 1340
NAVY = (27, 31, 77)
COVER_W, COVER_H = 630, 500


def find(pattern: str) -> Path:
    matches = sorted(SRC.glob(pattern))
    if len(matches) != 1:
        raise SystemExit(f"expected one file for {pattern}, found {len(matches)}")
    return matches[0]


def icon() -> None:
    im = Image.open(find(ICON_SRC)).convert("RGB")
    half = ICON_SIDE // 2
    full = im.crop((ICON_CX - half, ICON_CY - half, ICON_CX + half, ICON_CY + half))
    inner = ICON_SIDE // 6  # centre two thirds = what an adaptive mask shows
    centre = full.crop((inner, inner, ICON_SIDE - inner, ICON_SIDE - inner))

    out = ROOT / "godot/assets/icon"
    out.mkdir(parents=True, exist_ok=True)
    lanczos = Image.Resampling.LANCZOS
    full.resize((432, 432), lanczos).save(out / "android_fg_432.png")
    Image.new("RGB", (432, 432), NAVY).save(out / "android_bg_432.png")
    centre.resize((192, 192), lanczos).save(out / "android_192.png")
    big = centre.resize((512, 512), lanczos)
    big.save(ROOT / "godot/icon.png")
    big.save(out / "nokjhok.ico", sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    store = ROOT / "store"
    store.mkdir(exist_ok=True)
    big.save(store / "play_icon_512.png")
    # Small previews to check by eye how it reads on a home screen.
    centre.resize((48, 48), lanczos).save(store / "icon_preview_48.png")


def cover() -> None:
    im = Image.open(find(COVER_SRC)).convert("RGB")
    # 4:3 picture -> 630:500: keep the full height, trim the sides evenly (a few px of racquet and bat).
    w = im.height * COVER_W // COVER_H
    left = (im.width - w) // 2
    crop = im.crop((left, 0, left + w, im.height))
    out = ROOT / "store/itch"
    lanczos = Image.Resampling.LANCZOS
    crop.resize((COVER_W, COVER_H), lanczos).save(out / "cover.png")
    crop.resize((COVER_W * 2, COVER_H * 2), lanczos).save(out / "cover_2x.png")


if __name__ == "__main__":
    icon()
    cover()
    print("icon + cover written")
