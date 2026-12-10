"""
Extra rig parts that don't come from the parts sheet (run after build_rig.py; build_rig.py calls it itself):

    python tools/rig_art/extras.py hamza

Reads tools/rig_art/rigs/<id>/extras.json:
{
  "weapon": {"name": "pole", "kind": "bamboo", "front": 126, "back": 46, "width": 7, "color": [r, g, b],
             "tip": "thorns", "grip_along": 0.5}
}
A procedurally painted weapon (texture px; front/back = length in front of / behind the grip), added to rig.json as
a bone {"name": "pole", "parent": "near_hand", "rest_angle": -90, "weapon": true, "back": ...} held halfway down
the near hand. Poses aim it with "pole_aim" (see godot/data/poses/hamza.json).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent

ROOT = HERE.parent.parent
RIGS = ROOT / "godot" / "assets" / "rigs"
INK = (24, 18, 20, 255)


def paint_bamboo(spec: dict) -> tuple[Image.Image, float]:
    """A bamboo pole pointing down (+y), grip at `back` px from the top. Painted at 4x, then reduced.
    Returns the image and the grip's y in it."""
    ss = 4
    front, back, width = float(spec["front"]), float(spec["back"]), float(spec["width"])
    tip_len = 26.0 if spec.get("tip") == "thorns" else 0.0
    pad = 3
    W = int((width + 2 * pad + (22 if tip_len else 0)) * ss)
    H = int((front + back + tip_len + 2 * pad) * ss)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = W / 2
    top, bot = pad * ss, (pad + back + front) * ss
    base = tuple(spec.get("color", [176, 128, 84]))
    dark = tuple(int(c * 0.62) for c in base)
    light = tuple(min(255, int(c * 1.22 + 18)) for c in base)
    hw = width * ss / 2
    ink = 1.6 * ss
    # thorny twig bunch tied at the tip (kite catcher's jhaar), drawn first so the pole's ink covers its root
    if tip_len:
        rng = np.random.default_rng(7)
        root = bot - 4 * ss
        for k in range(9):
            ang = math.radians(-38 + k * 9.5 + rng.uniform(-4, 4))
            ln = (tip_len * rng.uniform(0.65, 1.0)) * ss
            ex, ey = cx + math.sin(ang) * ln, root + math.cos(ang) * ln
            d.line([(cx, root), (ex, ey)], fill=INK, width=int(2.4 * ss))
            d.line([(cx, root), (ex, ey)], fill=(92, 64, 40, 255), width=int(1.1 * ss))
            for j in (0.45, 0.75):                       # thorns
                tx, ty = cx + math.sin(ang) * ln * j, root + math.cos(ang) * ln * j
                side = 1 if k % 2 else -1
                d.line([(tx, ty), (tx + side * 2.2 * ss, ty + 0.8 * ss)], fill=INK, width=int(0.9 * ss))
        # the twine wrap that ties the bunch on
        d.rounded_rectangle([cx - hw - 1.2 * ss, root - 7 * ss, cx + hw + 1.2 * ss, root + 1.5 * ss],
                            radius=1.5 * ss, fill=INK)
        d.rounded_rectangle([cx - hw - 0.4 * ss, root - 6.2 * ss, cx + hw + 0.4 * ss, root + 0.7 * ss],
                            radius=1.2 * ss, fill=(214, 60, 52, 255))
        for yy in np.arange(root - 5.6 * ss, root + 0.5 * ss, 1.6 * ss):
            d.line([(cx - hw, yy), (cx + hw, yy + 0.8 * ss)], fill=(140, 30, 30, 255), width=int(0.5 * ss))
    # the cane: ink, body, a lit edge and a shaded edge
    d.rounded_rectangle([cx - hw - ink, top - ink, cx + hw + ink, bot - 6 * ss + ink], radius=hw, fill=INK)
    d.rounded_rectangle([cx - hw, top, cx + hw, bot - 6 * ss], radius=hw * 0.8, fill=base + (255,))
    d.rectangle([cx - hw * 0.55, top + hw, cx - hw * 0.15, bot - 6 * ss - hw], fill=light + (255,))
    d.rectangle([cx + hw * 0.35, top + hw, cx + hw * 0.85, bot - 6 * ss - hw], fill=dark + (255,))
    # nodes every ~28 px, slightly uneven like real cane
    y = top + 14 * ss
    rng = np.random.default_rng(3)
    while y < bot - 14 * ss:
        d.line([(cx - hw - ink * 0.6, y), (cx + hw + ink * 0.6, y)], fill=INK, width=int(1.3 * ss))
        d.line([(cx - hw * 0.7, y + 1.2 * ss), (cx + hw * 0.5, y + 1.2 * ss)], fill=light + (255,), width=int(0.7 * ss))
        y += rng.uniform(25, 31) * ss
    # a strip of kite paper still caught in the thorns
    if tip_len:
        px, py = cx + 4 * ss, bot + 9 * ss
        tri = [(px, py), (px + 9 * ss, py + 5 * ss), (px + 2 * ss, py + 13 * ss)]
        d.polygon(tri, fill=(236, 64, 140, 255), outline=INK, width=int(1.0 * ss))
        d.line([tri[0], tri[2]], fill=(255, 214, 60, 255), width=int(1.2 * ss))
    out = im.resize((W // ss, H // ss), Image.LANCZOS)
    return out, float(pad + back)


def apply(rig_id: str) -> bool:
    spec_path = HERE / "rigs" / rig_id / "extras.json"
    out_dir = RIGS / rig_id
    if not spec_path.exists() or not (out_dir / "rig.json").exists():
        return False
    spec = json.loads(spec_path.read_text())
    rig = json.loads((out_dir / "rig.json").read_text())
    rig["bones"] = [b for b in rig["bones"] if not b.get("weapon")]
    hand = next(b for b in rig["bones"] if b["name"] == "near_hand")
    if "weapon" in spec:
        ws = spec["weapon"]
        img, grip_y = paint_bamboo(ws)
        img.save(out_dir / "parts" / f"{ws['name']}.png")
        rig["bones"].append({
            # held across the palm, halfway down the hand, at right angles to it (pointing forward when the hand
            # hangs down); poses aim it with "pole_aim" and the hand turns with it
            "name": ws["name"], "parent": "near_hand",
            "position": [0.0, round(float(hand["length"]) * float(ws.get("grip_along", 0.5)), 2)],
            "length": float(ws["front"]), "offset": [round(-img.width / 2, 2), round(-grip_y, 2)], "tint": 1.0,
            "z": 24, "texture": f"parts/{ws['name']}.png", "rest_angle": -90.0, "weapon": True,
            "back": float(ws["back"]),
        })
        rig["weapon"] = ws["name"]
    (out_dir / "rig.json").write_text(json.dumps(rig, indent=1))
    print(f"{rig_id}: extras -> weapon {spec['weapon']['name']}" if "weapon" in spec else f"{rig_id}: no extras")
    return True


if __name__ == "__main__":
    for a in sys.argv[1:]:
        apply(a)
