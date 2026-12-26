# Art, animation and audio (how it works now)

Details and history: [RIG_PLAN.md](RIG_PLAN.md) (rig pipeline), [WEAPONS.md](WEAPONS.md), [STORY.md](STORY.md),
[archive/](archive/) (older plans and decisions).

## Look
- Fighters are **cutout rigs**: one painted parts sheet per fighter, cut into parts and posed from the sim every
  frame. The current designs are "v2" (2026-12-14): same people and proportions as before, covered and modest
  clothes, no longer limbs. The old art is still in the repo (`--art=old`) but left out of exported builds.
- Tried and set aside: frame-by-frame AI sprites (the character drifted between frames), a 3D-rendered pilot (the
  cutouts felt more personal), a projected 3D skeleton (`--rig3d`, off: small gain), separately drawn hands.
- Fighters mostly fight with a held weapon, drawn separately from the rig and attached to the near hand.

## Rig pipeline (`tools/rig_art/`)
- `roster.toml` is the source of truth for the roster and the shared skeleton's part names; prompt files in
  `prompts/` are generated from it (`rig_prompts.py`). `story_cast.toml` adds the story-only fighters.
- Per fighter: reference picture -> parts sheet (made from the reference; the sheet is what gets cut, never the
  reference) -> `cut.py` -> hand-written `labels.toml` (piece order on the sheet is random) -> `pivots.py` (click
  the joints) -> `build_rig.py`. Sheets draw limbs at odd sizes: measure `scale`/`scale_x` against the reference.
  Far limbs are darkened near limbs. `RIG_ART=v2` points the tools at the v2 art.
- When asking an image model for a new design, don't attach the old picture: it copies it.
- A held prop drawn the wrong way round: `"rotate": 180` on the part in `rigs/<id>/pivots.json`, then
  `build_rig.py <id>` (it re-encodes every PNG: `git checkout` the untouched ones to keep the diff small).

## Weapons
`tools/rig_art/weapons.toml` -> `weapon.py` -> `godot/assets/weapons/<weapon>.{png,json}`. `"weapon"` in the
character JSON says who holds it; `FighterRig` adds it as a bone on the near hand. Poses use `pole_aim` (degrees
above forward) and `far_grip` (far hand on the weapon by two-bone IK). `props.strike` in `data/poses/<rig>.json`
makes `hitbox_check` measure along the prop. Check poses by eye with `godot/tools/pose_gallery.gd`.

## Animation in the view (Phase A)
- Poses are data in `godot/data/poses/` timed by the frame data; `RigPoses.pose_for()` is a pure function of the
  sim (tools and hitbox checks use it). Never let an `AnimationPlayer` run on its own clock.
- The fight draws `PoseBlender`'s pose: view-side memory that blends across state changes. Step it once per **sim**
  frame after `MatchSim.step()`, never per render frame. Anything drawn next to a fighter (ghosts, smears, the kite
  string) uses `pose_of()`.
- Walking: `RigPoses._walk()` computes the legs (two-bone IK), so the standing foot stays put; the arms come from the
  walk key poses, or from the guard when holding back blocks. The cycle length follows `walk_speed`.
- Being hit: `RigPoses.hurt_name()` picks `hit` (head snaps back), `hit_low` (knees buckle) or `hit_body` (folded over
  a heavy or an overhead); in the air `launched`. All six fighters have their own guard, walk, block, jump, strikes
  and reactions in `data/poses/<rig>.json`; the bosses still share `poses.json`.
- Strikes: the last ~30 % of startup accelerates into the hit (`RigPoses.strike_frames`), hit frames keep moving
  past the hit pose, recovery settles. The **first hit frame is exactly the authored active pose** (that's the frame
  the hitbox check measures), and PoseBlender never softens strike frames.
- Overlap (`PoseOverlap`, run last by PoseBlender): head, forearms, hands and weapon trail a few degrees, measured
  against the body; off on active frames and fading over the strike frames.
- Measure animation with `godot/tools/motion_lab_run.gd` before and after a change (baseline in TESTING.md).

- Two arms: the chests are painted turned a little toward us, so a free far arm hangs from the chest's front
  (`FighterRig.FAR_FRONT`), and the shoulders turn with the arms (`TWIST_*`). Keep the far hand visible in new poses.
- Turning chest (all six; the bosses keep one picture): `tools/rig_art/turn_chest.py` wraps the one chest painting around a rounded torso and
  writes 15 turned pictures (`chest_turns.png`, -36 to +48 degrees; no new art). Switched on by `"turn"` on the chest
  in `rigs_v2/<id>/pivots.json`; `"front"` (the line of the buttons or zip) mirrors the near half of the shirt onto
  the side the painting hides. `build_rig.py` rebuilds the strip. The arms set the turn (`FighterRig._arm_turn`), a pose's `"turn"` adds degrees:
  plus = punching shoulder forward, back showing. In a two-handed grip the far shoulder stays put (IK). Keep the guard near -22 so wind-ups can still open further.
- Proportions: the sheets draw arms 20-30 % short and heads big; `FighterRig.FIT` stretches short parts at load time.

## Audio
- `tools/audio/make_audio.py` synthesizes the sound effects. All music is recorded (`tools/audio/import_music.py`,
  `--find` suggests loop points); `make_audio.py music` would overwrite it with old synthesized stand-ins.
- `scripts/view/sound_director.gd` plays sounds from `FighterSim.events` and state changes; sound stays out of
  `scripts/sim/`. Hit tiers (`SoundDirector.hit_tier`) are shared with the hit sparks.

## Delivered assets
Pictures, music and voice from outside tools land untouched in `inbox/<who>/<date>/`; importer scripts turn them
into game files (`import_music.py`, `cut_announcer.py`, `tools/stages/import_stage.py`, `tools/ui/import_portraits.py`,
`import_endings.py`, `import_icon.py`), so a better delivery is a re-run, not hand work.

## Store media
`scripts/store_shots.sh` (screenshots), `scripts/make_trailer.sh` (1080p trailer + the itch GIF under 3 MB;
`tools/trailer_finder.gd` finds seeds where supers land).
