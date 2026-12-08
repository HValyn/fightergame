"""Model-sheet prompt generator tests."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import model_prompts as M  # noqa: E402


def test_release_six_get_three_views():
    fighters = M.release_fighters()
    assert [f.id for f in fighters] == list(M.RELEASE)
    for f in fighters:
        prompts = M.build_prompts(f)
        assert set(prompts) == set(M.VIEWS)
        for text in prompts.values():
            assert f.look in text and "A-pose" in text


def test_props_are_left_out_of_the_hands():
    palwasha = next(f for f in M.release_fighters() if f.id == "palwasha")
    assert "Leave out the squash racquet" in M.build_prompts(palwasha)["front"]


def test_markdown_lists_every_image():
    md = M.render_markdown()
    for fid in M.RELEASE:
        for view in M.VIEWS:
            assert f"model_raw/{fid}/{view}.png" in md
