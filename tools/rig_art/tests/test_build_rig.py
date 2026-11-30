"""build_rig.py tests: rest-pose geometry, and a full build when the local art is present."""
import json
import math
import sys
from pathlib import Path

import pytest
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_rig as B  # noqa: E402
import rig_prompts as R  # noqa: E402


@pytest.mark.parametrize("vec", [(1, 0), (0, -1), (-1, 1), (3, 4), (0, 1)])
def test_rotate_points_bone_straight_down(vec):
    img = Image.new("RGBA", (200, 120), (255, 0, 0, 255))
    p0 = [60.0, 50.0]
    p1 = [p0[0] + vec[0] * 30, p0[1] + vec[1] * 30]
    out, (q0, q1) = B.rotate_part(img, [p0, p1], B.down_angle(p0, p1))
    assert abs(q1[0] - q0[0]) < 1e-6 and q1[1] > q0[1]
    assert math.isclose(math.dist(q0, q1), math.dist(p0, p1), rel_tol=1e-9)
    assert 0 <= q0[0] <= out.width and 0 <= q0[1] <= out.height


def test_default_draw_order():
    assert B.default_z("ghagra_back", "pelvis") < B.Z["far_hand"] + 1
    assert B.default_z("braid_front", "head") > B.Z["head"]
    assert B.default_z("turban_tail", "head") < B.Z["chest"]
    assert B.Z["near_hand"] > B.default_z("lathi_staff", "hand") > B.Z["chest"]
    assert B.Z["far_thigh"] < B.Z["pelvis"] < B.Z["near_thigh"] < B.Z["chest"] < B.Z["near_upper_arm"] < B.Z["head"]


ART = B.C.RIGS / "bashir" / "_pieces"


@pytest.mark.skipif(not ART.exists(), reason="local art not present (rig_raw is git-ignored)")
def test_build_bashir_end_to_end(tmp_path):
    roster = R.load_roster()
    f = next(x for x in roster["fighters"] if x.id == "bashir")
    assert B.build_fighter(roster, f, out_root=tmp_path)
    rig = json.loads((tmp_path / "bashir" / "rig.json").read_text())
    names = [b["name"] for b in rig["bones"]]
    assert names[0] == "pelvis" and len(names) == len(set(names))
    for b in rig["bones"][1:]:
        assert names.index(b["parent"]) < names.index(b["name"])      # parents first
    for side in ("near", "far"):
        assert f"{side}_foot" in names
    assert rig["height"] == 130 and rig["scale"] == 0.5
    # feet on the ground: the root sits above y = 0 by about the leg length
    assert rig["bones"][0]["position"][1] < -0.3 * rig["height"] / rig["scale"]
    for b in rig["bones"]:
        if b["texture"]:
            assert (tmp_path / "bashir" / b["texture"]).exists()
