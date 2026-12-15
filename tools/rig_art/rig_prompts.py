"""
Prompts for the Skeleton2D (cutout) art route.

Each fighter needs three generated images instead of ~80 animation frames:

    rig_raw/<id>/reference.png   full body, the approved look            (generate FIRST; never cut)
    rig_raw/<id>/parts.png       body parts laid out separately          (attach reference; this is what gets cut)
    rig_raw/<id>/portrait.png    select-screen portrait                  (attach reference)

.png or .jpg both work. Far-side limbs are darkened copies of the near ones (no separate image).
The parts are cut out and placed on the shared Godot skeleton; the animation lives in the rig.
See docs/RIG_PLAN.md for the rest of the pipeline.

    python tools/rig_art/rig_prompts.py prompts   # -> tools/rig_art/prompts/RIG_PROMPTS.md
    python tools/rig_art/rig_prompts.py agent     # -> prompts/FLOW_AGENT_PROMPT.md (one prompt, all fighters)
    python tools/rig_art/rig_prompts.py v2        # -> prompts/V2_PROMPTS.md (the six redrawn + their weapons)
    python tools/rig_art/rig_prompts.py story     # -> prompts/STORY_PROMPTS.md (Jalal, Pahar, their weapons,
                                                  #    portraits of all eight; story_cast.toml)
    python tools/rig_art/rig_prompts.py status

Version 2 of the art (the six redrawn, weapons separate) lives beside version 1. Set RIG_ART=v2 for every tool in this
folder: it reads rig_raw/v2/<id>/, keeps its work in rigs_v2/ and writes godot/assets/rigs_v2/. The game shows either.
"""
from __future__ import annotations

import argparse
import os
import sys
import tomllib
from dataclasses import dataclass, field
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ROSTER = HERE / "roster.toml"
ART = os.environ.get("RIG_ART", "v1")
if ART not in ("v1", "v2"):
    raise SystemExit(f"RIG_ART must be v1 or v2, not {ART!r}")
SUFFIX = "" if ART == "v1" else "_v2"
RAW_V1 = HERE / "rig_raw"
RAW_V2 = RAW_V1 / "v2"
RAW = RAW_V1 if ART == "v1" else RAW_V2
WEAPONS = HERE / "weapons.toml"
PROMPTS_OUT = HERE / "prompts" / "RIG_PROMPTS.md"
AGENT_OUT = HERE / "prompts" / "FLOW_AGENT_PROMPT.md"
V2_OUT = HERE / "prompts" / "V2_PROMPTS.md"
STORY_CAST = HERE / "story_cast.toml"
STORY_OUT = HERE / "prompts" / "STORY_PROMPTS.md"

PROVINCES = ("Punjab", "Sindh", "Khyber Pakhtunkhwa", "Balochistan")
IMAGES = ("reference", "parts", "portrait")
RAW_EXTS = (".png", ".jpg", ".jpeg", ".webp")
KEY_NAMES = {"#FF00FF": "magenta", "#00FF00": "green", "#0000FF": "blue"}


@dataclass
class Fighter:
    id: str
    name: str
    title: str
    province: str
    place: str
    setting: str
    gender: str
    look: str
    style: str
    moveset: str = ""
    key: str = "#FF00FF"
    cloth: list[str] = field(default_factory=list)
    props: list[str] = field(default_factory=list)
    rig: str = "medium"
    v2_parts_note: str = ""


def load_roster(path: Path = ROSTER, art: str = ART) -> dict:
    """The fighters; with art="v2" only those that have a "v2_look", with it and the version 2 pieces."""
    raw = tomllib.loads(path.read_text())
    default_key = raw["style"].get("default_key", "#FF00FF")
    if art == "v2":
        raw["style"]["preamble"] += ", " + raw["style"]["flair"]
    fighters = []
    for f in raw["fighter"]:
        f = dict(f)
        v2 = {k: f.pop("v2_" + k, f.get(k)) for k in ("cloth", "props")}
        v2_look = f.pop("v2_look", "")
        if art == "v2":
            if not v2_look:
                continue
            f.update(v2, look=v2_look)
        f.setdefault("key", default_key)
        fighters.append(Fighter(**f))
    return {"raw": raw, "fighters": fighters}


def part_names(skel: dict) -> tuple[list[str], list[str]]:
    near = list(skel["core"]) + [f"near {p.replace('_', ' ')}" for p in skel["limbs"]]
    far = [f"far {p.replace('_', ' ')}" for p in skel["limbs"]]
    return near, far


def _bg(key: str) -> str:
    return f"flat solid pure {KEY_NAMES.get(key.upper(), key)} {key.upper()} background"


def build_prompts(roster: dict, f: Fighter) -> dict[str, str]:
    st = roster["raw"]["style"]
    near, _far = part_names(roster["raw"]["skeleton"])
    bg = _bg(f.key)
    same = "Use the attached reference image: the exact same character, same outfit, colours, proportions and art style"
    layout = ("each part drawn in strict side view facing right at the same scale as the reference, "
              "laid out flat in a loose grid with wide empty gaps so that no two parts touch or overlap, "
              "every part has extra rounded material at its joint ends so it can tuck under the neighbouring part "
              "when rotated (round shoulder cap, round elbow, round knee, round hip), "
              "exactly one of each part, no duplicates, no faded or ghost copy of the whole character in the background, "
              "nothing cropped, no labels, no text, no arrows")
    extras = f.cloth + f.props
    extra_txt = (f", plus these as their own separate pieces: {', '.join(extras)}" if extras else "")
    return {
        "reference": ". ".join([
            st["preamble"],
            "Character design reference for a rigged 2D fighter: " + f.look,
            st["rig_pose"] + ", " + bg,
        ]) + ".",
        "parts": ". ".join([
            st["preamble"],
            same,
            "Character parts sheet for 2D cutout animation, the character broken into separate body parts: "
            + ", ".join(near) + extra_txt,
            "The head piece includes the neck; the chest piece runs from shoulders to waist; "
            "the pelvis piece carries the waistband and the top of the lower garment",
            layout + ", " + bg,
        ]) + ".",
        "portrait": ". ".join([
            st["preamble"],
            same,
            "Head and shoulders portrait, three-quarter view, determined expression, " + bg + ", no text",
        ]) + ".",
    }


FIRST_FIGHTERS = ("hamza", "bashir", "ali")  # docs/RIG_PLAN.md step 6
RIG_ORDER = {"easy": 0, "medium": 1, "hard": 2}


def agent_order(fighters: list[Fighter]) -> list[Fighter]:
    """Plan's first fighters, then the rest easiest rig first (stable within a difficulty)."""
    first = [f for fid in FIRST_FIGHTERS for f in fighters if f.id == fid]
    rest = sorted((f for f in fighters if f.id not in FIRST_FIGHTERS), key=lambda f: RIG_ORDER[f.rig])
    return first + rest


def build_agent_prompt(roster: dict) -> str:
    """One prompt for the Google Flow agent that covers every image for every fighter."""
    st = roster["raw"]["style"]
    skel = roster["raw"]["skeleton"]
    parts = list(skel["core"]) + [p.replace("_", " ") for p in skel["limbs"]]
    fighters = agent_order(roster["fighters"])
    n = len(fighters)
    lines = [
        f"You are producing the character art for a 2D fighting game: {n} fighters, 3 images each "
        f"({n * 3} images). The art will be cut into pieces and animated with a skeleton, so the rules below "
        "matter more than beauty. Work through the fighters in the order listed, one fighter at a time, "
        "and finish all 3 images of a fighter before starting the next.",
        "",
        "SHARED STYLE (every image, every fighter, keep it identical across the whole roster): " + st["preamble"] + ".",
        "",
        "FOR EACH FIGHTER, MAKE THESE 3 IMAGES IN THIS ORDER:",
        "",
        "1. <id>_reference (tall 9:16). Full-body character design: the fighter's LOOK below, "
        + st["rig_pose"] + ". Solid background in the fighter's KEY colour. "
        "This image defines the fighter; regenerate until it matches the look, faces right and nothing is cropped.",
        "",
        "2. <id>_parts (tall 9:16). Use <id>_reference as the ingredient/reference image: exact same character, "
        "outfit, colours, proportions and art style. A parts sheet for cutout animation: the character broken into "
        "separate pieces: " + ", ".join(parts) + ", plus the fighter's EXTRA PIECES. "
        "Draw only ONE arm (upper arm, forearm, hand) and ONE leg (thigh, shin, foot): the near-side ones; "
        "the far side is made in the game from copies. "
        "The head piece includes the neck; the chest runs from shoulders to waist; the pelvis carries the waistband "
        "and the top of the lower garment. Every piece in strict side view facing right, at the same scale as the "
        "reference, laid out flat in a loose grid with wide empty gaps so no two pieces touch or overlap. "
        "Every piece has extra rounded material at its joint ends (round shoulder cap, elbow, knee, hip) so it can "
        "tuck under its neighbour when rotated. Exactly one of each piece, no duplicates, no faded or ghost copy "
        "of the whole body in the background, nothing cropped, no labels, no numbers, no text, no arrows. "
        "Solid background in the fighter's KEY colour.",
        "",
        "3. <id>_portrait (square 1:1). Use <id>_reference as the ingredient/reference image, same character. "
        "Head-and-shoulders portrait, three-quarter view, determined expression, solid background in the "
        "fighter's KEY colour, no text.",
        "",
        "BACKGROUND RULE: the KEY background must be one flat, pure, even colour edge to edge: no gradient, "
        "no texture, no vignette, no floor, no shadow. The key colour must not appear anywhere on the character.",
        "",
        "QUALITY CHECK before moving on (regenerate the image if any of these fail): character faces right; "
        "nothing cut off at the image edge; on the parts sheet every listed piece is present exactly once and "
        "no two pieces touch; no ghost body; no text; the fighter looks like the same person in all 3 images.",
        "",
        "NAMING: name or caption every result exactly <id>_reference, <id>_parts or <id>_portrait "
        "(for example hamza_parts) so the files can be sorted afterwards.",
        "",
        "FIGHTERS:",
    ]
    for i, f in enumerate(fighters, 1):
        extras = f.cloth + f.props
        lines += [
            "",
            f"{i}. id: {f.id} | {f.name}, {f.title} ({f.place}, {f.province})",
            f"   KEY: pure {KEY_NAMES.get(f.key.upper(), f.key)} {f.key.upper()}",
            f"   LOOK: {f.look}",
            f"   EXTRA PIECES: {', '.join(extras) if extras else 'none'}",
        ]
    return "\n".join(lines) + "\n"


def render_agent_markdown(roster: dict) -> str:
    return "\n".join([
        "# Google Flow agent prompt (all fighters, one prompt)",
        "",
        "Generated by `tools/rig_art/rig_prompts.py agent`. Do not edit; edit `roster.toml`.",
        "",
        "Paste everything inside the code block into the Flow agent. Then save each result as",
        "`tools/rig_art/rig_raw/<id>/reference.png`, `parts.png`, `portrait.png` (`.jpg` is fine too).",
        "Check progress with `python tools/rig_art/rig_prompts.py status`.",
        "",
        "```text",
        build_agent_prompt(roster).rstrip("\n"),
        "```",
        "",
    ])


def load_weapons(path: Path = WEAPONS) -> tuple[dict, dict[str, dict]]:
    """(style, {weapon id: its entry}) from weapons.toml."""
    raw = tomllib.loads(path.read_text())
    return raw.pop("style"), raw


def weapon_prompt(style: dict, w: dict, key: str = "#FF00FF") -> str:
    return ". ".join([style["preamble"], "A weapon on its own: " + w["look"], style["layout"] + ", " + _bg(key)]) + "."


def render_v2_markdown(roster: dict) -> str:
    """Version 2: new designs of the six, made without the old pictures, weapons apart."""
    st = roster["raw"]["style"]
    style, weapons = load_weapons()
    out = [
        "# Version 2 prompts: the six, newly designed, and their weapons",
        "",
        "Generated by `tools/rig_art/rig_prompts.py v2`. Do not edit; edit `roster.toml` and `weapons.toml`.",
        "",
        "17 images, in three rounds. Stop after round 1 and look at all six next to each other before going on.",
        "",
        "1. **References (6).** Attach **nothing** (with the old picture attached, the model just copies it). Make all",
        "   six in one sitting so the style matches. Save as `rig_raw/v2/<id>/reference.png`. Re-roll if you count more",
        "   than two arms or legs, skin shows where cloth should be, the fighter faces left, or anything is pink.",
        "2. **Parts sheets (6).** Attach the new reference you picked. Save as `rig_raw/v2/<id>/parts.png`.",
        "   Re-roll if two pieces touch, a piece is missing or doubled, the hand is open,",
        "   or a joint end shows a hole, a cut line or a skin-coloured circle (Palwasha's bare hip came from one).",
        "3. **Weapons (5).** Nothing to attach. Save as `rig_raw/v2/weapons/<weapon>.png`.",
        "",
        "`.jpg` is fine too. All folders are under `tools/rig_art/`. Portraits wait until the new art has won.",
        "",
        "## Round 1: references",
        "",
    ]
    for f in roster["fighters"]:
        text = build_prompts(roster, f)["reference"]
        out += [f"### {f.name}", "", f"Attach nothing → save `rig_raw/v2/{f.id}/reference.png`", "",
                "```text", text + " " + st["cover"] + ". " + st["anatomy"] + ".", "```", ""]
    out += ["## Round 2: parts sheets", ""]
    for f in roster["fighters"]:
        text = build_prompts(roster, f)["parts"]
        out += [f"### {f.name}", "", f"Attach the new `{f.id}/reference.png` → save `rig_raw/v2/{f.id}/parts.png`", "",
                "```text", text + " Draw only one arm and one leg, the near-side ones; " + st["grip_hand"] + ". " + st["joints"] + "."
                + (f" {f.v2_parts_note}." if f.v2_parts_note else ""), "```", ""]
    out += ["## Round 3: weapons", ""]
    six = {f.id for f in roster["fighters"]}
    for wid, w in weapons.items():
        if w["fighter"] not in six:
            continue                       # the story villains' weapons are in STORY_PROMPTS.md
        out += [f"### {w['name']} (`{wid}`, {w['fighter'].title()})", "", f"Save `rig_raw/v2/weapons/{wid}.png`", "",
                "```text", weapon_prompt(style, w), "```", ""]
    return "\n".join(out)


def load_story_cast(path: Path = STORY_CAST) -> tuple[list[Fighter], dict[str, str]]:
    """Story mode's villains (as Fighters) and the portrait background of every fighter id."""
    raw = tomllib.loads(path.read_text())
    cast, bgs = [], dict(raw.get("portrait_bg", {}))
    for f in raw["fighter"]:
        f = dict(f)
        bgs[f["id"]] = f.pop("portrait_bg")
        f["v2_parts_note"] = f.pop("parts_note", "")
        cast.append(Fighter(**f))
    return cast, bgs


def rig_fighters(roster: dict) -> list[Fighter]:
    """Every fighter the rig tools can work on: the roster, plus story mode's villains in version 2."""
    return roster["fighters"] + (load_story_cast()[0] if ART == "v2" else [])


def portrait_prompt(st: dict, f: Fighter, weapon: dict | None, bg: str) -> str:
    held = (f"holding the {weapon['name'].lower()} from the second attached picture (the same object, same colours) "
            "in a natural, confident grip" if weapon else "hands in a ready fighting guard")
    return ". ".join([
        st["preamble"] + ", " + st["flair"],
        "Use the attached reference image: the exact same character, same face, outfit, colours and proportions",
        f"Select-screen portrait for a fighting game: {f.name}, waist-up, three-quarter view, turned slightly to the "
        f"right, {held}, an expression that fits: {f.title.lower()}",
        f"Square 1:1 image, the character centred and filling most of the frame, {bg} background, no other objects, "
        "no text, no logo, no watermark",
        st["cover"],
    ]) + "."


def render_story_markdown(roster: dict) -> str:
    """Story mode: the two villains (reference, parts sheet), their weapons, and portraits of all eight."""
    st = roster["raw"]["style"]
    style, weapons = load_weapons()
    cast, bgs = load_story_cast()
    # build_prompts adds the v2 flair only through load_roster(art="v2"), which `roster` already is
    held = {w["fighter"]: (wid, w) for wid, w in weapons.items()}
    out = [
        "# Story mode prompts: Seth Jalal, Pahar, their weapons, and new portraits",
        "",
        "Generated by `tools/rig_art/rig_prompts.py story`. Do not edit; edit `story_cast.toml` and `weapons.toml`.",
        "The story is `docs/STORY.md`. Same rules and steps as the six (`V2_PROMPTS.md`). Folders are under",
        "`tools/rig_art/`; `.jpg` is fine.",
        "",
        "1. **References (2).** Attach **nothing**. Save as `rig_raw/v2/<id>/reference.png`. Re-roll if you count more",
        "   than two arms or legs, skin shows where cloth should be, he faces left, or anything is pink.",
        "2. **Parts sheets (2).** Attach the reference you picked. Save as `rig_raw/v2/<id>/parts.png`.",
        "3. **Weapons (2).** Attach nothing. Save as `rig_raw/v2/weapons/<weapon>.png`.",
        "4. **Portraits (8).** Attach the fighter's new reference **and** their weapon picture (`rig_raw/v2/weapons/`;",
        "   Ali has none). Save as `rig_raw/v2/<id>/portrait.png`. All eight in one sitting so they match.",
        "",
        "## 1. References",
        "",
    ]
    for f in cast:
        text = build_prompts(roster, f)["reference"]
        out += [f"### {f.name}, {f.title}", "", f"Attach nothing → save `rig_raw/v2/{f.id}/reference.png`", "",
                "```text", text + " " + st["cover"] + ". " + st["anatomy"] + ".", "```", ""]
    out += ["## 2. Parts sheets", ""]
    for f in cast:
        text = build_prompts(roster, f)["parts"]
        out += [f"### {f.name}", "", f"Attach `{f.id}/reference.png` → save `rig_raw/v2/{f.id}/parts.png`", "",
                "```text", text + " Draw only one arm and one leg, the near-side ones; " + st["grip_hand"] + ". "
                + st["joints"] + "." + (f" {f.v2_parts_note}." if f.v2_parts_note else ""), "```", ""]
    out += ["## 3. Weapons", ""]
    for wid, w in weapons.items():
        if w["fighter"] in {f.id for f in cast}:
            out += [f"### {w['name']} (`{wid}`)", "", f"Save `rig_raw/v2/weapons/{wid}.png`", "",
                    "```text", weapon_prompt(style, w), "```", ""]
    out += ["## 4. Portraits (all eight)", ""]
    for f in roster["fighters"] + cast:
        wid, w = held.get(f.id, (None, None))
        attach = f"`{f.id}/reference.png`" + (f" + `weapons/{wid}.png`" if wid else "")
        out += [f"### {f.name}", "", f"Attach {attach} → save `rig_raw/v2/{f.id}/portrait.png`", "",
                "```text", portrait_prompt(st, f, w, bgs[f.id]), "```", ""]
    return "\n".join(out)


def raw_file(f: Fighter, image: str, raw_root: Path = RAW) -> Path:
    """The raw image if it exists in any accepted format, else the .png path it should have."""
    for ext in RAW_EXTS:
        p = raw_root / f.id / f"{image}{ext}"
        if p.exists():
            return p
    return raw_root / f.id / f"{image}.png"


def render_markdown(roster: dict, raw_root: Path = RAW) -> str:
    out = [
        "# Rig art prompts (Skeleton2D route)",
        "",
        "Generated by `tools/rig_art/rig_prompts.py prompts`. Do not edit; edit `roster.toml`.",
        "",
        "## How to use",
        "",
        "1. Open Google Flow (or Gemini) with the best image model on offer.",
        "2. Generate the **reference** first. It defines the fighter. Re-roll until it is a clean side view facing right, "
        "arms slightly away from the body, nothing cut off. Save it as `rig_raw/<id>/reference.png`.",
        "   The reference is only the approved look and an assembly guide; it is never cut, so a three-quarter view is OK.",
        "3. Attach `reference.png` as an ingredient/reference image for the parts sheet and the portrait.",
        "4. Parts sheet: this is what gets cut. Re-roll if pieces touch, a part is missing or appears twice, "
        "or a faint ghost of the whole body shows in the background. Missing pieces can be generated on their own "
        "afterwards (same prompt, ask for one part). Far-side limbs are made from the near ones, so don't generate them.",
        "5. Real photos help most: attach a photo of the actual garment or pattern (pakol, ajrak, phulkari, "
        "Swati embroidery, Baloch pudo pocket) next to the reference when the model gets it wrong.",
        "",
        "Rig the `easy` fighters first. `hard` ones have a lot of loose cloth that needs mesh deformation.",
        "",
        "| Province | Urban male | Urban female | Rural male | Rural female |",
        "|---|---|---|---|---|",
    ]
    fs = roster["fighters"]
    for prov in PROVINCES:
        cells = []
        for setting, gender in (("urban", "male"), ("urban", "female"), ("rural", "male"), ("rural", "female")):
            match = [f for f in fs if f.province == prov and f.setting == setting and f.gender == gender]
            cells.append(", ".join(f"[{f.name}](#{f.id}) ({f.rig})" for f in match) or "-")
        out.append(f"| {prov} | " + " | ".join(cells) + " |")
    out.append("")
    for prov in PROVINCES:
        out += [f"## {prov}", ""]
        for f in [f for f in fs if f.province == prov]:
            out += [
                f'<a id="{f.id}"></a>',
                f"### {f.name}: {f.title} (`{f.id}`)",
                "",
                f"*{f.setting.title()} {f.gender}, {f.place}.* Rig: **{f.rig}**. "
                + (f"Takes over `{f.moveset}.json` frame data." if f.moveset else "Moves not designed yet."),
                "",
                f"Style: {f.style}",
                "",
            ]
            if f.cloth or f.props:
                out += [f"Separate pieces: {', '.join(f.cloth + f.props)}", ""]
            for img, text in build_prompts(roster, f).items():
                done = "x" if raw_file(f, img, raw_root).exists() else " "
                out += [f"- [{done}] `rig_raw/{f.id}/{img}.png`", "", "  ```", f"  {text}", "  ```", ""]
    return "\n".join(out)


def cmd_prompts(roster: dict) -> None:
    PROMPTS_OUT.parent.mkdir(parents=True, exist_ok=True)
    PROMPTS_OUT.write_text(render_markdown(roster))
    n = len(roster["fighters"]) * len(IMAGES)
    print(f"wrote {PROMPTS_OUT.relative_to(ROOT)} ({len(roster['fighters'])} fighters, {n} images)")


def cmd_agent(roster: dict) -> None:
    AGENT_OUT.parent.mkdir(parents=True, exist_ok=True)
    AGENT_OUT.write_text(render_agent_markdown(roster))
    print(f"wrote {AGENT_OUT.relative_to(ROOT)} (one prompt, {len(roster['fighters'])} fighters)")


def cmd_v2(_roster: dict) -> None:
    roster = load_roster(art="v2")
    V2_OUT.write_text(render_v2_markdown(roster))
    for d in [RAW_V2 / "weapons"] + [RAW_V2 / f.id for f in roster["fighters"]]:
        d.mkdir(parents=True, exist_ok=True)
    print(f"wrote {V2_OUT.relative_to(ROOT)}")


def cmd_story(_roster: dict) -> None:
    roster = load_roster(art="v2")
    STORY_OUT.write_text(render_story_markdown(roster))
    for f in load_story_cast()[0]:
        (RAW_V2 / f.id).mkdir(parents=True, exist_ok=True)
    print(f"wrote {STORY_OUT.relative_to(ROOT)}")


def pipeline_stage(f: Fighter) -> str:
    """How far the rig pipeline got: cut -> labelled -> pivoted -> built (docs/RIG_PLAN.md steps 1-3)."""
    rig = HERE / f"rigs{SUFFIX}" / f.id
    if (ROOT / "godot" / "assets" / f"rigs{SUFFIX}" / f.id / "rig.json").exists():
        return "built"
    if (rig / "pivots.json").exists():
        return "pivoted"
    if (rig / "labels.toml").exists() and "= 0" not in (rig / "labels.toml").read_text():
        return "labelled"
    if (rig / "_pieces").exists():
        return "cut"
    return "-"


def cmd_status(roster: dict) -> None:
    for f in roster["fighters"]:
        have = [i for i in IMAGES if raw_file(f, i).exists()]
        missing = [i for i in IMAGES if i not in have]
        mark = "images ok" if not missing else f"missing {', '.join(missing)}"
        print(f"  {f.id:<10} {f.province:<19} {f.setting:<5} {f.gender:<6} {f.rig:<6} {mark:<12} {pipeline_stage(f)}")
    if ART == "v2":
        for wid in load_weapons()[1]:
            have = any((RAW / "weapons" / f"{wid}{e}").exists() for e in RAW_EXTS)
            print(f"  weapon {wid:<15} {'image ok' if have else 'missing'}")


def main(argv=None) -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("command", choices=["prompts", "agent", "v2", "story", "status"])
    args = ap.parse_args(argv)
    roster = load_roster()
    {"prompts": cmd_prompts, "agent": cmd_agent, "v2": cmd_v2, "story": cmd_story,
     "status": cmd_status}[args.command](roster)


if __name__ == "__main__":
    sys.exit(main())
