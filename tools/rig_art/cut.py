"""
Step 1 of the rig pipeline (docs/RIG_PLAN.md): cut a fighter's parts sheet into numbered pieces.

    python tools/rig_art/cut.py hamza bashir     # or --all

For each fighter this reads rig_raw/<id>/parts.(png|jpg) and writes
    rigs/<id>/_pieces/<n>.png    each piece, keyed and trimmed            (git-ignored)
    rigs/<id>/_pieces.json       piece bboxes on the sheet + key colour   (git-ignored)
    rigs/<id>/_preview.png       the sheet with a big number on each piece (git-ignored)
    rigs/<id>/labels.toml        template on first run; validated after    (committed)

Pieces are numbered in reading order (top row first, left to right). Anything left out of
labels.toml (scraps, duplicates) is simply ignored.

Needs numpy, Pillow and scipy.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import tomllib
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import rig_prompts as R  # noqa: E402

RIGS = HERE / f"rigs{R.SUFFIX}"
ALPHA_LO, ALPHA_HI = 40.0, 110.0   # colour distance from the key: < LO background, > HI subject
MIN_PIECE_FRAC = 0.002             # pieces smaller than this share of the sheet are noise
PAD = 8


# ------------------------------------------------------------------ keying

def border_key(rgb: np.ndarray) -> np.ndarray:
    """The real background colour: median of the border pixels."""
    border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    return np.median(border, axis=0)


def key_sheet(img: Image.Image) -> tuple[np.ndarray, np.ndarray]:
    """RGBA float array with the background keyed out and edge spill removed, plus the key colour."""
    rgb = np.asarray(img.convert("RGB")).astype(np.float32)
    key = border_key(rgb)
    dist = np.linalg.norm(rgb - key, axis=-1)
    alpha = np.clip((dist - ALPHA_LO) / (ALPHA_HI - ALPHA_LO), 0, 1)
    # Despill a thin band along the cut edge: cap the key's strong channels (R+B for magenta,
    # G for green) at the weak ones. Every piece has a dark outline there, so nothing real is lost;
    # magenta or green *inside* a piece is untouched.
    hi = key > 128
    if hi.any() and (~hi).any():
        band = ndimage.binary_dilation(alpha < 1, iterations=3) & (alpha > 0)
        px = rgb[band]
        cap = px[:, ~hi].max(axis=1, keepdims=True)
        px[:, hi] = np.minimum(px[:, hi], cap)
        rgb[band] = px
    return np.dstack([rgb, alpha * 255]), key


# ------------------------------------------------------------------ pieces

@dataclass
class Piece:
    n: int
    bbox: tuple[int, int, int, int]   # x0, y0, x1, y1 on the sheet (exclusive end)
    area: int
    rgba: np.ndarray                  # trimmed + padded

    @property
    def center(self) -> tuple[float, float]:
        x0, y0, x1, y1 = self.bbox
        return (x0 + x1) / 2, (y0 + y1) / 2


def find_pieces(rgba: np.ndarray, min_frac: float = MIN_PIECE_FRAC) -> list[Piece]:
    h, w = rgba.shape[:2]
    alpha = rgba[..., 3]
    solid = ndimage.binary_opening(alpha >= 128, iterations=2)
    lab, n = ndimage.label(solid)
    if n == 0:
        return []
    areas = ndimage.sum_labels(np.ones_like(lab), lab, index=np.arange(1, n + 1))
    keep = [i + 1 for i, a in enumerate(areas) if a >= min_frac * h * w]
    raw = []
    for idx in keep:
        mask = lab == idx
        # include the soft edge around this piece, but never a neighbour's pixels
        grown = ndimage.binary_dilation(mask, iterations=3) & ((lab == 0) | mask)
        ys, xs = np.nonzero(grown)
        x0, y0 = max(xs.min() - PAD, 0), max(ys.min() - PAD, 0)
        x1, y1 = min(xs.max() + 1 + PAD, w), min(ys.max() + 1 + PAD, h)
        crop = rgba[y0:y1, x0:x1].copy()
        crop[..., 3] *= grown[y0:y1, x0:x1]
        raw.append(((int(x0), int(y0), int(x1), int(y1)), int(mask.sum()), crop))
    # reading order: band rows by the median piece height, then left to right
    band = max(np.median([b[3] - b[1] for b, _, _ in raw]) / 2, 1)
    raw.sort(key=lambda r: (round(((r[0][1] + r[0][3]) / 2) / band), r[0][0]))
    return [Piece(i + 1, b, a, c) for i, (b, a, c) in enumerate(raw)]


def piece_warnings(pieces: list[Piece], expected: int) -> list[str]:
    out = []
    if not pieces:
        return ["no pieces found: is the background a flat key colour?"]
    if abs(len(pieces) - expected) > 2:
        out.append(f"found {len(pieces)} pieces, expected about {expected}")
    areas = sorted(p.area for p in pieces)
    med = areas[len(areas) // 2]
    for p in pieces:
        if p.area > 8 * med:
            out.append(f"piece {p.n} is {p.area / med:.0f}x the median size: merged pieces or a ghost body?")
    return out


# ------------------------------------------------------------------ labels

def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")


def expected_parts(roster: dict, f: R.Fighter) -> tuple[list[str], dict[str, str]]:
    """Required skeleton parts, and optional cloth/prop parts (slug -> roster text)."""
    skel = roster["raw"]["skeleton"]
    required = list(skel["core"]) + list(skel["limbs"])
    optional = {slug(t): t for t in f.cloth + f.props}
    return required, optional


def labels_template(f: R.Fighter, required: list[str], optional: dict[str, str]) -> str:
    lines = [
        f"# {f.name} ({f.id}): piece numbers from _preview.png.",
        "# Write the number after each part. 0 = not on the sheet. Pieces you leave out are ignored.",
        "# Cloth/prop names may be renamed or split (e.g. ghagra_front = 5, ghagra_back = 6).",
        "# A fused limb may share one piece (thigh = 7, shin = 7): step 2 trims each part to its joints.",
        '# pelvis = "none" when a hem covers the hips and there is no pelvis piece.',
        "",
    ]
    lines += [f"{p} = 0" for p in required]
    if optional:
        lines += ["", "# cloth and props (optional)"]
        lines += [f"{k} = 0  # {v}" for k, v in optional.items()]
    return "\n".join(lines) + "\n"


LIMB_CHAINS = (("upper_arm", "forearm", "hand"), ("thigh", "shin", "foot"))
HIDEABLE = ("pelvis",)   # may be "none": the bone exists but has no art (covered by a hem)


def _may_share(a: str, b: str) -> bool:
    """Fused limbs: parts of one limb may use the same piece; step 2 trims each to its own joints.
    A waist sash drawn on the pelvis piece may be used twice: as the pelvis, and over the hem."""
    if "pelvis" in (a, b) and any("sash" in x for x in (a, b)):
        return True
    return any(a in chain and b in chain for chain in LIMB_CHAINS)


def validate_labels(labels: dict, n_pieces: int, required: list[str]) -> tuple[list[str], list[str]]:
    """(errors, notes). Errors block the next step; notes are informational."""
    errors, notes = [], []
    seen: dict[int, list[str]] = {}
    for part, num in labels.items():
        if num == "none" and part in HIDEABLE:
            continue
        if not isinstance(num, int) or isinstance(num, bool):
            errors.append(f"{part}: expected a piece number, got {num!r}")
            continue
        if num == 0:
            continue
        if not 1 <= num <= n_pieces:
            errors.append(f"{part} = {num}: there is no piece {num} (1..{n_pieces})")
            continue
        clash = [o for o in seen.get(num, []) if not _may_share(part, o)]
        if clash:
            errors.append(f"{part} = {num}: piece {num} is already {clash[0]}")
        seen.setdefault(num, []).append(part)
    missing = [p for p in required if not labels.get(p)]
    if missing:
        errors.append("not labelled yet: " + ", ".join(missing))
    shared = {n: ps for n, ps in seen.items() if len(ps) > 1}
    for n, ps in shared.items():
        notes.append(f"piece {n} is shared by {', '.join(ps)} (fused limb, split at the joints in step 2)")
    unused = [i for i in range(1, n_pieces + 1) if i not in seen]
    if unused:
        notes.append("ignored pieces: " + ", ".join(map(str, unused)))
    return errors, notes


# ------------------------------------------------------------------ preview

def _font(size: int):
    for name in ("DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def render_preview(sheet: Image.Image, pieces: list[Piece], max_h: int = 1600) -> Image.Image:
    im = sheet.convert("RGB")
    s = min(1.0, max_h / im.height)
    im = im.resize((round(im.width * s), round(im.height * s)))
    d = ImageDraw.Draw(im)
    font = _font(max(28, round(70 * s)))
    for p in pieces:
        x0, y0, x1, y1 = (round(v * s) for v in p.bbox)
        d.rectangle((x0, y0, x1, y1), outline=(255, 255, 0), width=3)
        cx, cy = (v * s for v in p.center)
        d.text((cx, cy), str(p.n), font=font, fill=(255, 255, 255), anchor="mm",
               stroke_width=max(3, round(6 * s)), stroke_fill=(0, 0, 0))
    return im


# ------------------------------------------------------------------ command

def cut_fighter(roster: dict, f: R.Fighter, raw_root: Path = R.RAW, rigs_root: Path = RIGS) -> bool:
    """Returns True when labels.toml is complete and valid."""
    src = R.raw_file(f, "parts", raw_root)
    if not src.exists():
        print(f"{f.id}: no parts sheet ({src.parent}/parts.*)")
        return False
    sheet = Image.open(src)
    rgba, key = key_sheet(sheet)
    pieces = find_pieces(rgba)
    required, optional = expected_parts(roster, f)

    out = rigs_root / f.id
    pdir = out / "_pieces"
    pdir.mkdir(parents=True, exist_ok=True)
    for old in pdir.glob("*.png"):
        old.unlink()
    for p in pieces:
        Image.fromarray(p.rgba.clip(0, 255).astype(np.uint8), "RGBA").save(pdir / f"{p.n}.png")
    (out / "_pieces.json").write_text(json.dumps({
        "source": src.name, "sheet_size": [sheet.width, sheet.height],
        "key": [round(float(c)) for c in key],
        "pieces": {str(p.n): {"bbox": list(p.bbox), "area": p.area} for p in pieces},
    }, indent=1))
    render_preview(sheet, pieces).save(out / "_preview.png")

    print(f"{f.id}: {len(pieces)} pieces (key {tuple(round(float(c)) for c in key)}) -> {_rel(out)}/_preview.png")
    for w in piece_warnings(pieces, len(required) + len(optional)):
        print(f"  warning: {w}")

    lpath = out / "labels.toml"
    if not lpath.exists():
        lpath.write_text(labels_template(f, required, optional))
        print(f"  wrote {_rel(lpath)}: fill in the piece numbers")
        return False
    errors, notes = validate_labels(tomllib.loads(lpath.read_text()), len(pieces), required)
    for e in errors:
        print(f"  labels: {e}")
    for n in notes:
        print(f"  labels: {n}")
    if not errors:
        print("  labels OK")
    return not errors


def _rel(p: Path) -> str:
    try:
        return str(p.relative_to(R.ROOT))
    except ValueError:
        return str(p)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*", help="fighter ids")
    ap.add_argument("--all", action="store_true", help="every fighter in the roster")
    args = ap.parse_args(argv)
    roster = R.load_roster()
    by_id = {f.id: f for f in R.rig_fighters(roster)}
    ids = list(by_id) if args.all else args.ids
    if not ids:
        ap.error("give fighter ids or --all")
    unknown = [i for i in ids if i not in by_id]
    if unknown:
        ap.error("unknown fighter: " + ", ".join(unknown))
    for i in ids:
        cut_fighter(roster, by_id[i])
    return 0


if __name__ == "__main__":
    sys.exit(main())
