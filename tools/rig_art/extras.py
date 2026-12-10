"""
Extra rig parts that don't come from the parts sheet (run after build_rig.py; build_rig.py calls it itself):

    python tools/rig_art/extras.py hamza

Reads tools/rig_art/rigs/<id>/extras.json:
{
  "hands": {                                  # alternative hand drawings, swapped in by poses ("near_hand_skin")
    "sheet": "hands.jpg",                     # in tools/rig_art/rig_raw/<id>/
    "scale": 0.085,                           # sheet px -> texture px
    "skins": {
      "fist": {"piece": 1, "wrist": [x, y], "tip": [x, y]},      # sheet px; wrist = pivot, wrist->tip = bone
      "grip": {"piece": 4, "wrist": [..], "tip": [..],
               "stick": [[x, y], [x, y]],     # the painted stick's axis (front end, back end): the weapon's angle
               "erase": [[t0, t1], ...], "erase_width": 32}  # erase the stick along the axis (t in sheet px from
    }                                          #   the first stick point) where the weapon is drawn instead
  },
  "weapon": {                                  # a procedurally painted weapon, held in the near hand's "grip" skin
    "name": "pole", "kind": "bamboo", "front": 150, "back": 40, "width": 7, "color": [r, g, b], "tip": "thorns"
  }
}
Writes godot/assets/rigs/<id>/parts/hand_<skin>.png, parts/<weapon>.png, and adds to rig.json:
  "skins": {"hand": {"fist": {"texture": ..., "offset": [x, y], "length": l, "grip": [x, y], "grip_angle": deg}}}
  a weapon bone {"name": "pole", "parent": "near_hand", "rest_angle": deg, "weapon": true, ...}
Texture px, bone frame: the hand bone points +y (down) from the wrist; rest_angle turns the weapon (Godot sense,
clockwise on screen) so it lines up with the painted stick.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import cut as C  # noqa: E402

ROOT = HERE.parent.parent
RIGS = ROOT / "godot" / "assets" / "rigs"
INK = (24, 18, 20, 255)


def _rotate(img: Image.Image, pts: list, deg: float):
    """Rotate counter-clockwise on screen by deg (expand), moving the points along."""
    a = math.radians(deg)
    cx, cy = img.width / 2, img.height / 2
    out = img.rotate(deg, resample=Image.BICUBIC, expand=True)
    ncx, ncy = out.width / 2, out.height / 2
    moved = []
    for x, y in pts:
        dx, dy = x - cx, y - cy
        moved.append([ncx + dx * math.cos(a) + dy * math.sin(a), ncy - dx * math.sin(a) + dy * math.cos(a)])
    return out, moved


def _down_angle(p0, p1) -> float:
    return math.degrees(math.atan2(p1[1] - p0[1], p1[0] - p0[0])) - 90.0


def cut_skin(rgba: np.ndarray, spec: dict, scale: float):
    """One hand drawing: keyed piece, stick erased, rotated so wrist->tip points down, scaled.
    Returns (image, wrist, tip, stick points) in output texture px."""
    pieces = {p.n: p for p in C.find_pieces(rgba, min_frac=0.002)}
    p = pieces[int(spec["piece"])]
    x0, y0, x1, y1 = p.bbox
    crop = rgba[y0:y1, x0:x1].copy()
    pts = [spec["wrist"], spec["tip"]] + list(spec.get("stick", []))
    pts = [[float(x) - x0, float(y) - y0] for x, y in pts]
    # keep only this piece (a neighbour can poke into the bbox)
    solid = crop[..., 3] > 8
    from scipy import ndimage
    lab, _ = ndimage.label(ndimage.binary_dilation(solid, iterations=2))
    cy, cx = int(pts[0][1]), int(pts[0][0])
    keep = lab == lab[min(max(cy, 0), lab.shape[0] - 1), min(max(cx, 0), lab.shape[1] - 1)]
    crop[..., 3] *= keep
    if "stick" in spec and "erase" in spec:
        s0, s1 = np.array(pts[2]), np.array(pts[3])
        axis = (s1 - s0) / np.linalg.norm(s1 - s0)
        yy, xx = np.mgrid[0:crop.shape[0], 0:crop.shape[1]]
        rel = np.dstack([xx - s0[0], yy - s0[1]])
        t = rel @ axis
        d = np.abs(rel @ np.array([-axis[1], axis[0]]))
        w = float(spec.get("erase_width", 32))
        for t0, t1 in spec["erase"]:
            band = (d < w) & (t >= t0) & (t <= t1)
            crop[band, 3] = 0
    img = Image.fromarray(crop.clip(0, 255).astype(np.uint8), "RGBA")
    img, pts = _rotate(img, pts, _down_angle(pts[0], pts[1]))
    bbox = img.getbbox()
    img = img.crop(bbox)
    pts = [[x - bbox[0], y - bbox[1]] for x, y in pts]
    out = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.LANCZOS)
    pts = [[x * out.width / img.width, y * out.height / img.height] for x, y in pts]
    return out, pts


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
    skins: dict = {}
    grip = None
    if "hands" in spec:
        hs = spec["hands"]
        sheet = Image.open(HERE / "rig_raw" / rig_id / hs["sheet"])
        rgba, _ = C.key_sheet(sheet)
        for name, s in hs["skins"].items():
            img, pts = cut_skin(rgba, s, float(hs["scale"]))
            img.save(out_dir / "parts" / f"hand_{name}.png")
            wx, wy = pts[0]
            entry = {"texture": f"parts/hand_{name}.png", "offset": [round(-wx, 2), round(-wy, 2)],
                     "length": round(math.dist(pts[0], pts[1]), 2)}
            if len(pts) >= 4:
                s0, s1 = pts[2], pts[3]
                # where the stick crosses the hand: the stick point nearest the tip
                ax = np.array(s1) - np.array(s0)
                ax /= np.linalg.norm(ax)
                t = float(np.dot(np.array(pts[1]) - np.array(s0), ax))
                g = np.array(s0) + ax * t
                entry["grip"] = [round(g[0] - wx, 2), round(g[1] - wy, 2)]
                # the weapon's front points toward the first stick point ("stick": [front end, back end])
                ax = -ax
                # Godot rotation that turns +y (down) onto the stick axis, pointing to the front end
                entry["grip_angle"] = round(math.degrees(math.atan2(ax[1], ax[0])) - 90.0, 2)
                grip = entry
            skins[name] = entry
        rig["skins"] = {"hand": skins}
    if "weapon" in spec and grip is not None:
        ws = spec["weapon"]
        img, grip_y = paint_bamboo(ws)
        img.save(out_dir / "parts" / f"{ws['name']}.png")
        rig["bones"].append({
            "name": ws["name"], "parent": "near_hand", "position": grip["grip"], "length": float(ws["front"]),
            "offset": [round(-img.width / 2, 2), round(-grip_y, 2)], "tint": 1.0, "z": 24,
            "texture": f"parts/{ws['name']}.png", "rest_angle": grip["grip_angle"], "weapon": True,
            "back": float(ws["back"]),
        })
        rig["weapon"] = ws["name"]
    (out_dir / "rig.json").write_text(json.dumps(rig, indent=1))
    print(f"{rig_id}: extras -> {len(skins)} hand skins" + (f", weapon {spec['weapon']['name']}" if "weapon" in spec else ""))
    return True


if __name__ == "__main__":
    for a in sys.argv[1:]:
        apply(a)
