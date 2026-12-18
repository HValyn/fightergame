# Nok Jhok: notes for AI assistants

A free 2D fighting game for casual players: six fighters from modern Pakistan, Godot 4.7.2, Android (Google Play)
and PC (itch.io). Demo 0.1.0 is public on itch.io.

**Start here:** the newest entry of the progress log at the bottom of `docs/RELEASE_PLAN.md` says what's live and
what's next. Work on the first open item of the current phase. `README.md` has the layout, commands and controls;
`CONTRIBUTING.md` the workflow.

## How we work
- Changes go through a branch and a pull request; CI runs the tests. Check any claim about the code (from a person,
  an AI or a doc) against the code before acting on it.
- Design decisions belong to the owner. Propose them (screenshots, numbers) before building them.
- Measure, don't compute: frame advantage, combos, balance and animation smoothness come from the tools, not
  from formulas on the JSON.
- Keep docs short and current. Finished plans and history go to `docs/archive/`.

## Architecture (these keep replays, rollback netcode and the tests possible)
- `godot/scripts/sim/` is pure, deterministic logic: no Nodes, no rendering, no wall clock, no global RNG.
  `MatchSim.step()` = one 60 Hz frame; the AI has its own seeded `RandomNumberGenerator`. Determinism is tested.
- `godot/scripts/view/` only reads the sim. Effects come from `FighterSim.events`, which are written onto the
  *defender* during the attacker's update: they're cleared once per frame in `MatchSim.step()` (stepping fighters
  directly in a tool? call `clear_events()`).
- Anything that only changes the look belongs in the view and leaves balance alone.
- `godot/data/characters/*.json` is the source of truth for moves and frame data. `ryokan`, `shadow` and `titan` are
  old prototype fighters kept as test fixtures.
- GDScript is strictly typed: `:=` on an untyped value (Dictionary/Array element, untyped loop var) is a parse
  error; write `var x: T = ...` or `for p: int in [...]`.
- After adding a `class_name` script or new PNGs, run `godot --headless --path godot --import`, or tests fail
  with "Could not find type".

## References
- `docs/GAME_RULES.md`: how the fight works (guard, cancels, anti-infinite rules, simple controls, meter, CPU).
  Most rules are tested; change a test only on purpose.
- `docs/TESTING.md`: the tools (soak, rollback check, frame audit, frame lab, motion lab, balance, casual check)
  and known issues. CI fails on any infinite combo.
- `docs/ART.md`: art, rig pipeline, weapons, view-side animation (PoseBlender, strike frames), audio.
- `docs/STORY.md`: story mode; the game's text is `godot/data/story/story.json`.
- `docs/GODOT_FOR_PYTHON_DEVS.md`: Godot explained for a Python developer; update it when workflows change.
- Release: package id `com.abubakar.nokjhok` (permanent). Testers: `docs/TESTERS.md`.
