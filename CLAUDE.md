# Notes for Claude sessions

**Paused 2026-12-15** after the itch.io demo (0.1.0). Start with the newest entry of the progress log in
`docs/RELEASE_PLAN.md`: it says what's live and where to pick up.

**The goal and the order of work are in `docs/RELEASE_PLAN.md`** (free 1.0, 6 fighters, Google Play + itch.io). Work on
the first unchecked item of the current phase and tick boxes when done. Read `README.md` for layout, commands and controls. The user knows Python well but is new to Godot: explain Godot-specific steps, and keep `docs/GODOT_FOR_PYTHON_DEVS.md` current when workflows change. This file holds the things that aren't obvious from the code. Read `docs/REVIEW.md` for the state of the game and
what it's missing.

**Claude is the architect and main developer** (user's decision, 2026-12-10). Other AIs (Gemini, ChatGPT) only
supply assets: they arrive in `inbox/<who>/<date>/`; Claude checks them, converts them and brings them into the game.
Don't trust their claims about the code without checking (Gemini's frame-data inspector used invented numbers).

**A human collaborator** (the user's friend, 2026-12-18) works through branches and pull requests, guided by
`CONTRIBUTING.md` (keep it current when the rules below change). He first sent a patched 0.1.0 APK; what was taken
from it and what wasn't is under "Ideas from the v4 APK" in the release plan. Review his PRs against the rules here
(sim determinism, tested gameplay decisions, simple controls) and measure before merging sim or JSON changes.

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
- The fight view draws `PoseBlender`'s pose (`scripts/view/pose_blender.gd`, 2026-12-16, user's decision): view-side
  memory that blends across state changes. Step it once per **sim** frame after `MatchSim.step()`, never per render
  frame; impact (active) frames are never blended. `RigPoses.pose_for()` stays a pure function of the sim (tools and
  hitbox checks use it); anything drawn next to the fighter (ghosts, smears, the kite string) uses `pose_of()`.
- Attack poses (Phase A step 3): the last ~30 % of startup accelerates into the hit (`RigPoses.strike_frames`), the
  hit frames keep moving past the hit pose, and PoseBlender must never soften the strike frames (`striking()`).
  The **first** hit frame is exactly the authored active pose: that's the frame the hitbox check measures.
- Overlap (Phase A step 2, `scripts/view/pose_overlap.gd`): PoseBlender runs `PoseOverlap` last, so the head,
  forearms, hands and weapon trail a few degrees. Trails are measured against the body (not the screen), and
  `PoseBlender.overlap_mix` is 0 on active frames and fades over the strike frames: drawn hit frames stay exact.
- `godot/data/characters/*.json` is the **source of truth** for moves/frame data. `ryokan`, `shadow` and `titan`
  are the original prototype characters: not in the release roster, but many tests use them as fixtures.
- Directions in `InputFrame` are screen-absolute; `MotionDetector` normalises them by facing (templates are
  written for a right-facing fighter).

## Testing tools (see docs/TESTING.md)
- CI: `.github/workflows/tests.yml` (rig pipeline Python tests, Godot tests, 50-match soak, frame-data audit; nightly 2,000-match soak).
- `godot/tools/sim_state.gd` (SimState) saves/restores/hashes a whole MatchSim by reflection. A new sim variable
  that can't be captured shows up as a rollback-check failure in the soak.
- `godot/tools/soak_runner.gd` = invariant fuzzing; `godot/tools/frame_lab.gd` = moves measured in the real sim
  (advantage, punishers, combo + infinite search). Measure, don't compute: the JSON formulas are off (see the
  F1 overlay issue in docs/TESTING.md).
- `godot/tools/motion_lab_run.gd` (MotionLab) = animation smoothness as numbers (pops, dead stops, jerk, foot
  slide) plus frame strips; baseline table in docs/TESTING.md. Use it before and after every animation change.
- `scripts/balance.sh` = CPU vs CPU win-rate table (all cores, seconds). It measures the generic CPU, so find
  out which moves deal the damage before retuning (`tools/damage_report.gd`); a CPU blind spot looks exactly like
  an overpowered fighter. `tools/casual_check.gd` = a button-masher vs each CPU level.
- Known issues are listed in docs/TESTING.md. The audit fails CI on any infinite combo (no `--allow-infinites`).
- Locally the Godot binary may not be on PATH in cloud sessions: `GODOT=/path/to/godot scripts/run_godot_tests.sh`.

## Gameplay decisions (tests encode them)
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
- Sim features beyond the original pygame prototype (removed from the repo 2026-12-10; it's in git history): projectiles (one per player,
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
- Jumps (2026-12-15): in the air, holding the jump's direction keeps its speed (steering is `AIR_CONTROL` x walk);
  diagonal jumps go at least `MIN_JUMP_SPEED`. Every fighter must be able to jump over every other
  (`test_forward_jump_crosses_over_every_opponent`).
- Step-in (2026-12-15): a basic attack from neutral that falls short by ≤ `STEP_IN_MAX` steps in during startup.
  Only when a `simple_controls` fighter is in the match (both sides get it, so CPU vs CPU/balance are untouched),
  not vs a reeling opponent (jab infinites), not when the step can't reach. `casual_check --step-in=N` measures.
- Parry (Mahnaz): a stance move with the `parry` property; a melee/projectile hit during its active frames does
  nothing, and melee starts its `counter` move (in the character's `extras` list). Throws beat it.
- Adaptive CPU: `AIController.skill` is a float (-1 BEGINNER .. 3 BRUTAL); `MatchSim.adaptive_cpu` moves it
  between rounds; main.gd (`session_skill`) carries it between matches.
- `lunge` (Bashir's Kushti Charge): the move travels at `LUNGE_SPEED` through startup + active, stops on contact.
- Training (`MatchSim.training`, practice mode + tutorial): no clock, no KO (health stops at 1), health and meter
  refill after 60 frames in neutral. The tutorial (`scripts/view/tutorial.gd`) is view-side: it reads the sim to
  tick its steps and drives the partner's input; `save.tutorial_done` makes it run once on first launch.
- The CPU follows up a landed hit along the fighter's `auto_combo` (`AIController.on_hit_landed`), so an
  `auto_combo` change also changes the CPU and the balance table.
- Not simulated yet: `wall_bounce`, `ground_bounce`; `chip_kills` exists.

## Audio
- `tools/audio/make_audio.py` synthesizes every sfx (`godot/assets/audio/sfx/*.wav`). All music is recorded (Gemini,
  `tools/audio/import_music.py`, `--find` suggests loop points); `make_audio.py music` would overwrite it with the old
  synthesized stand-ins, so it isn't run by default. ffmpeg is the system one (/usr/bin).
- `scripts/view/sound_director.gd` plays them from `FighterSim.events` and frame-to-frame state changes. Sound must
  stay out of `scripts/sim/`. Hit tiers (`SoundDirector.hit_tier`) are shared with the hit sparks in `fight/fight_view.gd`.
- I can't hear: check generated audio by plotting waveforms/spectrograms, and ask the user to listen.
- Speech: transcribe with faster-whisper (medium, CPU, cached) in the `whiteaurat` conda env, which also has ffmpeg;
  its PyAV is too old for faster-whisper's own decoder, so decode with ffmpeg to 16 kHz float32 and pass the array
  (`aurat project/YoutubeVS/tools/captions.py` does the same). The `pygame` env has no ffmpeg or scipy.
- Delivered assets (Gemini, ChatGPT) land in `inbox/<who>/<date>/` untouched; importer scripts
  (`tools/audio/import_music.py`, `cut_announcer.py`, `tools/stages/import_stage.py`) turn them into game files,
  so a better delivery is a re-run, not hand work. Same for `tools/ui/import_portraits.py` and `import_endings.py`.

## Art pipeline
- A held prop drawn the wrong way round: `"rotate": 180` on the part in `tools/rig_art/rigs/<id>/pivots.json`, then
  `build_rig.py <id>` (it re-encodes every PNG: restore the untouched ones with git checkout to keep the diff small).
  `props.strike` in `data/poses/<rig>.json` makes `hitbox_check` measure along the prop (per button or
  `attack:<move id>`). Check poses by eye with `godot/tools/pose_gallery.gd` (`--poses=a,b --zoom=4`).
- Store media: `scripts/store_shots.sh` (screenshots), `scripts/make_trailer.sh` (1080p trailer + the itch GIF under
  3 MB; records with the movie writer on xvfb at 1920x1080 via a temporary `godot/override.cfg`;
  `tools/trailer_finder.gd` finds seeds where supers land), `tools/ui/import_icon.py` (icons + cover).
- Sending builds to testers: `docs/TESTERS.md`. Back up the debug keystore (updates need the same key).
- Package id `com.abubakar.nokjhok` (permanent from the first Play upload). Release key: the user runs
  `scripts/make_release_keystore.sh` (types the password; key in `~/keys/`, never in the repo); `build_all.sh --release`
  signs via Godot's `GODOT_ANDROID_KEYSTORE_RELEASE_*` env vars. Never handle the password yourself.
- Phone install: `~/Android/Sdk/platform-tools/adb install -r build/android/nokjhok-*.apk`. If the phone stays
  "unauthorized" after the user taps Allow, `adb kill-server; adb start-server` so it prompts afresh.

## Story mode (2026-12-15, `docs/STORY.md`)
- STORY replaced the arcade ladder in the menu (user's decision). `scripts/view/story.gd` reads
  `data/story/story.json` (the game's text; STORY.md is the design); `ArcadeRun.for_story()` = the 5 heroes in
  round-robin order, then Pahar, then Jalal; `DialogueScreen` shows the lines; main.gd wires intro -> ladder ->
  lines -> VS -> fight -> lines after. A meeting is written once and shown in both heroes' stories.
- Seth Jalal and Pahar are story-only fighters (not in `data/roster.json`), rigged like the six from
  `tools/rig_art/story_cast.toml` (`rig_fighters()` lets the rig tools see them). Their frame data started as
  Hamza's and Bashir's, so the balance table is unaffected; they never appear in versus.
- `--screen=story --p1=ID --fight=N` (0 = intro) and `--screen=epilogue` for screenshots.
- Exported builds leave out the old art (`assets/rigs/`, `assets/weapons/`, export_presets.cfg); it stays in the
  repo, and the OPTIONS art row only shows where both exist.

## Weapons (2026-12-10, `docs/WEAPONS.md`)
- Fighters fight mostly with a held weapon (user's decision). Hamza: bamboo kite-catcher's pole. Recipe per fighter
  in WEAPONS.md. Weapons are separate from the rigs (2026-12-14): `tools/rig_art/weapons.toml` → `weapon.py` →
  `godot/assets/weapons/<weapon>.{png,json}`; `"weapon"` in the character JSON says who holds it; `FighterRig` adds it
  as a bone on the near hand, so any fighter can hold any weapon → poses with `pole_aim` (absolute degrees above forward; the near hand turns
  with it) and `far_grip` (far hand on the weapon by two-bone IK, drawn in front) → moves with the `weapon` property.
  The user **hated** the separately drawn hands (hands.jpg, tried 2026-12-10): keep the rig's own hands.
- `weapon` property = extra hurtbox over 80 % of the hitbox during active + recovery (sim, recomputed every frame,
  so nothing new for SimState). The CPU pokes with punch from its punch reach (`AIController._punch_reach`).
- The view draws one ink outline around the whole fighter (`FighterRig.outline`) and a swing smear from the
  weapon's recent positions (`FightView.swings`, view-only like the ghosts).

## Art direction history (decided; don't re-litigate without the user)
- v2/v3: frame-by-frame AI sprites (dropped: the character drifted between frames). v4: cutout rigs (ships).
- 2026-12-10: a 3D pilot (TRELLIS model → Blender toon render → sprites) was rejected: the cutouts feel more personal.
  The code is in git history (commit 20814a3 and before), removed from the tree.

- 2026-12-15: **the new art won** (user's decision); it is the default (`FighterRig.art = "new"`), old rigs are the fallback.
- 2026-12-14: the six get new designs (Phase V2, `docs/REDO_PLAN.md` "Version 2"): same people and proportions, made
  without the old pictures. **Covered, modest clothes for a Pakistani audience**, men and women (user's decision). **No longer limbs** (user's decision). Old and new art live side by side (`RIG_ART=v2` for the tools,
  `--art=old|new|both` in the game) until the user has compared them.
  All six are built (2026-12-14). Workflow: reference picture -> parts sheet picture (made from the reference; the
  sheet is what gets cut) -> `cut.py` -> labels -> `pivots.py` (the click tool; the user remembers it as "I clicked
  and told you what to cut") -> `build_rig.py`. Sheets draw limbs at odd sizes: measure `scale`/`scale_x` against the
  reference. Never attach the old picture when asking for a new design: the model copies it.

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
- 2026-11-21: prototype bugs fixed (commit 60ac7f4), then the Godot port.
- 2026-12-10: repo cleanup: prototype, sprite pipeline, 3D pilot and the 10 unused roster rigs removed (history keeps
  them); all branches merged into `main`.
