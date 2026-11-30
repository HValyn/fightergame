"""cut.py tests on synthetic sheets."""
import io
import sys
import tomllib
from pathlib import Path

import numpy as np
import pytest
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import cut as C  # noqa: E402
import rig_prompts as R  # noqa: E402

MAGENTA = (255, 0, 255)


def sheet(shapes, size=(600, 900), bg=MAGENTA):
    im = Image.new("RGB", size, bg)
    d = ImageDraw.Draw(im)
    for box, colour in shapes:
        d.ellipse(box, fill=colour, outline=(0, 0, 0), width=4)
    return im


GRID = [((40 + 180 * c, 40 + 200 * r, 160 + 180 * c, 200 + 200 * r), (180, 120, 80))
        for r in range(4) for c in range(3)]


def test_separated_shapes_become_pieces_in_reading_order():
    rgba, key = C.key_sheet(sheet(GRID))
    assert np.allclose(key, MAGENTA, atol=2)
    pieces = C.find_pieces(rgba)
    assert len(pieces) == 12
    tops = [p.bbox[1] for p in pieces]
    assert tops == sorted(tops)
    assert pieces[0].bbox[0] < pieces[1].bbox[0] < pieces[2].bbox[0]
    # the background is transparent and the inside is opaque
    p = pieces[0].rgba
    assert p[0, 0, 3] == 0 and p[p.shape[0] // 2, p.shape[1] // 2, 3] == 255


def test_jpeg_noise_does_not_add_pieces():
    buf = io.BytesIO()
    sheet(GRID).save(buf, "JPEG", quality=70)
    pieces = C.find_pieces(C.key_sheet(Image.open(buf))[0])
    assert len(pieces) == 12


def test_ghost_body_warns():
    im = sheet(GRID[:9])
    d = ImageDraw.Draw(im)
    d.rectangle((20, 620, 580, 890), fill=(200, 140, 210), outline=(0, 0, 0), width=4)  # one huge blob
    pieces = C.find_pieces(C.key_sheet(im)[0])
    assert any("median size" in w for w in C.piece_warnings(pieces, 9))


def test_green_key_and_magenta_clothing():
    shapes = [((40, 40, 200, 300), MAGENTA), ((300, 40, 460, 300), (30, 30, 30))]
    pieces = C.find_pieces(C.key_sheet(sheet(shapes, bg=(0, 255, 0)))[0])
    assert len(pieces) == 2


def test_despill_removes_key_tint_at_edges():
    im = Image.new("RGB", (200, 200), MAGENTA)
    ImageDraw.Draw(im).ellipse((40, 40, 160, 160), fill=(0, 0, 0))
    im = im.resize((50, 50), Image.BILINEAR).resize((200, 200), Image.BILINEAR)  # soft edge
    rgba, _ = C.key_sheet(im)
    edge = (rgba[..., 3] > 30) & (rgba[..., 3] < 220)
    assert edge.any()
    assert rgba[..., 0][edge].mean() < 60   # edge pixels un-mixed back to black, not pink


def test_labels_template_and_validation():
    roster = R.load_roster()
    f = next(x for x in roster["fighters"] if x.id == "bashir")
    req, opt = C.expected_parts(roster, f)
    assert "upper_arm" in req and "tehmat_hem" in opt
    labels = tomllib.loads(C.labels_template(f, req, opt))
    errors, _ = C.validate_labels(labels, 12, req)
    assert any("not labelled" in e for e in errors)

    good = {p: i + 1 for i, p in enumerate(req)} | {"tehmat_hem": 11}
    errors, notes = C.validate_labels(good, 12, req)
    assert errors == [] and notes == ["ignored pieces: 10, 12"]

    bad = dict(good, shin=1)                    # duplicate
    assert any("already" in e for e in C.validate_labels(bad, 12, req)[0])
    shared = dict(good, shin=good["thigh"])    # fused leg: allowed
    errors, notes = C.validate_labels(shared, 12, req)
    assert errors == [] and any("shared by thigh, shin" in n for n in notes)
    bad = dict(good, hand=good["thigh"])       # arm and leg can't share
    assert any("already" in e for e in C.validate_labels(bad, 12, req)[0])
    assert C.validate_labels(dict(good, pelvis="none"), 12, req)[0] == []
    assert C.validate_labels(dict(good, head="none"), 12, req)[0] != []
    bad = dict(good, foot=99)                   # out of range
    assert any("no piece 99" in e for e in C.validate_labels(bad, 12, req)[0])


def test_cut_fighter_end_to_end(tmp_path):
    roster = R.load_roster()
    f = next(x for x in roster["fighters"] if x.id == "bashir")
    (tmp_path / "raw" / "bashir").mkdir(parents=True)
    sheet(GRID).save(tmp_path / "raw" / "bashir" / "parts.png")
    assert C.cut_fighter(roster, f, tmp_path / "raw", tmp_path / "rigs") is False   # template written
    out = tmp_path / "rigs" / "bashir"
    assert len(list((out / "_pieces").glob("*.png"))) == 12
    assert (out / "_preview.png").exists()
    req, _ = C.expected_parts(roster, f)
    (out / "labels.toml").write_text("\n".join(f"{p} = {i + 1}" for i, p in enumerate(req)))
    assert C.cut_fighter(roster, f, tmp_path / "raw", tmp_path / "rigs") is True
