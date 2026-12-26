"""
Step 3 of the rig pipeline (docs/RIG_PLAN.md): assemble a fighter's parts into a Godot-ready rig.

    python tools/rig_art/build_rig.py bashir hamza     # or --all
    python tools/rig_art/build_rig.py --all --no-import

Needs cut.py and pivots.py done for the fighter. Writes
    godot/assets/rigs/<id>/parts/<bone>.png   each part, trimmed, rotated to its rest pose, at game scale (committed)
    godot/assets/rigs/<id>/portrait.png
    godot/assets/rigs/<id>/rig.json           bone tree, sprite offsets, draw order, moveset           (committed)
    tools/rig_art/rigs/<id>/_assembled.png    rest pose next to the reference, for checking            (git-ignored)

Rest pose = standing upright: every limb bone points straight down, head/chest/pelvis/foot stay as drawn.
Limb textures are pre-rotated so that in the rest pose every bone angle is 0, and poses are angle offsets.
All parts share one scale (the fighter's stats.height x supersample), times a part's optional "scale".
A cloth/prop part's optional "rotate" (degrees, counter-clockwise on screen) in pivots.json turns its texture
around its first point, e.g. 180 for a racquet drawn head-up that should stick out past the fingers.

rig.json (texture px; multiply by "scale" for world px; +y is down, the fighter faces +x):
{
  "id": "bashir", "moveset": "titan", "scale": 0.5, "height": 130, "far_tint": 0.7,
  "bones": [                       # parents always come before their children
    {"name": "pelvis", "parent": "", "position": [x, y],   # root: relative to the feet point on the ground
     "length": 120.0, "texture": "parts/pelvis.png", "offset": [-px, -py], "z": 10, "tint": 1.0},
    {"name": "near_thigh", "parent": "pelvis", "position": [hip_x, hip_y], ...},
    ...
  ]
}
"texture": null for a bone without art (pelvis = "none"). Far limbs reuse the near textures with "tint" < 1.
"""
from __future__ import annotations

import argparse
import json
import math
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import cut as C  # noqa: E402
import pivots as PV  # noqa: E402
import rig_prompts as R  # noqa: E402

GODOT = R.ROOT / "godot"
OUT_ROOT = GODOT / "assets" / f"rigs{R.SUFFIX}"
CHAR_DATA = GODOT / "data" / "characters"
SUPERSAMPLE = 2 if R.ART == "v1" else 4     # texture px per world px; 2 is soft on a phone (up to ~3 screen px)
DEFAULT_HEIGHT = 120          # world px, for roster fighters whose moveset isn't chosen yet
FAR_TINT = 0.7
POINT_DOWN = ("upper_arm", "forearm", "hand", "thigh", "shin")   # rotated so the bone points straight down

ARM, LEG = ("upper_arm", "forearm", "hand"), ("thigh", "shin", "foot")
# Draw order. Far limbs behind the body, near limbs in front; within a limb the parent covers the child's joint.
Z = {
    "far_hand": 1, "far_forearm": 2, "far_upper_arm": 3,
    "far_foot": 4, "far_shin": 5, "far_thigh": 6,
    "pelvis": 10,
    "near_foot": 12, "near_shin": 13, "near_thigh": 14,
    "chest": 20,
    "near_hand": 25, "near_forearm": 26, "near_upper_arm": 27,
    "head": 30,
}


def default_z(name: str, parent: str) -> int:
    """Cloth and props. Override with "z" in pivots.json."""
    if "back" in name or "mugdar" in name:
        return 0                                    # back panels, things carried on the back
    if parent == "head":
        return 31 if "front" in name else 8         # front braid over the head; braids/tails hang behind the body
    if parent == "hand":
        return 24                                   # held: just under the near hand
    if parent == "chest":
        return 22                                   # shawls over the chest, under the near arm
    return 16                                       # hems, skirts, sashes: over the legs, under the chest


# ------------------------------------------------------------------ geometry

def rotate_part(img: Image.Image, pts: list, angle_deg: float):
    """Rotate counter-clockwise (as seen on screen) by angle_deg with expand; return image and moved points."""
    if abs(angle_deg) < 1e-6:
        return img, [list(map(float, p)) for p in pts]
    a = math.radians(angle_deg)
    cx, cy = img.width / 2, img.height / 2
    out = img.rotate(angle_deg, resample=Image.BICUBIC, expand=True)
    ncx, ncy = out.width / 2, out.height / 2
    moved = []
    for x, y in pts:
        dx, dy = x - cx, y - cy
        moved.append([ncx + dx * math.cos(a) + dy * math.sin(a), ncy - dx * math.sin(a) + dy * math.cos(a)])
    return out, moved


def down_angle(p0, p1) -> float:
    """CCW screen rotation that turns the vector p0->p1 to point straight down."""
    return math.degrees(math.atan2(p1[1] - p0[1], p1[0] - p0[0])) - 90.0


def prepared_part(part: str, entry: dict, piece_dir: Path, k: float):
    """Trimmed, cropped, rotated (limbs) and scaled image of one part, plus its points in that image."""
    rgba = PV.part_image(part, entry, piece_dir)
    img = Image.fromarray(rgba.clip(0, 255).astype(np.uint8), "RGBA")
    bbox = img.getbbox() or (0, 0, img.width, img.height)
    img = img.crop(bbox)
    pts = [[x - bbox[0], y - bbox[1]] for x, y in entry["points"]]
    if part in POINT_DOWN and len(pts) >= 2:
        img, pts = rotate_part(img, pts, down_angle(pts[0], pts[-1]))
        bbox = img.getbbox() or (0, 0, img.width, img.height)
        img = img.crop(bbox)
        pts = [[x - bbox[0], y - bbox[1]] for x, y in pts]
    if part not in POINT_DOWN and abs(float(entry.get("rotate", 0.0))) > 1e-6:
        img, pts = rotate_part(img, pts, float(entry["rotate"]))
        bbox = img.getbbox() or (0, 0, img.width, img.height)
        img = img.crop(bbox)
        pts = [[x - bbox[0], y - bbox[1]] for x, y in pts]
    sx = k * float(entry.get("scale_x", entry.get("scale", 1.0)))
    k = k * float(entry.get("scale", 1.0))
    if abs(k - 1) > 1e-6 or abs(sx - 1) > 1e-6:
        w, h = max(1, round(img.width * sx)), max(1, round(img.height * k))
        kx, ky = w / img.width, h / img.height
        img = img.resize((w, h), Image.LANCZOS)
        pts = [[x * kx, y * ky] for x, y in pts]
    return img, pts


def parent_anchor(parent: str, name: str, parts: dict) -> list[float]:
    """Where on the parent bone (relative to its origin) a cloth/prop piece hangs."""
    if parent == "pelvis" or parent not in parts:
        return [0.0, 0.0]                                       # the waist (also when there is no pelvis art)
    img, pts = parts[parent]
    o = pts[0]
    if parent == "chest":
        j = 2 if ("back" in name or "mugdar" in name) else 1     # carried on the back: shoulder; shawls: neck
        return [pts[j][0] - o[0], pts[j][1] - o[1]]
    if parent == "hand":
        return [(pts[-1][0] - o[0]) * 0.45, (pts[-1][1] - o[1]) * 0.45]   # the grip, mid-hand
    if parent == "head":
        bb = img.getbbox() or (0, 0, img.width, img.height)    # back of the head (faces +x)
        return [bb[0] + 0.25 * (bb[2] - bb[0]) - o[0], bb[1] + 0.4 * (bb[3] - bb[1]) - o[1]]
    return [pts[-1][0] - o[0], pts[-1][1] - o[1]]


def assemble(pivots: dict, labels: dict, piece_dir: Path, k: float) -> tuple[list[dict], dict]:
    """Bones in the rest pose (positions relative to the parent bone origin) and their prepared images."""
    parts = {p: prepared_part(p, e, piece_dir, k) for p, e in pivots.items()}
    bones: list[dict] = []

    def rel(part: str, idx: int) -> list[float]:
        _, pts = parts[part]
        return [pts[idx][0] - pts[0][0], pts[idx][1] - pts[0][1]]

    def add(name, parent, position, part):
        img, pts = parts[part] if part else (None, None)
        length = math.dist(pts[0], pts[-1]) if pts and len(pts) > 1 else 0.0
        bones.append({"name": name, "parent": parent, "position": [round(v, 2) for v in position],
                      "length": round(length, 2), "part": part,
                      "offset": [round(-pts[0][0], 2), round(-pts[0][1], 2)] if pts else [0, 0]})

    has_pelvis = labels.get("pelvis") != "none" and "pelvis" in parts
    add("pelvis", "", [0, 0], "pelvis" if has_pelvis else None)
    add("chest", "pelvis", [0, 0], "chest")
    if has_pelvis:
        hip = rel("pelvis", 1)
    else:   # no pelvis art (a hem covers it): hips a little below the waist
        hip = [0.0, 0.35 * math.dist(parts["chest"][1][0], parts["chest"][1][1])]
    add("head", "chest", rel("chest", 1), "head")
    for side in ("near", "far"):
        add(f"{side}_upper_arm", "chest", rel("chest", 2), "upper_arm")
        add(f"{side}_forearm", f"{side}_upper_arm", rel("upper_arm", -1), "forearm")
        add(f"{side}_hand", f"{side}_forearm", rel("forearm", -1), "hand")
        add(f"{side}_thigh", "pelvis", hip, "thigh")
        add(f"{side}_shin", f"{side}_thigh", rel("thigh", -1), "shin")
        add(f"{side}_foot", f"{side}_shin", rel("shin", -1), "foot")
    for name, e in pivots.items():
        if name in PV.POINTS:
            continue
        parent = e.get("parent", PV.default_parent(name))
        bone_parent = f"near_{parent}" if parent in ARM + LEG else parent
        anchor = parent_anchor(parent, name, parts)
        if "at" in e and parent in parts:       # a point on the parent's piece (head, chest, pelvis: never rotated)
            pe = pivots[parent]
            ky = k * float(pe.get("scale", 1.0))
            kx = k * float(pe.get("scale_x", pe.get("scale", 1.0)))
            anchor = [(e["at"][0] - pe["points"][0][0]) * kx, (e["at"][1] - pe["points"][0][1]) * ky]
        add(name, bone_parent, anchor, name)
    for b in bones:
        b["tint"] = FAR_TINT if b["name"].startswith("far_") else 1.0
        own = pivots.get(b["part"] or "", {}).get("z")
        b["z"] = own if own is not None and b["part"] == b["name"] else Z.get(b["name"], pivots.get(b["name"], {}).get("z", default_z(b["name"], pivots.get(b["name"], {}).get("parent", ""))))
    return bones, parts


def world_positions(bones: list[dict]) -> dict[str, tuple[float, float]]:
    """Bone origins in the rest pose (all angles 0, so positions just add up)."""
    pos: dict[str, tuple[float, float]] = {}
    for b in bones:
        px, py = pos.get(b["parent"], (0.0, 0.0))
        pos[b["name"]] = (px + b["position"][0], py + b["position"][1])
    return pos


def body_bbox(bones: list[dict], parts: dict, only_body: bool = True):
    pos = world_positions(bones)
    xs, ys = [], []
    for b in bones:
        if not b["part"] or (only_body and b["part"] not in PV.POINTS):
            continue
        img, _ = parts[b["part"]]
        x0, y0 = pos[b["name"]][0] + b["offset"][0], pos[b["name"]][1] + b["offset"][1]
        xs += [x0, x0 + img.width]
        ys += [y0, y0 + img.height]
    return min(xs), min(ys), max(xs), max(ys)


def foot_ground(bones, parts) -> float:
    """Lowest opaque point of the near foot: the ground line."""
    pos = world_positions(bones)
    b = next(b for b in bones if b["name"] == "near_foot")
    img, _ = parts["foot"]
    return pos["near_foot"][1] + b["offset"][1] + (img.getbbox() or (0, 0, 0, img.height))[3]


def build(pivots: dict, labels: dict, piece_dir: Path, height_world: float):
    """Two passes: measure the assembled standing height, then build at the right scale."""
    bones, parts = assemble(pivots, labels, piece_dir, 1.0)
    _, top, _, _ = body_bbox(bones, parts)
    h = foot_ground(bones, parts) - top
    k = height_world * SUPERSAMPLE / h
    bones, parts = assemble(pivots, labels, piece_dir, k)
    ground = foot_ground(bones, parts)
    bones[0]["position"] = [0.0, round(-ground, 2)]     # root: feet on y = 0, pelvis above
    return bones, parts, k


# ------------------------------------------------------------------ rendering

def render_rest(bones: list[dict], parts: dict, show_joints: bool = True) -> Image.Image:
    pos = world_positions(bones)
    x0, y0, x1, y1 = body_bbox(bones, parts, only_body=False)
    pad = 20
    canvas = Image.new("RGBA", (int(x1 - x0) + 2 * pad, int(y1 - y0) + 2 * pad), (0, 0, 0, 0))
    for b in sorted(bones, key=lambda b: b["z"]):
        if not b["part"]:
            continue
        img, _ = parts[b["part"]]
        if b["tint"] < 1:
            a = np.asarray(img).astype(np.float32)
            a[..., :3] *= b["tint"]
            img = Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")
        canvas.alpha_composite(img, (int(round(pos[b["name"]][0] + b["offset"][0] - x0 + pad)),
                                     int(round(pos[b["name"]][1] + b["offset"][1] - y0 + pad))))
    if show_joints:
        d = ImageDraw.Draw(canvas)
        for b in bones:
            if b["name"].startswith("far_"):
                continue
            x, y = pos[b["name"]][0] - x0 + pad, pos[b["name"]][1] - y0 + pad
            d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(255, 230, 0, 255), outline=(0, 0, 0, 255))
    return canvas


def side_by_side(rest: Image.Image, reference: Path | None, h: int = 900) -> Image.Image:
    ims = [rest]
    if reference and reference.exists():
        rgba, _ = C.key_sheet(Image.open(reference))
        ref = Image.fromarray(rgba.clip(0, 255).astype(np.uint8), "RGBA")
        ims.append(ref.crop(ref.getbbox()))
    scaled = [im.resize((max(1, round(im.width * h / im.height)), h), Image.LANCZOS) for im in ims]
    out = Image.new("RGB", (sum(s.width for s in scaled) + 40 * len(scaled), h + 40), (90, 90, 96))
    x = 20
    for s in scaled:
        out.paste(s, (x, 20), s)
        x += s.width + 40
    return out


def make_portrait(path: Path, size: int = 256) -> Image.Image:
    rgba, _ = C.key_sheet(Image.open(path))
    img = Image.fromarray(rgba.clip(0, 255).astype(np.uint8), "RGBA")
    sub = img.crop(img.getbbox())
    side = max(sub.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(sub, ((side - sub.width) // 2, side - sub.height))
    return sq.resize((size, size), Image.LANCZOS)


# ------------------------------------------------------------------ command

def fighter_height(f: R.Fighter) -> float:
    if f.moveset:
        data = json.loads((CHAR_DATA / f"{f.moveset}.json").read_text())
        return float(data["stats"]["height"])
    return float(DEFAULT_HEIGHT)


def build_fighter(roster: dict, f: R.Fighter, out_root: Path = OUT_ROOT) -> bool:
    rig_dir = C.RIGS / f.id
    piece_dir = rig_dir / "_pieces"
    lpath, ppath = rig_dir / "labels.toml", rig_dir / "pivots.json"
    if not (piece_dir.exists() and lpath.exists() and ppath.exists()):
        print(f"{f.id}: run cut.py and pivots.py first")
        return False
    import tomllib
    labels = tomllib.loads(lpath.read_text())
    pivots = json.loads(ppath.read_text())["parts"]
    for held in set(R.load_weapons()[1]) & set(pivots):      # a weapon on the sheet: weapon.py's job, not the rig's
        del pivots[held]
        labels.pop(held, None)
    problems = PV.validate_pivots(pivots, labels)
    if problems:
        print(f"{f.id}: pivots incomplete: " + "; ".join(problems))
        return False
    height = fighter_height(f)
    bones, parts, k = build(pivots, labels, piece_dir, height)

    out = out_root / f.id
    if (out / "parts").exists():
        shutil.rmtree(out / "parts")
    (out / "parts").mkdir(parents=True)
    for part, (img, _) in parts.items():
        img.save(out / "parts" / f"{part}.png")
    portrait = R.raw_file(f, "portrait")
    if portrait.exists():
        make_portrait(portrait).save(out / "portrait.png")
    rig = {
        "id": f.id, "name": f.name, "moveset": f.moveset, "scale": 1.0 / SUPERSAMPLE, "height": height,
        "far_tint": FAR_TINT,
        "bones": [{k_: v for k_, v in b.items() if k_ != "part"} | {"texture": f"parts/{b['part']}.png" if b["part"] else None}
                  for b in bones],
    }
    if "turn" in pivots["chest"]:
        import turn_chest                               # imports this file, so not at the top
        turn_chest.add_turns(rig, pivots, piece_dir, k, out)
    (out / "rig.json").write_text(json.dumps(rig, indent=1))
    side_by_side(render_rest(bones, parts), R.raw_file(f, "reference")).save(rig_dir / "_assembled.png")
    print(f"{f.id}: {len(bones)} bones, sheet scale {k:.3f}, height {height:.0f} -> {C._rel(out)}/rig.json, "
          f"check {C._rel(rig_dir / '_assembled.png')}")
    return True


def godot_import() -> None:
    if shutil.which("godot") is None:
        print("godot not on PATH: run `godot --headless --path godot --import` yourself")
        return
    print("importing into Godot ...")
    subprocess.run(["godot", "--headless", "--path", str(GODOT), "--import"], check=False,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--no-import", action="store_true", help="skip the Godot re-import")
    a = ap.parse_args(argv)
    roster = R.load_roster()
    by_id = {f.id: f for f in R.rig_fighters(roster)}
    ids = list(by_id) if a.all else a.ids
    if not ids:
        ap.error("give fighter ids or --all")
    built = [i for i in ids if build_fighter(roster, by_id[i])]
    if built and not a.no_import:
        godot_import()
    return 0


if __name__ == "__main__":
    sys.exit(main())
