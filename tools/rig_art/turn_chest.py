"""
Turn a fighter's chest without new art: the one painting, wrapped around a rounded torso and turned in small steps.

    RIG_ART=v2 python tools/rig_art/turn_chest.py ali [--sheet out.png]     # needs cut.py's _pieces

Switched on per fighter with "turn" on the chest in rigs_v2/<id>/pivots.json:
    "turn": {"cloth": [r, g, b],              the plain cloth colour, painted over the shoulder patch
             "cover": [[x0, y0, x1, y1], ...],   optional: leftover ink to paint over, in the piece's px
             "skin": [x0, y0, x1, y1, r, g, b],  optional: skin in this box becomes this cloth (a closed neckline stays
                                                 closed when the front opens toward us)
             "far_in": 0.6,                      optional: far shoulder's distance from the middle (default FAR_IN)
             "patch": [x, y, rx, ry],            optional: a drawn armhole to paint over with cloth
             "front": [[x, y], ...]}             optional: the middle of the front (buttons, zip) from top to bottom
build_rig.py calls add_turns() too, so a rebuild keeps the turn.

Writes godot/assets/rigs_v2/<id>/parts/chest_turns.png (one row of equal cells) and "turns" on the chest bone:
    {"texture", "from": degrees of cell 0, "step": degrees, "count", "cell": [w, h], "offset": [x, y],
     "near": [x per cell], "far": [x per cell]}       shoulder positions, texture px from the chest's origin
Degrees: 0 = as painted, + = the near shoulder comes forward (more of the back shows), - = the chest opens toward us.

How: each row of the painting is read as the visible half of an ellipse-shaped body. Turning it by t moves the point
at angle a to a + t. With "front", everything past the middle of the front is the near half mirrored, as on a real
shirt. Other cloth the painting doesn't show is mirrored at the body's edge, with its ink lines removed. The
outline is taken off first and drawn again around the new silhouette.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import tomllib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as N

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_rig as B  # noqa: E402
import cut as C  # noqa: E402
import pivots as PV  # noqa: E402
import rig_prompts as R  # noqa: E402

FROM, STEP, COUNT = -36, 6, 15           # -36 .. +48 degrees
INK = np.array([22.0, 16.0, 18.0])
PAINTED = 35.0                           # how far toward us a painting without "front" shows the body turned
RATIO = 1.15                             # shoulder width / chest depth
FAR_IN = 0.85                            # the far shoulder sits a little inside the body's edge
NECK_TURN, WAIST_TURN = 0.6, 0.35        # the head and the hips don't turn: how much of the turn gets there
GAP = 2                                  # empty px around each cell, so neighbours don't bleed


def _nearest(img: np.ndarray, bad: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """`img` with the `bad` pixels painted over with the nearest good ones."""
    i = N.distance_transform_edt(bad | ~mask, return_distances=False, return_indices=True)
    fill = np.stack([N.gaussian_filter(img[i[0], i[1], c], 2) for c in range(4)], -1)
    out = img.copy()
    out[bad] = fill[bad]
    return out


class Torso:
    def __init__(self, entry: dict, piece_dir: Path):
        src = PV.part_image("chest", entry, piece_dir).astype(float)
        self.h, self.w = src.shape[:2]
        self.waist, self.neck, self.shoulder = entry["points"]
        patch = Image.new("L", (self.w, self.h))
        for fix in entry.get("fixes", []):
            if "fill" in fix:
                ImageDraw.Draw(patch).polygon([tuple(p) for p in fix["fill"]], fill=255, outline=255, width=9)
        look = entry["turn"]
        if "patch" in look:
            x, y, rx, ry = look["patch"]
            ImageDraw.Draw(patch).ellipse((x - rx, y - ry, x + rx, y + ry), fill=255)
        if "skin" in look:
            x0, y0, x1, y1 = look["skin"][:4]
            box = src[y0:y1, x0:x1]
            shade = box[..., 0] / 225.0
            skin = (box[..., 0] > 90) & (box[..., 0] - box[..., 2] > 40) & (box[..., 1] > 0.45 * box[..., 0])
            box[skin, :3] = np.array(look["skin"][4:]) * shade[skin, None]
        solid = src[..., 3] > 128
        src[~solid, :3] = _nearest(src, ~solid, solid)[~solid, :3]     # no key colour bleeding in at the edges
        src[(np.asarray(patch) > 0) & solid, :3] = look["cloth"]
        self.edge = max(3, round(self.w * 0.019))                      # the painted outline's thickness
        run = np.cumsum(solid, 1), np.cumsum(solid[:, ::-1], 1)[:, ::-1]
        side = np.minimum(*[np.where(solid, v, 9999) for v in run])   # px from the left/right edge
        dark = N.minimum_filter(src[..., :3].mean(-1), 5) < min(95.0, 0.55 * float(np.mean(look["cloth"])))
        self.src = _nearest(src, solid & dark & (side < 2 * self.edge), solid)
        for x0, y0, x1, y1 in look.get("cover", []):
            self.src[y0:y1, x0:x1, :3] = np.where(solid[y0:y1, x0:x1, None], look["cloth"], 0)
        dark = N.minimum_filter(self.src[..., :3].mean(-1), 9) < min(135.0, 0.7 * float(np.mean(look["cloth"])))
        y = np.arange(self.h)[:, None]
        collar = self.neck[1] + 0.12 * self.h
        self.clean = _nearest(self.src, solid & dark & (y > collar) & (y < self.waist[1] + 0.03 * self.h), solid)
        self.rows = np.where(solid.any(1))[0]
        left = np.array([np.argmax(solid[r]) for r in self.rows], float)
        right = np.array([self.w - 1 - np.argmax(solid[r][::-1]) for r in self.rows], float)
        left, right = N.gaussian_filter1d(left, 2), N.gaussian_filter1d(right, 2)
        self.mid, self.half = (left + right) / 2, (right - left) / 2
        self.axis = float(np.median(self.mid))
        self.pad = round(self.w * 0.25)
        self.far_in = float(look.get("far_in", FAR_IN))
        self.front = None                                              # angle of the front's middle, per row
        self.painted = PAINTED
        if "front" in look:
            fx = np.interp(self.rows, [p[1] for p in look["front"]], [p[0] for p in look["front"]])
            self.front = np.degrees(np.arcsin(np.clip((fx - self.mid) / np.maximum(self.half, 1), -0.99, 0.99)))
            self.front = N.gaussian_filter1d(self.front, 6)
            self.painted = 90 - float(np.median(self.front))

    def turn_at(self, y: float, deg: float) -> float:
        """The twist: all of it at the shoulders, less at the neck and the waist."""
        return deg * float(np.interp(y, [self.neck[1], self.shoulder[1] * 0.75, self.shoulder[1], self.waist[1]],
                                     [NECK_TURN, 1.0, 1.0, WAIST_TURN]))

    def row(self, i: int, deg: float) -> tuple[float, float]:
        """Middle and half width of row i's silhouette after the turn."""
        def wide(a: float) -> float:
            return math.hypot(RATIO * math.sin(math.radians(a)), math.cos(math.radians(a)))
        mid = self.axis + (self.mid[i] - self.axis) * math.cos(math.radians(deg))
        return mid, self.half[i] * wide(self.painted - deg) / wide(self.painted)

    def image(self, deg: float) -> Image.Image:
        x = np.arange(self.w + 2 * self.pad) - self.pad
        out = np.zeros((self.h, len(x), 4))
        cols = np.arange(self.w)
        for i, y in enumerate(self.rows):
            t = self.turn_at(y, deg)
            mid, half = self.row(i, t)
            u = (x - mid) / max(half, 1.0)
            a = np.degrees(np.arcsin(np.clip(u, -1, 1))) - t
            if self.front is not None:
                a = np.where(a > self.front[i], 2 * self.front[i] - a, a)
            hidden = np.abs(a) > 90
            a = np.where(a < -90, -180 - a, np.where(a > 90, 180 - a, a))
            sx = self.mid[i] + np.sin(np.radians(a)) * max(self.half[i] - self.edge - 2, 1)
            for c in range(3):
                out[y, :, c] = np.where(hidden, np.interp(sx, cols, self.clean[y, :, c]),
                                        np.interp(sx, cols, self.src[y, :, c]))
            out[y, :, 3] = np.where(np.abs(u) <= 1, np.interp(sx, cols, self.src[y, :, 3]), 0)
        body = out[..., 3] > 128
        body[self.rows[-1] - self.edge:] |= body[self.rows[-1] - self.edge]     # no new line along the waist: a hem hangs there
        ink = np.clip((self.edge - N.distance_transform_edt(np.pad(body, ((0, 99), (0, 0)), "edge"))) / 2, 0, 1)[:self.h, :, None]
        out[..., :3] = out[..., :3] * (1 - ink) + INK * ink
        out[..., 3] = N.gaussian_filter(out[..., 3], 1)
        return Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGBA")

    def shoulders(self, deg: float) -> tuple[float, float]:
        """x of the near and the far shoulder joint in the painting's px."""
        i = int(np.argmin(np.abs(self.rows - self.shoulder[1])))
        mid, half = self.row(i, deg)
        a = math.asin(max(-1.0, min(1.0, (self.shoulder[0] - self.mid[i]) / self.half[i])))
        u = math.sin(a + math.radians(deg))
        return mid + half * u, mid - half * u * self.far_in


def make_turns(entry: dict, piece_dir: Path, k: float) -> tuple[Image.Image, dict]:
    t = Torso(entry, piece_dir)
    kx = k * float(entry.get("scale_x", entry.get("scale", 1.0)))
    ky = k * float(entry.get("scale", 1.0))
    w, h = round((t.w + 2 * t.pad) * kx), round(t.h * ky)
    cell = (w + 2 * GAP, h + 2 * GAP)
    strip = Image.new("RGBA", (cell[0] * COUNT, cell[1]), (0, 0, 0, 0))
    near, far = [], []
    for c in range(COUNT):
        deg = FROM + STEP * c
        strip.paste(t.image(deg).resize((w, h), Image.LANCZOS), (c * cell[0] + GAP, GAP))
        n, f = t.shoulders(deg)
        near.append(round((n - t.waist[0]) * kx, 2))
        far.append(round((f - t.waist[0]) * kx, 2))
    return strip, {"texture": "parts/chest_turns.png", "from": FROM, "step": STEP, "count": COUNT, "cell": list(cell),
                   "offset": [round(-(t.waist[0] + t.pad) * kx - GAP, 2), round(-t.waist[1] * ky - GAP, 2)],
                   "near": near, "far": far}


def add_turns(rig: dict, pivots: dict, piece_dir: Path, k: float, out: Path) -> bool:
    """Write the strip and add "turns" to the rig's chest bone. False if this fighter's chest doesn't turn."""
    if "turn" not in pivots["chest"]:
        return False
    strip, turns = make_turns(pivots["chest"], piece_dir, k)
    strip.save(out / turns["texture"], optimize=True)
    next(b for b in rig["bones"] if b["name"] == "chest")["turns"] = turns
    return True


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="+")
    ap.add_argument("--sheet", help="also save the strip on grey, to check by eye")
    a = ap.parse_args()
    by_id = {f.id: f for f in R.rig_fighters(R.load_roster())}
    for i in a.ids:
        d = C.RIGS / i
        pivots = json.loads((d / "pivots.json").read_text())["parts"]
        labels = tomllib.loads((d / "labels.toml").read_text())
        for held in set(R.load_weapons()[1]) & set(pivots):
            del pivots[held]
        _, _, k = B.build(pivots, labels, d / "_pieces", B.fighter_height(by_id[i]))
        out = B.OUT_ROOT / i
        rig = json.loads((out / "rig.json").read_text())
        if not add_turns(rig, pivots, d / "_pieces", k, out):
            print(f'{i}: no "turn" on the chest in pivots.json')
            continue
        (out / "rig.json").write_text(json.dumps(rig, indent=1))
        print(f"{i}: {COUNT} turns -> {C._rel(out)}/parts/chest_turns.png")
        if a.sheet:
            s = Image.open(out / "parts/chest_turns.png")
            grey = Image.new("RGBA", s.size, (120, 120, 130, 255))
            grey.alpha_composite(s)
            grey.save(a.sheet)
    return 0


if __name__ == "__main__":
    sys.exit(main())
