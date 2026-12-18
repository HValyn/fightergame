# Fightergame: a reviewer's look (2026-12-10)

Written after a cleanup of the repo, as if reviewing someone else's game: what a player would see today, what's
strong, what's missing, and what to do next. Also the briefing for a Claude session picking the project up: read this, then `CLAUDE.md`.

## The short version

**A solid fighting-game engine with a charming cast, wrapped in almost no game.** The simulation, the tests and the
tooling are better than many shipped indie fighters. But a player who installs it today gets one select screen, a
purple placeholder arena and six fighters who mostly share one set of poses. None of the things that make a casual
player stay are built yet: a title, a reason to keep playing, a first-time tutorial, a stage that looks like Pakistan.

The biggest risk isn't technical, it's **direction churn**. In three weeks the art went from AI sprites (v2/v3) to
cutout rigs (v4) to a 16-fighter roster, a 3D pilot, and now weapons. Each turn was reasonable. Together they mean 17
of 47 release-plan items are done, and the plan's middle phases (modes, stages, playtests) haven't started.
**Recommendation: freeze the art direction (cutout rigs + weapons) and build a vertical slice.**

## Scorecard

| Area | State | Grade |
|---|---|---|
| Core combat simulation | Deterministic, frame-data driven, rollback-ready, 123 tests, soak + audit in CI | **A** |
| Controls | Simple 3-button scheme for casual players, touch + gamepad + keyboard | **B+** |
| Cast and identity | Six fighters from four provinces, each with a clear fantasy (kite runner, pehlwan, squash champion...) | **B+** concept, **C** on screen |
| Character art | Illustrated cutout rigs from Flow: personal and readable, but stiff and pasted-looking in motion | **C+** |
| Animation | ~40 shared key poses, blended by frame data; few per-move poses; one hit reaction | **D+** |
| Movesets | Built from one template; the redesign briefs exist but aren't reviewed or built | **C-** |
| Balance (CPU vs CPU) | Ali 77 %, Palwasha 68 %, Mahnaz 49 %, Sana 46 %, Bashir 32 %, Hamza 29 % | **D** |
| CPU opponent | Adaptive skill, beginner level, spends meter; a button masher still beats HARD 57 % | **C** |
| Stages | One procedural "Basic Arena" (purple wall, brown floor); the stage loader exists, no art | **F** |
| Modes and menus | One combined select screen; no title, story/arcade, practice, tutorial, options or save | **F** |
| Audio | Every sound and music loop synthesized by a script; no voices | **C** |
| Juice | Hitstop, sparks, afterimages, Roman-Urdu praise/taunts, swing smears, camera zoom | **B** |
| Release readiness | Builds for Android/Linux/Windows; package `com.abubakar.nokjhok`, release signing scripted, no store page | **D** |
| Codebase health | Clean sim/view split; `main.gd` (922 lines) does menus, HUD, camera, effects in immediate-mode drawing | **B** |

## What a player sees today
1. The app opens straight onto "FIGHTERGAME": six fighter cards and five option rows (fighter, opponent, mode, CPU
   level, stage). No logo, no title screen, no music swell, no "press start".
2. A fight in front of a flat purple wall. Fighters are about a third of the screen high on a phone, with an ink
   outline. They read well standing still; in motion they look like paper dolls, because every move is the same
   ~11 parts rotating between a few key poses.
3. ATTACK mashing does a short auto combo; SPECIAL + direction does a special. It works and it's easy. But the six
   fighters *feel* alike, because their movesets came from one template (the briefs in `docs/briefs/` fix this on
   paper).
4. Win or lose, you're back at the select screen. There's nothing to unlock, no ending, no next opponent.

## What's strong (keep it)
- **The simulation** (`godot/scripts/sim/`): pure, deterministic, 60 Hz, fully capturable state. That makes replays,
  rollback netcode, the soak fuzzer, the rollback check and the frame-data audit possible. It's the project's best asset.
- **The test harness**: 123 GDScript tests, 28 Python tests, a nightly 2,000-match soak, a frame-data audit that fails
  CI on infinite combos, `frame_lab` (measured advantage and punishers), `hitbox_check` (art vs hitboxes), the
  balance table.
- **The cast concept**: modern Pakistan, province by province, with props that tell the story (charkhi, mugdar,
  squash racquet, Gwadar boats). It's original, and there's almost no competition in that space.
- **Casual-first design**: three buttons, auto combos, adaptive CPU, no ads or in-app purchases. The right call for
  the audience.
- **The art pipeline**: one Flow parts sheet per fighter becomes a game rig with scripts (cut, label, pivot, build).
  Cheap to extend.

## What's missing, in order of player impact

### 1. The game around the fights (Phase 3, not started)
- Title screen and main menu, a VS splash screen, a pause menu with the move list.
- **A reason to keep playing**: an arcade ladder (6 fights and an ending per fighter) is the minimum. The planned
  story "journey" is bigger: do arcade first.
- A 60-second first-launch tutorial (move, attack, special, super, block). Casual players won't find guard-by-holding-back alone.
- Options (volume, touch layout size) and a save file.
- *Engineering note*: menus are drawn by hand in `main.gd` (`_draw`), not built from Godot `Control` nodes. That
  was fine for one screen; for real menus, localisation (Urdu) and touch-friendly layouts, build them as scenes with
  Control nodes and keep `main.gd` for the fight.

### 2. Stages (Phase 4)
One real stage changes the first impression more than any other single item. Suggestion: **a Lahore rooftop at
Basant** (kites in the sky, the Badshahi Mosque on the horizon), as one painted Flow image cut into 2–3 parallax
layers through the existing `stage_art.gd` loader. Then a Karachi street and the Gwadar harbour.

### 3. Animation quality
The rig is right; the poses are thin. Per fighter, what's missing:
- Unique poses for every special and super (most use generic "toss", "rising", "vanish" poses shared by everyone).
- Hit reactions by strength (light/heavy/launch), a get-up, a proper block flinch.
- Anticipation and overshoot keys (the code supports a `follow` pose since 2026-12-10; only Hamza's thrust and slam use it).
- A walk cycle per body type (all six share one walk).
- Bending cloth (kameez hems are rigid boards; RIG_PLAN step 7 asks for Polygon2D mesh weights).
Weapons (`docs/WEAPONS.md`) help a lot: a rigid prop is the one thing a cutout draws perfectly, and swings get smears.

### 4. Distinct movesets and balance (Phase 2R)
- Review the six briefs (`docs/briefs/`) and build them: one signature mechanic each, the same direction = the same
  job for everyone.
- Balance is far off. CPU vs CPU: Ali wins 77 %, Hamza 29 %. The CLAUDE.md warning applies: a CPU blind spot looks
  like a strong fighter, so measure *which moves* deal the damage before retuning.
- The generic CPU plays all six the same way. Give each a small personality table (Hamza rushes and tethers at mid
  range, Bashir walks in and grabs...). The briefs already describe each one.

### 5. Audio
Synthesized sfx and music are a good placeholder. Before release: recorded hits, a real music track per stage, and
voice grunts. The user's family recording them would add personality for free.

### 6. Release plumbing (Phase 6)
Package name done (`com.abubakar.nokjhok`, 2026-12-11), release keystore script done (the key itself is the
user's to make and back up in two places), an AAB build, the store listing, the data-safety form, the itch.io page
and an AI-content disclosure.

## Engineering notes
- `main.gd` (922 lines) holds menus, HUD, camera, effects and the fight loop. Split before Phase 3: `hud.gd`,
  `fight_view.gd`, and a menu scene.
- `ryokan`, `shadow` and `titan` (the prototype's characters) are still in `data/characters/` because many tests
  use them as fixtures. Move the tests onto the release six one day, then delete them.
- The cleanup on 2026-12-10 removed the pygame prototype, the frame-by-frame sprite pipeline, the 3D pilot
  (Blender/TRELLIS), the 10 unused roster rigs and stale docs. All of it is in git history. The roster
  (`tools/rig_art/roster.toml`) still lists all 16 fighters, and their hand-made labels and pivots are kept, so the
  other ten can be rebuilt after 1.0.
- Determinism, the rollback check and the audit are the guardrails: no change goes in without
  `scripts/run_godot_tests.sh`, a soak and the audit passing.

## What to do next (the vertical slice)
*Update 2026-12-10: replaced by Phase D in `docs/RELEASE_PLAN.md` (ship an itch.io demo of the current six
first, then the redo as updates). Kept for the reasoning.*

A slice that a stranger could play and enjoy, before any more art-direction changes:

1. **Decide and freeze** (the user, one sitting): weapons for the other five (open questions in `docs/WEAPONS.md`),
   and the briefs (`docs/briefs/`). After that, art direction changes only with a strong reason.
2. **Two fighters done properly**: Hamza and one opponent (Bashir, the contrast), each with its brief's moveset,
   weapon, unique poses for every move, and CPU personality. Measure balance between the two.
3. **One real stage**: the Lahore rooftop at Basant.
4. **The shell**: title → main menu → arcade ladder (even with two fighters) → ending card; pause menu, options,
   save; the 60-second tutorial.
5. **Playtest** with 5 real people on phones (`docs/TESTERS.md`), watch them play, fix the top three complaints.
6. Then repeat step 2 for the other four fighters, and do the store work.

## Notes for a session taking over
- Read `CLAUDE.md` (the rules that aren't obvious from the code), then `docs/RELEASE_PLAN.md` (the order of work).
- The user knows Python well and Godot less; explain Godot-specific steps. They play on a 19.5:9 Android phone.
- Decided, don't re-open without the user: cutout rigs (no 3D, no frame-by-frame AI sprites); weapons; simple
  controls for players; free with no ads; the rig's own hands (a separately drawn hands sheet was rejected).
- Every change: run the Godot tests, a soak, the audit; for art, render `tools/pose_gallery.gd` and an in-game
  screenshot (`--autoplay --screenshot=... --disable-vsync --resolution 1517x700`) and look at it.
- Keep `scripts/sim/` pure (no nodes, no wall clock, no global RNG) and the character JSON as the source of truth.
