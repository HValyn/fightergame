"""
Step 2 of the rig pipeline (docs/RIG_PLAN.md): click the joint points on each labelled piece.

    python tools/rig_art/pivots.py bashir              # click every part that has no pivots yet
    python tools/rig_art/pivots.py bashir --part shin  # redo some parts
    python tools/rig_art/pivots.py bashir --redo       # redo everything
    python tools/rig_art/pivots.py bashir --preview    # only re-render _pivots_preview.png

Needs `cut.py <id>` first (pieces + a valid labels.toml).

In the window: left-click the points in the order the title asks, ALWAYS the centre of a joint
(the middle of the round shoulder/elbow/knee cap). Right-click or Backspace removes the last point.
Enter skips the part. Closing the window stops and keeps what was clicked so far.

Writes
    rigs/<id>/pivots.json           part -> piece number, clicked points (piece-local px), parent   (committed)
                                    optional per part: "scale" (when Flow drew a part too small/big),
                                    "parent" for cloth/props (edit to re-attach),
                                    "scale_x" (width, when it differs from the length), "z" (draw order),
                                    "at" (cloth: the point on the parent's piece it hangs from),
                                    "trim_end": false (a wide sleeve may hang past the elbow),
                                    "fixes" (repairs to the drawing, see apply_fixes)
    rigs/<id>/_pivots_preview.png   every part trimmed to its joints, pivots drawn                  (git-ignored)

Limb parts are trimmed to the span between their first and last joint, with a round cap at each joint.
That is what makes fused pieces work: thigh = 10, shin = 10 is one leg cut at the knee you clicked.
"""
from __future__ import annotations

import argparse
import json
import sys
import tomllib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import cut as C  # noqa: E402
import rig_prompts as R  # noqa: E402

# What to click on each skeleton part, in order. The first point is where the part hangs from its parent.
POINTS: dict[str, list[str]] = {
    "pelvis": ["waist (where the chest sits)", "hip joint centre"],
    "chest": ["waist", "neck base", "shoulder joint centre"],
    "head": ["neck base"],
    "upper_arm": ["shoulder centre", "elbow centre"],
    "forearm": ["elbow centre", "wrist"],
    "hand": ["wrist", "fingertips"],
    "thigh": ["hip centre", "knee centre"],
    "shin": ["knee centre", "ankle"],
    "foot": ["ankle", "toe tip"],
}
EXTRA_POINTS = ["attach point (where it hangs from the body)"]
TRIM_BOTH = ("upper_arm", "forearm", "thigh", "shin")   # cut at both joints
TRIM_START = ("hand", "foot")                           # cut at the wrist / ankle only

# Default parent bone for cloth and props, by keyword in the name. Edit pivots.json to change one.
PARENT_KEYWORDS = [
    (("sash", "waist", "hip"), "pelvis"),       # first: "dupatta_sash" is worn at the waist
    (("braid", "ponytail", "turban", "head"), "head"),
    (("racquet", "staff", "stick", "lathi"), "hand"),
    (("shawl", "chadar", "dupatta", "patu", "jacket_tails", "mugdar", "on_back"), "chest"),
]


def default_parent(name: str) -> str:
    for words, parent in PARENT_KEYWORDS:
        if any(w in name for w in words):
            return parent
    return "pelvis"   # hems, skirts, shalwar, sashes, things on the hip


# ------------------------------------------------------------------ what to click

def click_groups(labels: dict) -> list[dict]:
    """One group per piece: the parts on it and the points to click, joints shared between
    consecutive parts of a fused limb asked only once."""
    by_piece: dict[int, list[str]] = {}
    for part, num in labels.items():
        if isinstance(num, int) and not isinstance(num, bool) and num > 0:
            by_piece.setdefault(num, []).append(part)
    groups = []
    for num, parts in by_piece.items():
        chain = next((c for c in C.LIMB_CHAINS if all(p in c for p in parts)), None)
        if chain and len(parts) > 1:
            parts = sorted(parts, key=chain.index)
        prompts, spans = [], {}
        for i, p in enumerate(parts):
            names = POINTS.get(p, EXTRA_POINTS)
            joined = (chain and i > 0 and chain.index(p) == chain.index(parts[i - 1]) + 1)
            start = len(prompts) - 1 if joined else len(prompts)
            prompts += [f"{p}: {n}" for n in (names[1:] if joined else names)]
            spans[p] = list(range(start, start + len(names)))
        groups.append({"piece": num, "parts": parts, "prompts": prompts, "spans": spans})
    return groups


def group_entries(g: dict, pts: list[tuple[float, float]]) -> dict[str, dict]:
    out = {}
    for p in g["parts"]:
        e = {"piece": g["piece"], "points": [[round(pts[i][0], 1), round(pts[i][1], 1)] for i in g["spans"][p]]}
        if p not in POINTS:
            e["parent"] = default_parent(p)
        out[p] = e
    return out


def validate_pivots(pivots: dict, labels: dict) -> list[str]:
    errors = []
    for part, num in labels.items():
        if num == "none" or not num:
            continue
        e = pivots.get(part)
        if e is None:
            errors.append(f"{part}: no pivots yet")
            continue
        if e["piece"] != num:
            errors.append(f"{part}: clicked on piece {e['piece']} but labels.toml now says {num}; redo it")
        want = len(POINTS.get(part, EXTRA_POINTS))
        if len(e["points"]) != want:
            errors.append(f"{part}: {len(e['points'])} points, needs {want}")
    return errors


def line_coverage(alpha: np.ndarray, a, b, samples: int = 40) -> float:
    """Share of the straight line a->b that runs over the art (alpha >= 128)."""
    hits = 0
    for t in np.linspace(0, 1, samples):
        x, y = int(round(a[0] + (b[0] - a[0]) * t)), int(round(a[1] + (b[1] - a[1]) * t))
        hits += 0 <= y < alpha.shape[0] and 0 <= x < alpha.shape[1] and alpha[y, x] >= 128
    return hits / samples


def check_pivots(pivots: dict, piece_dir: Path) -> list[str]:
    """Likely click mistakes. Warnings only: odd art can trip them legitimately."""
    out = []
    P = {k: v["points"] for k, v in pivots.items()}
    for part, e in pivots.items():
        alpha = np.asarray(Image.open(piece_dir / f"{e['piece']}.png").convert("RGBA"))[..., 3]
        dist = ndimage.distance_transform_edt(alpha < 128)
        for k, (x, y) in enumerate(e["points"]):
            xi, yi = int(round(x)), int(round(y))
            if not (0 <= xi < alpha.shape[1] and 0 <= yi < alpha.shape[0]) or dist[yi, xi] > 12:
                out.append(f"{part}: point {k + 1} is off the art")
        if part in TRIM_BOTH and line_coverage(alpha, e["points"][0], e["points"][-1]) < 0.75:
            out.append(f"{part}: the line between its joints leaves the art: on a bent piece click the "
                       "elbow/knee at the bend")
    for part, i, j, why in (("thigh", 0, 1, "knee above the hip"), ("shin", 0, 1, "ankle above the knee"),
                            ("pelvis", 0, 1, "hip above the waist"), ("chest", 1, 0, "waist above the neck")):
        if part in P and P[part][j][1] <= P[part][i][1]:
            out.append(f"{part}: {why}: points clicked in the wrong order?")
    sc = {k: float(v.get("scale", 1.0)) for k, v in pivots.items()}

    def _len(part):   # bone length after the optional per-part scale
        pts = P[part]
        return sc[part] * float(np.hypot(pts[-1][0] - pts[0][0], pts[-1][1] - pts[0][1]))

    if all(p in P for p in ("upper_arm", "forearm")):
        r = _len("upper_arm") / max(_len("forearm"), 1)
        if not 0.6 <= r <= 1.7:
            out.append(f"upper_arm is {r:.1f}x the forearm: elbow in the wrong place?")
    if all(p in P for p in ("upper_arm", "forearm", "thigh", "shin")):
        r = (_len("upper_arm") + _len("forearm")) / max(_len("thigh") + _len("shin"), 1)
        if not 0.5 <= r <= 1.05:
            out.append(f"arm is {r:.2f}x the leg (expected 0.6-0.95): an elbow or wrist in the wrong place? If the "
                       'art itself is too small, add "scale" to the arm parts in pivots.json')
    return out


# ------------------------------------------------------------------ trimming

def joint_radius(alpha: np.ndarray, p, direction, max_r: int = 400) -> float:
    """Half the limb's width at joint p, measured across `direction`."""
    h, w = alpha.shape
    nx, ny = -direction[1], direction[0]
    ext = []
    for sgn in (1, -1):
        r = 0
        while r < max_r:
            x, y = int(round(p[0] + sgn * nx * (r + 1))), int(round(p[1] + sgn * ny * (r + 1)))
            if not (0 <= x < w and 0 <= y < h) or alpha[y, x] < 128:
                break
            r += 1
        ext.append(r)
    return max(4.0, (ext[0] + ext[1]) / 2)


def trim_limb(rgba: np.ndarray, start, end, cut_end: bool = True) -> np.ndarray:
    """Keep the part of the piece between the joints `start` and `end` (projected on the bone),
    plus a round cap at each joint. With cut_end=False (hand, foot) everything past `start` stays."""
    alpha = rgba[..., 3]
    s, e = np.asarray(start, float), np.asarray(end, float)
    v = e - s
    length = float(np.hypot(*v))
    if length < 1:
        return rgba.copy()
    d = v / length
    ys, xs = np.mgrid[0:alpha.shape[0], 0:alpha.shape[1]]
    proj = (xs - s[0]) * d[0] + (ys - s[1]) * d[1]
    side = np.abs(-(xs - s[0]) * d[1] + (ys - s[1]) * d[0])
    # Limb half-width from inside the span. Measured AT a joint of a bent fused piece, the line
    # across the bone runs along the other segment, so joint measurements are capped by this.
    inner = float(np.median([joint_radius(alpha, s + v * t, d) for t in (0.25, 0.5, 0.75)])) if cut_end \
        else joint_radius(alpha, s + d * min(length * 0.5, 40), d)
    r0 = min(joint_radius(alpha, s, d), 1.3 * inner)
    # sideways limit, so a piece bent at the joint doesn't keep a slab of the other segment
    keep = (proj >= 0) & (side <= 1.6 * max(inner, r0) + 6)
    if cut_end:
        keep &= proj <= length
    keep |= (xs - s[0]) ** 2 + (ys - s[1]) ** 2 <= r0 ** 2
    if cut_end:
        r1 = min(joint_radius(alpha, e, d), 1.3 * inner)
        keep |= (xs - e[0]) ** 2 + (ys - e[1]) ** 2 <= r1 ** 2
    solid = keep & (alpha >= 128)
    # a bent fused piece can leave islands on the far side of a joint: keep the bone's own component
    lab, n = ndimage.label(solid)
    if n > 1:
        mid = (s + (e - s) / 2) if cut_end else s
        on_bone = {int(lab[int(round(y)), int(round(x))])
                   for x, y in (s, mid, e) if 0 <= int(round(y)) < lab.shape[0] and 0 <= int(round(x)) < lab.shape[1]}
        on_bone.discard(0)
        if on_bone:
            solid = np.isin(lab, list(on_bone))
    grown = ndimage.binary_dilation(solid, iterations=2) & keep
    out = rgba.copy()
    out[..., 3] = np.where(grown, alpha, 0)
    return out


def apply_fixes(rgba: np.ndarray, fixes: list[dict]) -> np.ndarray:
    """Small repairs to a drawn piece, in piece-local px: {"erase": polygon} removes an area (a sleeve's dark
    opening, a doubled scarf), {"fill": polygon, "color": [r, g, b]} paints one over (skin where cloth should be).
    A fill keeps the ink line along the silhouette."""
    out = rgba.copy()
    for fix in fixes:
        mask_img = Image.new("L", (rgba.shape[1], rgba.shape[0]), 0)
        ImageDraw.Draw(mask_img).polygon([tuple(p) for p in fix.get("erase", fix.get("fill"))], fill=255)
        mask = np.asarray(mask_img) > 0
        if "erase" in fix:
            soft = 1.0 - ndimage.gaussian_filter(mask.astype(np.float32), 1.0)
            out[..., 3] = np.where(mask, 0, out[..., 3] * np.where(soft > 0.97, 1.0, soft))
        else:
            mask &= ndimage.distance_transform_edt(rgba[..., 3] >= 128) > 6
            out[mask, :3] = fix["color"]
    return out


def part_image(part: str, entry: dict, piece_dir: Path) -> np.ndarray:
    rgba = np.asarray(Image.open(piece_dir / f"{entry['piece']}.png").convert("RGBA")).astype(np.float32)
    rgba = apply_fixes(rgba, entry.get("fixes", []))
    pts = entry["points"]
    if part in TRIM_BOTH:
        return trim_limb(rgba, pts[0], pts[-1], cut_end=entry.get("trim_end", True))
    if part in TRIM_START:
        return trim_limb(rgba, pts[0], pts[-1], cut_end=False)
    return rgba


# ------------------------------------------------------------------ preview

def render_preview(pivots: dict, piece_dir: Path, tile: int = 300) -> Image.Image:
    parts = list(pivots)
    cols = 5
    rows = max(1, -(-len(parts) // cols))
    sheet = Image.new("RGB", (cols * tile, rows * (tile + 24)), (90, 90, 96))
    d = ImageDraw.Draw(sheet)
    font = C._font(15)
    for i, part in enumerate(parts):
        e = pivots[part]
        img = Image.fromarray(part_image(part, e, piece_dir).clip(0, 255).astype(np.uint8), "RGBA")
        bbox = img.getbbox() or (0, 0, img.width, img.height)
        crop = img.crop(bbox)
        s = min((tile - 20) / max(crop.width, 1), (tile - 20) / max(crop.height, 1), 1.0)
        crop = crop.resize((max(1, round(crop.width * s)), max(1, round(crop.height * s))))
        x0, y0 = (i % cols) * tile + 10, (i // cols) * (tile + 24) + 24
        sheet.paste(crop, (x0, y0), crop)
        for k, (px, py) in enumerate(e["points"]):
            cx, cy = x0 + (px - bbox[0]) * s, y0 + (py - bbox[1]) * s
            colour = (255, 230, 0) if k == 0 else (0, 220, 255)
            d.ellipse((cx - 6, cy - 6, cx + 6, cy + 6), fill=colour, outline=(0, 0, 0), width=2)
        label = f"{part} ({e['piece']})" + (f" > {e['parent']}" if "parent" in e else "")
        d.text((x0, y0 - 22), label, fill=(255, 255, 255), font=font)
    return sheet


# ------------------------------------------------------------------ clicking

def click_group(g: dict, piece_dir: Path, reference: Path | None):
    import matplotlib.pyplot as plt
    img = np.asarray(Image.open(piece_dir / f"{g['piece']}.png").convert("RGBA"))
    fig = plt.figure(figsize=(13, 9))
    ax = fig.add_axes((0.02, 0.02, 0.62, 0.86)) if reference else fig.add_axes((0.02, 0.02, 0.96, 0.86))
    checker = (np.indices(img.shape[:2]).sum(0) // 16 % 2)[..., None] * 40 + 150
    ax.imshow(np.full(img.shape[:2] + (3,), checker, dtype=np.uint8))
    ax.imshow(img)
    ax.set_axis_off()
    if reference:
        rax = fig.add_axes((0.66, 0.02, 0.32, 0.86))
        rax.imshow(Image.open(reference))
        rax.set_axis_off()
        rax.set_title("reference (don't click here)", fontsize=9)
    order = "\n".join(f"{i + 1}. {t}" for i, t in enumerate(g["prompts"]))
    fig.suptitle(f"piece {g['piece']}: {', '.join(g['parts'])}   click joint CENTRES in this order:\n{order}\n"
                 "right-click = undo, Enter = skip", fontsize=10, x=0.02, ha="left", y=0.995, va="top")
    # ginput keeps waiting after the window is closed unless the close stops its event loop
    state = {"closed": False}

    def on_close(_event):
        state["closed"] = True
        fig.canvas.stop_event_loop()

    fig.canvas.mpl_connect("close_event", on_close)
    pts = fig.ginput(len(g["prompts"]), timeout=0, show_clicks=True, mouse_add=1, mouse_pop=3, mouse_stop=None)
    closed = state["closed"]
    plt.close(fig)
    return pts, closed


def run(fid: str, parts: list[str] | None, redo: bool, preview_only: bool) -> int:
    roster = R.load_roster()
    f = next((x for x in R.rig_fighters(roster) if x.id == fid), None)
    if f is None:
        print(f"unknown fighter {fid}")
        return 1
    out = C.RIGS / fid
    piece_dir = out / "_pieces"
    lpath = out / "labels.toml"
    if not lpath.exists() or not piece_dir.exists():
        print(f"{fid}: run cut.py {fid} first")
        return 1
    labels = tomllib.loads(lpath.read_text())
    required, _ = C.expected_parts(roster, f)
    n_pieces = len(list(piece_dir.glob("*.png")))
    errors, _ = C.validate_labels(labels, n_pieces, required)
    if errors:
        print(f"{fid}: fix labels.toml first: " + "; ".join(errors))
        return 1
    ppath = out / "pivots.json"
    pivots: dict = json.loads(ppath.read_text())["parts"] if ppath.exists() else {}

    if not preview_only:
        groups = click_groups(labels)
        todo = []
        for g in groups:
            if parts:
                wanted = any(p in parts for p in g["parts"])
            elif redo:
                wanted = True
            else:
                wanted = any(p not in pivots or pivots[p]["piece"] != g["piece"] for p in g["parts"])
            if wanted:
                todo.append(g)
        ref = R.raw_file(f, "reference")
        for i, g in enumerate(todo):
            print(f"  [{i + 1}/{len(todo)}] piece {g['piece']}: {', '.join(g['parts'])}")
            pts, closed = click_group(g, piece_dir, ref if ref.exists() else None)
            if len(pts) == len(g["prompts"]):
                pivots.update(group_entries(g, pts))
                ppath.write_text(json.dumps({"parts": pivots}, indent=1))
            elif closed:
                print("  window closed: stopping, progress saved")
                break
            else:
                print("  skipped")
        for p in [p for p in pivots if p not in labels or labels[p] in (0, "none")]:
            del pivots[p]       # part removed from labels since
        ppath.write_text(json.dumps({"parts": pivots}, indent=1))

    if pivots:
        render_preview(pivots, piece_dir).save(out / "_pivots_preview.png")
        print(f"{fid}: preview -> {C._rel(out / '_pivots_preview.png')}")
    for w in check_pivots(pivots, piece_dir):
        print(f"  check: {w}")
    problems = validate_pivots(pivots, labels)
    for p in problems:
        print(f"  {p}")
    if not problems:
        print(f"{fid}: pivots complete")
    return 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("id")
    ap.add_argument("--part", action="append", help="redo only these parts (repeatable)")
    ap.add_argument("--redo", action="store_true", help="redo every part")
    ap.add_argument("--preview", action="store_true", help="only render the preview")
    a = ap.parse_args(argv)
    return run(a.id, a.part, a.redo, a.preview)


if __name__ == "__main__":
    sys.exit(main())
