"""pivots.py tests: click grouping and limb trimming (no window)."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import pivots as P  # noqa: E402

LABELS = {"head": 1, "chest": 2, "pelvis": 3, "upper_arm": 4, "forearm": 4, "hand": 5,
          "thigh": 6, "shin": 6, "foot": 6, "tehmat_hem": 7, "lathi_staff": 8}


def test_fused_limb_asks_shared_joint_once():
    groups = {tuple(g["parts"]): g for g in P.click_groups(LABELS)}
    leg = groups[("thigh", "shin", "foot")]
    assert leg["prompts"] == ["thigh: hip centre", "thigh: knee centre", "shin: ankle", "foot: toe tip"]
    assert leg["spans"] == {"thigh": [0, 1], "shin": [1, 2], "foot": [2, 3]}
    arm = groups[("upper_arm", "forearm")]
    assert len(arm["prompts"]) == 3
    assert len(groups[("chest",)]["prompts"]) == 3


def test_entries_and_parents():
    g = next(g for g in P.click_groups(LABELS) if g["parts"] == ["thigh", "shin", "foot"])
    e = P.group_entries(g, [(10, 0), (10, 50), (10, 100), (30, 110)])
    assert e["shin"]["points"] == [[10, 50], [10, 100]]
    assert "parent" not in e["shin"]
    hem = next(g for g in P.click_groups(LABELS) if g["parts"] == ["tehmat_hem"])
    assert P.group_entries(hem, [(5, 5)])["tehmat_hem"]["parent"] == "pelvis"
    assert P.default_parent("lathi_staff") == "hand"
    assert P.default_parent("braid_with_paranda") == "head"
    assert P.default_parent("chunri_shawl_tail") == "chest"


def test_validate_pivots():
    pivots = {"head": {"piece": 1, "points": [[0, 0]]}}
    errs = P.validate_pivots(pivots, {"head": 1, "chest": 2, "pelvis": "none"})
    assert errs == ["chest: no pivots yet"]
    assert P.validate_pivots(pivots, {"head": 9})[0].startswith("head: clicked on piece 1")


def leg_piece():
    """A straight vertical 'leg' 40 px wide from y=20 to y=380 with round ends."""
    im = Image.new("RGBA", (100, 400), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((30, 20, 70, 380), radius=20, fill=(200, 150, 100, 255))
    return np.asarray(im).astype(np.float32)


def test_trim_keeps_span_and_round_caps():
    rgba = leg_piece()
    out = P.trim_limb(rgba, (50, 200), (50, 300))      # knee at 200, ankle at 300
    a = out[..., 3]
    assert a[250, 50] == 255                            # middle of the shin kept
    assert a[100, 50] == 0 and a[360, 50] == 0          # thigh and foot cut away
    assert a[185, 50] == 255                            # round cap above the knee kept...
    assert a[185, 32] == 0                              # ...but it is round, not square
    assert P.joint_radius(rgba[..., 3], (50, 200), (0, 1)) == 20


def test_trim_start_only_keeps_everything_past_joint():
    out = P.trim_limb(leg_piece(), (50, 300), (50, 370), cut_end=False)
    a = out[..., 3]
    assert a[375, 50] == 255 and a[320, 50] == 255 and a[200, 50] == 0


def test_bent_piece_drops_the_far_side_island():
    im = Image.new("RGBA", (400, 400), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((180, 20, 220, 220), fill=(200, 150, 100, 255))   # upper arm going down
    d.rectangle((180, 180, 380, 220), fill=(200, 150, 100, 255))  # forearm going right from the elbow
    rgba = np.asarray(im).astype(np.float32)
    out = P.trim_limb(rgba, (200, 200), (370, 200))                # forearm: elbow -> wrist
    a = out[..., 3]
    assert a[200, 300] == 255
    assert a[60, 200] == 0          # upper arm removed (beyond the elbow cap)


def test_back_pieces_hang_from_the_pelvis_and_sashes_too():
    assert P.default_parent("ghagra_back") == "pelvis"
    assert P.default_parent("kameez_hem_back") == "pelvis"
    assert P.default_parent("mugdar_club_on_back") == "chest"
    assert P.default_parent("dupatta_sash_end_front") == "pelvis"


def test_check_pivots_flags_common_click_mistakes(tmp_path):
    Image.fromarray(leg_piece().astype(np.uint8), "RGBA").save(tmp_path / "1.png")
    good = {"thigh": {"piece": 1, "points": [[50, 40], [50, 200]]},
            "shin": {"piece": 1, "points": [[50, 200], [50, 360]]},
            "upper_arm": {"piece": 1, "points": [[50, 40], [50, 160]]},
            "forearm": {"piece": 1, "points": [[50, 160], [50, 280]]}}
    assert P.check_pivots(good, tmp_path) == []
    swapped = dict(good, shin={"piece": 1, "points": [[50, 360], [50, 200]]})
    assert any("wrong order" in w for w in P.check_pivots(swapped, tmp_path))
    off = dict(good, thigh={"piece": 1, "points": [[5, 40], [50, 200]]})
    msgs = P.check_pivots(off, tmp_path)
    assert any("off the art" in w for w in msgs) and any("leaves the art" in w for w in msgs)
    short = dict(good, upper_arm={"piece": 1, "points": [[50, 40], [50, 80]]},
                 forearm={"piece": 1, "points": [[50, 80], [50, 120]]})
    assert any("x the leg" in w for w in P.check_pivots(short, tmp_path))
    scaled = {k: dict(v, scale=3.0) if k in ("upper_arm", "forearm") else v for k, v in short.items()}
    assert not any("x the leg" in w for w in P.check_pivots(scaled, tmp_path))
