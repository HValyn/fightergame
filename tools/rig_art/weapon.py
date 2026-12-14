"""
Weapons: separate from the fighters, one file each in the game (specs and prompts' looks: weapons.toml).

    python tools/rig_art/weapon.py pole               # or --all
    RIG_ART=v2 python tools/rig_art/weapon.py --all   # the new pictures

Source, in this order: rig_raw[/v2]/weapons/<id>.(png|jpg), drawn upright with the handle at the bottom; else the
entry's "paint". Writes godot/assets/weapons[_v2]/<id>.png (tip pointing down, like every bone) and <id>.json:
{
  "id": "pole", "name": "...", "px": 2.0,         texture px per world px
  "front": 63, "back": 23,                        world px in front of / behind the grip
  "grip": [17.5, 49.0],                           the grip in the texture
  "along_hand": 0.5, "rest_angle": -90, "hold": {"pole_aim": 28, "far_grip": 50}
}
godot/scripts/view/fighter_rig.gd hangs it on the near hand of whichever fighter holds it.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import cut as C  # noqa: E402
import extras  # noqa: E402
import rig_prompts as R  # noqa: E402

OUT = R.ROOT / "godot" / "assets" / f"weapons{R.SUFFIX}"
PX = 4.0            # texture px per world px for pictures: the phone shows a world px as up to ~3 screen px


def picture(wid: str, raw: Path) -> Path | None:
    return next((p for p in (raw / "weapons" / f"{wid}{e}" for e in R.RAW_EXTS) if p.exists()), None)


def from_picture(path: Path, front: float, back: float, px: float = PX) -> tuple[Image.Image, list[float]]:
    """Key out the background, turn it tip-down and scale its whole length to front + back. Returns the image and the grip."""
    rgba, _ = C.key_sheet(Image.open(path))
    img = Image.fromarray(rgba.clip(0, 255).astype(np.uint8), "RGBA")
    solid = Image.fromarray(((np.asarray(img)[..., 3] > 128) * 255).astype(np.uint8))
    box = solid.getbbox()
    if box is None:
        raise ValueError(f"{path}: nothing left after keying out the background")
    img = img.crop(box)
    if img.width > img.height:
        raise ValueError(f"{path}: the weapon lies on its side; it must stand upright, handle at the bottom")
    k = (front + back) * px / img.height
    img = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS)
    img = img.rotate(180)
    # the grip's x = the middle of the handle there, not of the picture (a thorn or a ribbon may stick out)
    y = min(img.height - 1, round(back * px))
    xs = np.nonzero(np.asarray(img)[y, :, 3] > 128)[0]
    return img, [float(xs.min() + xs.max() + 1) / 2 if len(xs) else img.width / 2, float(y)]


def build(wid: str, w: dict, raw: Path = R.RAW, out: Path = OUT) -> bool:
    front, back, tip = float(w["front"]), float(w["back"]), float(w.get("tip", 0))
    src = picture(wid, raw)
    if src:
        img, grip = from_picture(src, front + tip, back)
        px = PX
    elif "paint" in w and R.ART == "v1":
        img, grip_y = extras.paint_bamboo(w["paint"])
        grip, px = [img.width / 2, grip_y], float(w["paint"]["front"]) / front
    else:
        print(f"{wid}: no picture yet ({R.RAW.relative_to(R.ROOT)}/weapons/{wid}.png)")
        return False
    out.mkdir(parents=True, exist_ok=True)
    img.save(out / f"{wid}.png")
    spec = {"id": wid, "name": w["name"], "px": px, "front": front, "back": back, "grip": [round(v, 2) for v in grip],
            "along_hand": w["along_hand"], "rest_angle": w["rest_angle"], "hold": w.get("hold", {})}
    (out / f"{wid}.json").write_text(json.dumps(spec, indent=1) + "\n")
    print(f"{wid}: {img.width}x{img.height} px, grip {spec['grip']} -> {out.name}/{wid}.png")
    return True


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--no-import", action="store_true", help="skip the Godot re-import")
    a = ap.parse_args(argv)
    weapons = R.load_weapons()[1]
    ids = list(weapons) if a.all else a.ids
    if not ids:
        ap.error("give weapon ids or --all")
    built = [i for i in ids if build(i, weapons[i])]
    if built and not a.no_import:
        import build_rig
        build_rig.godot_import()
    return 0


if __name__ == "__main__":
    sys.exit(main())
