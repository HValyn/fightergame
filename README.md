# Fightergame

An original 2D fighting game with a modern-Pakistan cast, for casual players: simple controls (ATTACK, SPECIAL,
SUPER), a deterministic frame-data simulation, an adaptive CPU. Built in **Godot 4.7** for **Android** (Google Play)
and **PC** (itch.io). Free, no ads, no in-app purchases. Goal and order of work: [docs/RELEASE_PLAN.md](docs/RELEASE_PLAN.md).
How the fight works: [docs/GAME_RULES.md](docs/GAME_RULES.md). Art, animation and audio: [docs/ART.md](docs/ART.md).

| Fighter | From | Style |
|---|---|---|
| **Hamza** | Lahore | rooftop kite runner, fights with a bamboo kite-catcher's pole; charkhi kite-string pull |
| **Bashir Pehlwan** | Gujranwala | akhara wrestler, armour and grabs |
| **Ali Changezi** | Quetta | karate, Kiai Wave projectile |
| **Sana** | Karachi | taekwondo delivery rider, kicks |
| **Palwasha** | Peshawar | squash champion, ball off the wall |
| **Mahnaz** | Gwadar | free-diver, parry and counter |

Fighters are **cutout rigs**: one painted parts sheet per fighter (Google Flow), cut into parts and posed from the
simulation state every frame. Weapons are being added fighter by fighter ([docs/WEAPONS.md](docs/WEAPONS.md)).

> **New to Godot?** Start with [docs/GODOT_FOR_PYTHON_DEVS.md](docs/GODOT_FOR_PYTHON_DEVS.md).
> **Contributing (people and AI assistants):** read [CONTRIBUTING.md](CONTRIBUTING.md) and [CLAUDE.md](CLAUDE.md) first.

## Repository layout

```
godot/                        the game (open this folder in Godot 4.7)
  data/characters/*.json      SOURCE OF TRUTH for stats, moves and frame data
  data/poses/*.json           rig poses (shared + per fighter), timed by frame data
  scripts/sim/                pure simulation: no nodes, no rendering, deterministic, 1 step = 1 frame @ 60 Hz
  scripts/view/               presentation: input (keyboard/gamepad/touch), rigs, sound; main.gd = screen flow
  scripts/view/fight/         the match on screen: camera, effects, world drawing, HUD
  scripts/view/ui/            menus as Control screens: title, main menu, character select, VS, options, pause
  assets/rigs/<id>/           built cutout rigs (rig.json + parts)
  assets/audio/               sfx + Karachi/Gwadar music synthesized (tools/audio/make_audio.py); Basant
                              music and announcer voice from Gemini (import_music.py, cut_announcer.py)
  assets/stages/              painted stages (tools/stages/import_stage.py)
  tests/                      headless GDScript tests (run_tests.gd runner)
  tools/                      soak, frame-data audit, frame lab, balance, hitbox check, pose gallery
tools/rig_art/                parts sheet -> rig pipeline (cut.py, pivots.py, build_rig.py, extras.py), roster.toml
tools/audio/make_audio.py     sound and music synthesis
scripts/                      run_godot_tests.sh, balance.sh, build_all.sh
docs/                         plans, testing, weapons, fighter briefs, review
```

## Running

```bash
godot --path godot                      # play (or open godot/project.godot in the editor and press F5)
godot --path godot -- --touch           # desktop with the on-screen touch controls (mouse = finger)
godot --path godot -- --autoplay        # CPU vs CPU; --mode=0 VS CPU, --seed=N, --hitboxes, --p1=hamza --p2=sana
```

**Controls**: arrows move/jump/crouch · **A** ATTACK (mash or hold = auto combo; down + A = low combo) ·
**S** SPECIAL (+ direction picks the special) · **D** SUPER (full meter) · double-tap = dash · hold back = guard
(down + back = crouch guard) · **Esc** pause · **F1** hitbox/frame-data overlay. Gamepad and phone touch controls
work the same way. The CPU, tests and tools use classic inputs (punch/kick, stick motions) for the same moves.

Matches are best of 3, 99-second rounds; a drawn round counts for both fighters.

## Tests

```bash
scripts/run_godot_tests.sh                                                    # simulation tests (headless)
godot --headless --path godot -s res://tools/soak.gd -- --matches=200         # invariant + rollback soak
godot --headless --path godot -s res://tools/frame_audit.gd -- --out=/tmp/audit.md   # frame-data audit
scripts/balance.sh                                                            # CPU vs CPU win-rate table
conda run -n pygame python -m pytest -q tools/rig_art/tests                   # rig pipeline tests
```

GitHub Actions runs all of it on every push, plus a 2,000-match soak nightly. See [docs/TESTING.md](docs/TESTING.md).

## Art: parts sheet → rig

Prompts come from `tools/rig_art/roster.toml` (`python tools/rig_art/rig_prompts.py prompts`). Per fighter: a
reference image, a parts sheet and a portrait from Google Flow, saved in `tools/rig_art/rig_raw/<id>/` (git-ignored).
Then `cut.py` (pieces), a hand-written `labels.toml` (piece → part), `pivots.py` (click the joints), and
`build_rig.py` → `godot/assets/rigs/<id>/`. A held weapon is painted by `extras.py` from `rigs/<id>/extras.json`.
Details: [docs/RIG_PLAN.md](docs/RIG_PLAN.md). Check poses by eye:
`godot --path godot -s res://tools/pose_gallery.gd -- --rig=hamza --out=/abs/path.png --zoom=3`.

## Exporting

`scripts/build_all.sh` builds Android (APK), Linux and Windows into `build/` (git-ignored). The version lives only
in `application/config/version` in `godot/project.godot`. One-time setup: Godot 4.7.2 export templates, Android
SDK + JDK 17 and a debug keystore in Godot's Editor Settings. Install on a phone: `adb install -r build/android/nokjhok-*.apk`.
Testers: [docs/TESTERS.md](docs/TESTERS.md). Before publishing see `docs/RELEASE_PLAN.md` phase 6 (package name,
release keystore).
