"""Roster + prompt generator tests."""
import sys
from itertools import product
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import rig_prompts as R  # noqa: E402


@pytest.fixture
def roster():
    return R.load_roster()


def test_one_fighter_per_province_setting_gender(roster):
    combos = [(f.province, f.setting, f.gender) for f in roster["fighters"]]
    assert sorted(combos) == sorted(product(R.PROVINCES, ("urban", "rural"), ("male", "female")))


def test_ids_unique_and_safe(roster):
    ids = [f.id for f in roster["fighters"]]
    assert len(ids) == len(set(ids))
    assert all(i.isascii() and i.isidentifier() and i.islower() for i in ids)


def test_movesets_exist_and_are_not_shared(roster):
    used = [f.moveset for f in roster["fighters"] if f.moveset]
    assert len(used) == len(set(used))
    for m in used:
        assert (R.ROOT / "godot" / "data" / "characters" / f"{m}.json").exists()


def test_prompts_carry_look_key_and_every_part(roster):
    near, _far = R.part_names(roster["raw"]["skeleton"])
    for f in roster["fighters"]:
        p = R.build_prompts(roster, f)
        assert set(p) == set(R.IMAGES)
        assert f.look in p["reference"]
        assert all(f.key.upper() in text for text in p.values())
        assert "facing to the RIGHT" in p["reference"]
        assert all(part in p["parts"] for part in near + f.cloth + f.props)
        assert "exactly one of each part" in p["parts"]


def test_markdown_lists_every_image(roster, tmp_path):
    md = R.render_markdown(roster, raw_root=tmp_path)
    for f in roster["fighters"]:
        for img in R.IMAGES:
            assert f"- [ ] `rig_raw/{f.id}/{img}.png`" in md
    (tmp_path / "bashir").mkdir()
    (tmp_path / "bashir" / "reference.png").write_bytes(b"")
    assert "- [x] `rig_raw/bashir/reference.png`" in R.render_markdown(roster, raw_root=tmp_path)
    (tmp_path / "bashir" / "parts.jpg").write_bytes(b"")
    assert R.raw_file(roster["fighters"][2], "parts", tmp_path).suffix == ".jpg"


def test_agent_prompt_covers_every_fighter_once(roster):
    text = R.build_agent_prompt(roster)
    order = R.agent_order(roster["fighters"])
    assert [f.id for f in order[:3]] == list(R.FIRST_FIGHTERS)
    assert sorted(f.id for f in order) == sorted(f.id for f in roster["fighters"])
    for f in roster["fighters"]:
        assert f.look in text
        assert f"id: {f.id} |" in text
        assert f.key.upper() in text
        assert all(x in text for x in f.cloth + f.props)
    assert "facing to the RIGHT" in text


SIX = {"hamza", "bashir", "ali", "sana", "palwasha", "mahnaz"}


def test_v2_is_the_six_newly_designed_without_weapons():
    old = {f.id: f for f in R.load_roster(art="v1")["fighters"]}
    new = {f.id: f for f in R.load_roster(art="v2")["fighters"]}
    assert set(new) == SIX and len(old) == 16
    for f in new.values():
        assert f.look != old[f.id].look and f.look.startswith(f.name.split()[0])
        assert not any(w in f.look.lower() for w in ("racquet", "club", "pink", "langot", "magenta"))
        assert "down to the ankle" in f.look or "at the ankle" in f.look     # covered legs, everyone
    assert not new["palwasha"].props and not new["bashir"].props


def test_v2_references_attach_nothing_and_ask_for_cover():
    roster = R.load_roster(art="v2")
    md = R.render_v2_markdown(roster)
    assert "_old" not in md and md.count("Attach nothing") == 6
    assert md.count(roster["raw"]["style"]["cover"]) == 6
    assert md.count("no skin-coloured circle") == 6


def test_v2_markdown_has_every_picture():
    md = R.render_v2_markdown(R.load_roster(art="v2"))
    for i in SIX:
        assert f"rig_raw/v2/{i}/reference.png" in md and f"rig_raw/v2/{i}/parts.png" in md
    weapons = {k: w for k, w in R.load_weapons()[1].items() if w["fighter"] in SIX}
    assert {w["fighter"] for w in weapons.values()} == SIX - {"ali"}
    assert all(f"rig_raw/v2/weapons/{w}.png" in md for w in weapons)
    assert md.count("```text") == 17


def test_story_markdown_has_villains_weapons_and_eight_portraits():
    md = R.render_story_markdown(R.load_roster(art="v2"))
    cast, bgs = R.load_story_cast()
    assert {f.id for f in cast} == {"jalal", "pahar"}
    for f in cast:
        assert f"rig_raw/v2/{f.id}/reference.png" in md and f"rig_raw/v2/{f.id}/parts.png" in md
    for w in ("gurz", "cane"):
        assert f"rig_raw/v2/weapons/{w}.png" in md
    for i in SIX | {"jalal", "pahar"}:
        assert f"rig_raw/v2/{i}/portrait.png" in md and i in bgs
    assert md.count("```text") == 2 + 2 + 2 + 8
    assert "magenta" not in " ".join(bgs.values()).lower()     # portraits sit on their own colour, never the key
