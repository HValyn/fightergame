"""Text cards for the trailer (scripts/make_trailer.sh): 1920x1080 PNGs in the given folder.

    conda run -n pygame python tools/trailer/cards.py OUT_DIR

Navy and gold like the app icon; the end card is the six on the rooftop (the itch.io cover picture) with the
name and "free" line over a dark band. Edit CARDS to change the words.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "godot/assets/fonts/NotoSans-CondensedBlack.ttf"
FONT_BODY = ROOT / "godot/assets/fonts/NotoSans-Bold.ttf"
COVER = next((ROOT / "inbox/gemini/2026-12-15").glob("Fighters_posing_on_Lahore_rooftop_*.jpg"))
W, H = 1920, 1080
NAVY = (27, 31, 77)
GOLD = (245, 196, 66)
WHITE = (250, 246, 236)

# name -> (big line, small line)
CARDS = {
    "card_six": ("SIX FIGHTERS. SIX CITIES.", "From modern Pakistan"),
    "card_easy": ("ONE BUTTON COMBOS", "Easy to pick up, on phone or PC"),
    "card_story": ("A STORY FOR EVERY FIGHTER", "And one crooked TV tournament"),
}


def centred(d: ImageDraw.ImageDraw, y: int, text: str, font: ImageFont.FreeTypeFont, fill) -> None:
    w = d.textlength(text, font=font)
    d.text(((W - w) / 2, y), text, font=font, fill=fill)


def card(out: Path, big: str, small: str) -> None:
    im = Image.new("RGB", (W, H), NAVY)
    d = ImageDraw.Draw(im)
    d.rectangle((60, 60, W - 60, H - 60), outline=GOLD, width=4)
    centred(d, 400, big, ImageFont.truetype(str(FONT), 130), GOLD)
    centred(d, 590, small, ImageFont.truetype(str(FONT_BODY), 60), WHITE)
    im.save(out)


def end_card(out: Path) -> None:
    src = Image.open(COVER).convert("RGB")
    h = src.width * H // W                     # 16:9 crop of the 4:3 picture, keeping the bottom (the six)
    src = src.crop((0, src.height - h, src.width, src.height)).resize((W, H), Image.Resampling.LANCZOS)
    band = Image.new("RGBA", (W, 330), (15, 17, 45, 215))
    im = src.convert("RGBA")
    im.alpha_composite(band, (0, H - 330))
    d = ImageDraw.Draw(im)
    centred(d, H - 315, "NOK JHOK: ROOFTOP FIGHTERS", ImageFont.truetype(str(FONT), 120), GOLD)
    centred(d, H - 150, "Free on itch.io  ·  Android & PC  ·  No ads", ImageFont.truetype(str(FONT_BODY), 64), WHITE)
    im.convert("RGB").save(out)


def main() -> None:
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for name, (big, small) in CARDS.items():
        card(out / f"{name}.png", big, small)
    end_card(out / "card_end.png")
    print("cards ->", out)


if __name__ == "__main__":
    main()
