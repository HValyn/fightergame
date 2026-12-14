"""weapon.py: a picture (handle at the bottom) becomes a tip-down texture with the grip on the handle."""
import json
import sys
from pathlib import Path

import pytest
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import rig_prompts as R  # noqa: E402
import weapon as W  # noqa: E402


def picture(path: Path, size=(600, 1200)):
    """A stick: green tip at the top, brown handle at the bottom, and a ribbon sticking out near the tip."""
    im = Image.new("RGB", size, (255, 0, 255))
    d = ImageDraw.Draw(im)
    d.rectangle([280, 100, 319, 1099], fill=(120, 80, 40))
    d.rectangle([280, 100, 319, 300], fill=(30, 140, 40))
    d.rectangle([320, 150, 460, 180], fill=(30, 140, 40))
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)


def test_picture_to_texture(tmp_path):
    picture(tmp_path / "weapons" / "bat.png")
    w = {"name": "Bat", "front": 80, "back": 20, "along_hand": 0.5, "rest_angle": -90}
    assert W.build("bat", w, raw=tmp_path, out=tmp_path / "out")
    img = Image.open(tmp_path / "out" / "bat.png")
    spec = json.loads((tmp_path / "out" / "bat.json").read_text())
    assert abs(img.height - 100 * W.PX) <= 1
    gx, gy = spec["grip"]
    assert abs(gy - 20 * W.PX) <= 1
    r, g, b, a = img.getpixel((int(gx), int(gy)))
    assert a == 255 and r > g                                      # on the brown handle, despite the ribbon
    r, g, b, a = img.getpixel((int(gx), img.height - 20))
    assert a == 255 and g > r                                      # the tip points down


def test_lying_weapon_is_refused(tmp_path):
    im = Image.new("RGB", (800, 400), (255, 0, 255))
    ImageDraw.Draw(im).rectangle([100, 180, 700, 220], fill=(90, 60, 30))
    im.save(tmp_path / "x.png")
    with pytest.raises(ValueError, match="upright"):
        W.from_picture(tmp_path / "x.png", 80, 20)


def test_no_picture_yet(tmp_path):
    w = {"name": "Oar", "front": 1, "back": 1, "along_hand": 0.5, "rest_angle": 0}
    assert not W.build("oar", w, raw=R.ROOT / "nothing", out=tmp_path)
