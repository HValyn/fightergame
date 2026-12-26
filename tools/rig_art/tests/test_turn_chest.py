"""turn_chest.py on a made-up torso: the silhouette, the shoulders and a lapel all turn the right way."""
import sys
from pathlib import Path

import numpy as np
import pytest
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import turn_chest as T  # noqa: E402


@pytest.fixture
def torso(tmp_path, monkeypatch):
    a = np.zeros((300, 200, 4))
    a[20:280, 20:180] = [240, 230, 215, 255]
    a[20:280, 110:120] = [200, 20, 60, 255]          # a red lapel, right of the middle
    entry = {"piece": 1, "points": [[100, 260], [100, 30], [55, 90]], "turn": {"cloth": [240, 230, 215]}}
    monkeypatch.setattr(T.PV, "part_image", lambda *_: a)
    return T.Torso(entry, tmp_path)


def _lapel(img: Image.Image) -> float:
    row = np.asarray(img).astype(int)[90]
    return float(np.where((row[:, 0] > 150) & (row[:, 1] < 90) & (row[:, 3] > 0))[0].mean())


def test_lapel_follows_the_turn(torso):
    assert _lapel(torso.image(-30)) < _lapel(torso.image(0)) < _lapel(torso.image(30))


def test_open_chest_is_wider(torso):
    def width(d):
        return (np.asarray(torso.image(d))[90, :, 3] > 128).sum()
    assert width(-30) > width(0) > width(30)


def test_shoulders_swap_sides(torso):
    near, far = zip(*(torso.shoulders(d) for d in (-36, 0, 48)))
    assert near[0] < near[1] < near[2] and far[0] > far[1] > far[2]
    assert near[1] == pytest.approx(55, abs=1)       # unturned: the painted joint
