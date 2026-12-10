# Notes for Claude sessions

**The goal and the order of work are in `docs/RELEASE_PLAN.md`** (free 1.0, 6 fighters, Google Play + itch.io). Work on
the first unchecked item of the current phase and tick boxes when done. Read `README.md` for layout, commands and controls. The user knows Python well but is new to Godot: explain Godot-specific steps, and keep `docs/GODOT_FOR_PYTHON_DEVS.md` current when workflows change. This file holds the things that aren't obvious from the code.

## Environment
- Python: conda env **`pygame`** (`conda run -n pygame ...`). It has pygame, pytest, Pillow, numpy, scipy, matplotlib
  (numpy/scipy/matplotlib added 2026-11-30 for `tools/rig_art/`; pivots.py needs a display for its click window).
  `conda run` does **not** forward stdin, so write scripts to files instead of piping heredocs to it.
- Godot **4.7.2** binary is `godot` (~/.local/bin; reinstalled 2026-11-30 from the official release). Export templates
  are installed (2026-12-07); Android SDK in ~/Android/Sdk, JDK 17. Build with `scripts/build_all.sh`.
- A display is available (X/Wayland), so real screenshots work:
  `godot --path godot -- --autoplay --seed=4 --screenshot=/abs/path.png --shot-frame=300`
  (`--mode=0` = VS CPU with the touch UI if `--touch`; headless runs can't screenshot).
  Add `--disable-vsync` (before `--`): when the game window isn't visible the compositor stops presenting it and
  vsync stalls the game at a few frames per second, so `--shot-frame` never arrives. `--resolution 1517x700`
  = the user's 19.5:9 phone (stretch aspect is `expand`).
- After adding a new `class_name` script or new PNGs, run `godot --headless --path godot --import`
  or the test runner fails with "Could not find type".
- **3D pilot tools (Phase 2R, set up 2026-12-09)**, outside the repo in `~/opt`: Blender 5.2.5 LTS (portable,
  `~/opt/blender-5.2.5-linux-x64`, linked as `blender` in ~/.local/bin), TRELLIS source in `~/opt/TRELLIS`
  (tarball, not a git clone), extension sources in `~/opt/ext`. Conda env **`trellis`**: CPython 3.10, torch 2.4.0
  cu121, xformers, cuda-nvcc **12.4** and gcc 12 from conda-forge (system gcc 15 is too new for nvcc).
  `tools/model_art/run_pilot.sh <id>` does everything unattended (re-runnable; log in `~/opt/pilot.log`).
  Pitfalls hit while setting it up: mixing conda-forge into a defaults env swapped Python for **GraalPy** (no ssl,
  no torch); always pin `"python=3.10.*=*_cpython"`. Plain `cuda-toolkit` from conda-forge gives CUDA 13; pin
  `cuda-version=12.4`. kaolin 0.17 needs **numpy<2** (opencv-python-headless<4.11). GitHub git clones drop on
  this network: use codeload tarballs with curl retries.
  GPU: RTX 4070 Ti SUPER, 16 GB (just enough for TRELLIS); other people's jobs sometimes use it, so
  `make_model.py` waits for 13 GB free.
- GDScript is strictly typed here: `:=` on an untyped value (Dictionary/Array element, untyped loop var) is a
  parse error. Use `var x: T = ...` or typed loops `for p: int in [...]`.

## Architecture rules
- `godot/scripts/sim/` is pure logic: no Nodes, no rendering, no wall clock, no global RNG.
  `MatchSim.step()` = one 60 Hz frame. AI uses its own seeded `RandomNumberGenerator`.
  Determinism is tested (CPU vs CPU twice → identical result). Keep it that way. It's what makes replays,
  rollback netcode and the tests possible.
- `godot/scripts/view/` only reads sim state; effects come from `FighterSim.events`. Events are written onto the
  *defender* during the attacker's update, so they are cleared once per frame in `MatchSim.step()`, never inside
  `FighterSim.update()` (that used to wipe P1's hits). Stepping fighters directly? Call `clear_events()`.
- `godot/data/characters/*.json` is the **source of truth** for moves/frame data. `tools/export_characters.py`
  would overwrite them from the prototype, so only run it deliberately.
- Directions in `InputFrame` are screen-absolute; `MotionDetector` normalises them by facing (templates are
  written for a right-facing fighter).

## Testing tools (see docs/TESTING.md)
- CI: `.github/workflows/tests.yml` (Python tests, Godot tests, 50-match soak, frame-data audit; nightly 2,000-match soak).
- `godot/tools/sim_state.gd` (SimState) saves/restores/hashes a whole MatchSim by reflection. A new sim variable
  that can't be captured shows up as a rollback-check failure in the soak.
- `godot/tools/soak_runner.gd` = invariant fuzzing; `godot/tools/frame_lab.gd` = moves measured in the real sim
  (advantage, punishers, combo + infinite search). Measure, don't compute: the JSON formulas are off (see the
  F1 overlay issue in docs/TESTING.md).
- `scripts/balance.sh` = CPU vs CPU win-rate table (all cores, seconds). It measures the generic CPU, so find
  out which moves deal the damage before retuning; a CPU blind spot looks exactly like an overpowered fighter.
- Known issues are listed in docs/TESTING.md. The audit fails CI on any infinite combo (no `--allow-infinites`).
- Locally the Godot binary may not be on PATH in cloud sessions: `GODOT=/path/to/godot scripts/run_godot_tests.sh`.

## Gameplay decisions (made while fixing the prototype; tests encode them)
- Guard = hold away from the attacker **by position** (cross-ups work). Plain down does not guard.
  Lows need a crouch guard, overheads a standing guard. Throws are unblockable and beat armor.
- Specials need a fresh button press; the motion must finish within 8 frames of the press and is consumed after use.
- Cancels need a fresh/buffered press inside the cancel window, only after the attack connected.
- Hitstop freezes both fighters; knockback applies after it.
- Draws: a drawn round (time-out with equal health, double KO) counts for both players; both at 2 = drawn match
  (`match_over`, `match_winner == 0`). Matches always end within 3 rounds.
- Anti-infinite rules: a chain can't reuse a move (`chain_used`, reset by any attack started from neutral);
  throws whiff on a fighter in hitstun/knockdown/blockstun; corner pushback moves the attacker when the defender
  is within `CORNER_RANGE` of the wall.
- Godot-only additions (the prototype declared these properties but ignored them): projectiles (one per player,
  opposing ones cancel), `invincible_startup`, `invincible_all`, `low_profile` (evades HIGH), `armor`
  (`armor_hits` per move, takes damage but no stun), `teleport_behind`, `airborne` hop, back-dash invincibility.
- Wall-bounce projectiles (Palwasha): `projectile.bounces` = wall bounces, `projectile.back` = hit backward. A ball
  coming back off a wall hits from behind; **rear guard**: holding toward the opponent blocks a *projectile* from
  behind (only projectiles can come from behind without the fighter turning round, so it never blocks melee).
- Super meter (max 100) carries over between rounds of a match (reset only at match start). Landing a hit gives
  5 + damage/4, taking one gives 4, blocks give 2-3. Supers cost meter (Hamza's: 100); the CPU spends it.
- **Players use simple controls** (2026-12-08, casual audience): `FighterSim.simple_controls` = ATTACK (`punch`)
  runs the fighter's `auto_combo` (hold or mash; each step is a cancel, so it needs the last hit to connect),
  SPECIAL + direction picks a special by its `"simple"` key, SUPER (`super_btn`), double-tap = dash. The CPU, tests
  and tools keep the classic inputs (motions); both reach the same moves. Auto combos must be *measured* to connect
  (`tests/test_simple_controls.gd`). Tools that script a human side must set `simple_controls = false`.
- Parry (Mahnaz): a stance move with the `parry` property; a melee/projectile hit during its active frames does
  nothing, and melee starts its `counter` move (in the character's `extras` list). Throws beat it.
- Adaptive CPU: `AIController.skill` is a float (-1 BEGINNER .. 3 BRUTAL); `MatchSim.adaptive_cpu` moves it
  between rounds; main.gd carries it between matches.
- Not simulated yet: `wall_bounce`, `ground_bounce`; `chip_kills` exists.

## Audio
- `tools/audio/make_audio.py` synthesizes every sfx (`godot/assets/audio/sfx/*.wav`) and music loop
  (`godot/assets/audio/music/*.ogg`); a recorded file with the same name replaces a generated one.
- `scripts/view/sound_director.gd` plays them from `FighterSim.events` and frame-to-frame state changes. Sound must
  stay out of `scripts/sim/`. Hit tiers (`SoundDirector.hit_tier`) are shared with the hit sparks in `main.gd`.
- I can't hear: check generated audio by plotting waveforms/spectrograms, and ask the user to listen.

## Art pipeline
- `tools/sprite_pipeline/pipeline.py` + `art_spec.toml`. Manifest format is documented at the top of
  `godot/scripts/view/sprite_set.gd`; the pipeline and that file must agree.
- Raw Flow images go in `tools/sprite_pipeline/flow_raw/` (git-ignored). `prompts/PROMPTS.md` is generated, so edit the spec instead.
- Sprite frames face right, feet at `anchor`, drawn at `scale` (0.5 = 2x supersampled).
- A held prop drawn the wrong way round: `"rotate": 180` on the part in `tools/rig_art/rigs/<id>/pivots.json`, then
  `build_rig.py <id>` (it re-encodes every PNG: restore the untouched ones with git checkout to keep the diff small).
  `props.strike` in `data/poses/<rig>.json` makes `hitbox_check` measure along the prop (Palwasha's racquet).

## Weapons (2026-12-10, `docs/WEAPONS.md`)
- Fighters fight mostly with a held weapon (user's decision). Hamza: bamboo kite-catcher's pole. Recipe per fighter
  in WEAPONS.md: hands sheet → `tools/rig_art/rigs/<id>/extras.json` → `extras.py` (hand `skins` + a `weapon` bone
  in rig.json; build_rig.py re-runs it) → poses with `pole_aim` (absolute degrees above forward; the near hand turns
  with it) and `far_grip` (far hand on the weapon by two-bone IK, drawn in front) → moves with the `weapon` property.
- `weapon` property = extra hurtbox over 80 % of the hitbox during active + recovery (sim, recomputed every frame,
  so nothing new for SimState). The CPU pokes with punch from its punch reach (`AIController._punch_reach`).
- The view draws one ink outline around the whole fighter (`FighterRig.outline`) and a swing smear from the
  weapon's recent positions (`main.gd` `swings`, view-only like the ghosts).

## Art and moveset redo (Phase 2R, 2026-12-08)
- **The 3D route was piloted and rejected (2026-12-10)**: the user finds the cutouts more personal. The cutout rig
  ships, with a polish pass (`docs/REDO_PLAN.md`, "Cutout polish pilot"). The 3D notes below are kept as history;
  the pilot's sprites stay in the repo with `"prefer_over_rig": false`.
- Pilot pipeline (2026-12-10), all Blender scripts in `tools/model_art/`: `rig_model.py <id>` (FK skeleton from
  hand-placed `joints/<id>.json`; `--grid` renders views to read joints off) → `render_sprites.py <id>` (poses and
  clips in `clips/<id>.json`, `--poses` = contact sheet for tuning, ~6 s for all clips) → `godot/assets/sprites/<id>/`.
  TRELLIS meshes are ~200 loose fragments, so bone-heat weights fail: rig_model.py computes distance weights itself.
  Arms are posed from "hanging straight down" (the A-pose is undone in code). His height renders at 110 world px
  (= character JSON `height`; the game camera zooms ~1.5x). `"prefer_over_rig": true` in a manifest makes the game
  draw the sprites instead of the cutout rig; `--sprites=1|2|both|none` overrides per side.
  TRELLIS: views that disagree (a prop on different arms) get merged into both; `make_model.py --views front
  --tag x` tries variants. Front-only gave Hamza's best model. Shader colours are linear (mid-grey ~0.1).
  Faces: TRELLIS faces are weak, so `"face_decal"` in `clips/<id>.json` projects the cutout rig's head drawing
  onto the camera-facing side of the head (two pinned points: eye, chin, as drawing px -> model h/z). Works
  because the sprites are always rendered from one camera angle.
- Sending builds to testers: `docs/TESTERS.md`. Back up the debug keystore (updates need the same key).

## Rig art (version 4)
- **Start with `docs/RIG_PLAN.md`**: decisions, data layout, and the ordered implementation steps.
- `tools/rig_art/roster.toml` is the source of truth for the 16-fighter roster (province × urban/rural × male/female)
  and for the shared skeleton's part names. `prompts/RIG_PROMPTS.md` is generated from it; edit the roster.
  `prompts/FLOW_AGENT_PROMPT.md` (`rig_prompts.py agent`) is the single all-fighters prompt for the Google Flow agent.
- Plan for the rig: one shared bone naming for all fighters; the view poses bones from sim state each frame
  (never let AnimationPlayer run on its own clock); attack poses are data keyed to startup/active/recovery so
  frame-data changes retime the animation. `scripts/sim/` stays untouched.
- The parts sheet is what gets cut; the reference image is never cut. Piece order on the sheet is random, so
  labelling (piece number → part) is a hand-written file per fighter. Far limbs = darkened near limbs.
- Loose garments (kameez hems, shalwar, ghagra, chadar, turban tails) need Polygon2D + bone weights or jiggle bones.

## History
- 2026-11-30: test harness (soak, rollback check, frame-data audit, CI). Fixed the P1 hit-events bug. Then fixed
  the draw loop (draw counts for both, drawn match possible) and the corner infinites (rules above).
- 2026-11-21: prototype bugs fixed (commit 60ac7f4). Same day, Godot port, view, tests, pipeline and docs
  written on branch `version3-godot`. The session froze once mid-port; `fighter_sim.gd` was empty afterwards and was rewritten.
