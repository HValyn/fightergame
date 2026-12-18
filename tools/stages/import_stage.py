"""Turn a delivered stage painting into a game stage (godot/assets/stages/<id>/).

    conda run -n pygame python tools/stages/import_stage.py [--preview out.png]

The world is 1200x700 with the floor at FT.GROUND_Y = 550 (78.6 % down). For each stage we pick the source row
where the fighters' feet should be (`feet_y`, on the floor, not against the back wall) and crop the largest
1200:700 window that puts that row at 78.6 % and keeps the right edge (`anchor`) in view. The crop is resized
to 2x (2400x1400) so it stays sharp when the camera zooms in. --preview draws the ground line for checking.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
W, H, GROUND_Y = 1200, 700, 550
SCALE = 2

STAGES = {
    "lahore_rooftop": {
        "name": "Lahore Rooftop",
        "source": ROOT / "inbox/gemini/2026-12-10/art/stage_lahore_rooftop.jpg",
        "feet_y": 622,          # a little in front of the back parapet
        "anchor": "right",      # keep the mosque
    },
    # Gemini's Karachi matches the Lahore painting's style; ChatGPT's (inbox/chatgpt/...) is the alternative.
    "karachi_street": {
        "name": "Karachi Street",
        "source": ROOT / "inbox/gemini/2026-12-10/art/stage_karachi_street.jpg",
        "feet_y": 622,          # on the road, a little in front of the kerb
        "anchor": "center",
    },
    # ChatGPT's Gwadar: a clean, flat beach in front; Gemini's has crates and oars where fighters would stand.
    "gwadar_coast": {
        "name": "Gwadar Coast",
        "source": ROOT / "inbox/chatgpt/2026-12-10/art/stage_gwadar_coast.png",
        "feet_y": 772,          # the flat wet sand, near its back edge
        "anchor": "center",
    },
    # 2026-12-15, Gemini, from docs/archive/PROMPTS_STAGES_MUSIC.md: a home stage for Bashir, Ali and Palwasha
    "gujranwala_akhara": {
        "name": "Gujranwala Akhara",
        "source": ROOT / "inbox/gemini/2026-12-15/Wrestling_arena_at_sunrise_af371cae_2K.jpg",
        "feet_y": 1240,         # the raked clay, in front of the wall (higher = more tree and sky in view)
        "anchor": "center",
    },
    "quetta_hanna_lake": {
        "name": "Hanna Lake, Quetta",
        "source": ROOT / "inbox/gemini/2026-12-15/Hanna_Lake_stone_terrace_landscape_a45e240d_2K.jpg",
        "feet_y": 1240,         # the stone terrace, in front of the railing
        "anchor": "center",
    },
    "peshawar_bazaar": {
        "name": "Qissa Khwani, Peshawar",
        "source": ROOT / "inbox/gemini/2026-12-15/Bazaar_street_painting_for_game_dd6d614b_2K.jpg",
        "feet_y": 1310,         # the brick street, in front of the kerb
        "anchor": "center",
    },
    # 2026-12-15, story mode finale (docs/STORY.md): Seth Jalal's TV studio
    "jalal_studio": {
        "name": "The Grand Mela Studio",
        "source": ROOT / "inbox/gemini/2026-12-15/Fighting_tournament_stage_in_studio_50f97212_2K.jpg",
        "feet_y": 1262,         # the black stage floor just in front of the screens (lower = lights cut off)
        "anchor": "center",
    },
}


def crop_box(src_w: int, src_h: int, feet_y: float, anchor: str) -> tuple[int, int, int, int]:
    g = GROUND_Y / H
    # bottom of the crop = bottom of the image; top chosen so feet_y lands at g
    top = (feet_y - g * src_h) / (1 - g)
    top = max(0.0, top)
    ch = src_h - top
    cw = ch * W / H
    if cw > src_w:          # too wide: shrink from the bottom instead
        cw = src_w
        ch = cw * H / W
        top = feet_y - g * ch
    left = src_w - cw if anchor == "right" else (0 if anchor == "left" else (src_w - cw) / 2)
    return round(left), round(top), round(left + cw), round(top + ch)


def main(argv: list[str]) -> None:
    preview = Path(argv[argv.index("--preview") + 1]) if "--preview" in argv else None
    for sid, s in STAGES.items():
        img = Image.open(s["source"]).convert("RGB")
        box = crop_box(img.width, img.height, s["feet_y"], s["anchor"])
        out = img.crop(box).resize((W * SCALE, H * SCALE), Image.LANCZOS)
        d = ROOT / "godot/assets/stages" / sid
        d.mkdir(parents=True, exist_ok=True)
        out.save(d / "background.png", optimize=True)
        manifest = {"name": s["name"], "layers": [{"image": "background.png", "parallax": 0.0}]}
        (d / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        print(f"{sid}: crop {box} of {img.width}x{img.height} -> {out.width}x{out.height}")
        if preview:
            p = out.copy()
            ImageDraw.Draw(p).line([(0, GROUND_Y * SCALE), (W * SCALE, GROUND_Y * SCALE)], fill=(255, 0, 0), width=4)
            p.resize((W, H)).save(preview.with_name(f"{preview.stem}_{sid}.png"))


if __name__ == "__main__":
    main(sys.argv[1:])
