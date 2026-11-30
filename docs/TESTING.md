# Testing

What runs, where, and what it found. The plan behind it is `docs/STRATEGY.md` Part 1; this page is the
state of things.

## What runs on every push / pull request (GitHub Actions, `.github/workflows/tests.yml`)

| Check | What it answers | Run it yourself |
|---|---|---|
| Python tests (prototype, sprite pipeline, rig art) | Do the Python tools still work? | `cd prototype && python -m pytest -q`, `python -m pytest -q tools/sprite_pipeline/tests tools/rig_art/tests` |
| Godot simulation tests (`godot/tests/test_*.gd`, 65) | Does each rule/move do what its data says? | `scripts/run_godot_tests.sh` |
| Soak, 50 matches with new seeds each run | Can any input sequence break the game? Is the state fully saveable (rollback)? | `godot --headless --path godot -s res://tools/soak.gd -- --matches=200 --seed=1` |
| Frame-data audit | Which moves are unsafe, what punishes them, what combos exist, any infinites? | `godot --headless --path godot -s res://tools/frame_audit.gd -- --allow-infinites --out=/tmp/audit.md` |

The soak and the audit write their reports into the run's **Summary** page on GitHub (Actions tab → the run),
and as a downloadable `reports` artifact. **Nightly** (03:17 PKT) the soak plays 2,000 matches. Start a run by
hand from the Actions tab ("Run workflow") and choose the number of matches.

After pulling new `class_name` scripts, run `godot --headless --path godot --import` once, or the runner
says "Could not find type".

## The soak (`godot/tools/soak_runner.gd`)

Plays seeded matches between random players, button mashers, motion-input players and the CPU at every
difficulty, and checks after **every frame**: health and meter in range, both fighters on the stage and not
under the floor, no negative stun/dash counters, attacks never run past their frame data, at most one projectile
per player, the timer never negative, nobody stuck in a stun/attack/air state for 10 s, every match ends.

**Rollback check**: every 120 frames it saves the whole match (`tools/sim_state.gd`), plays 8 frames, restores,
replays the same inputs and compares state hashes. If this ever fails, something in the sim isn't captured or
isn't deterministic, which would break replays and online play.

A failure prints its seed and a command that replays exactly that match:
`godot --headless --path godot -s res://tools/soak.gd -- --seed=1234 --matches=1`.

Measured 2026-11-30: 0.15 ms per frame for both fighters (with all the checking), so re-simulating 8 frames
for rollback costs about 1.2 ms of a 16.7 ms frame.

## The frame-data audit (`godot/tools/frame_lab.gd`)

Every move is **played in the real simulation** with the inputs a player would use (stick motions included),
against a mirror dummy, instead of being computed from the JSON. So the numbers include input buffering,
cancel windows, hitstop, pushboxes and knockback exactly as the game does them.

- **Startup** must match the JSON (a test fails otherwise). Every move in the JSON must be performable.
- **On hit / on block**: frames the attacker can act before the defender. Block is measured with the dummy's
  back to the wall (guarding = walking back here, so a dummy in open space walks out of range of slow moves).
- **Punished by**: the defender's moves that really land if pressed as early as possible after blocking.
- **Combos**: every chain of up to 3 moves that the game counts as a combo, midscreen and in the corner.
- **Infinites**: when a combo returns to a move it already used, the audit tries to repeat that pattern three
  more times. If it can, it's an infinite.

## Known issues (found by these tools, waiting for a design decision)

1. **Drawn rounds can repeat forever.** A drawn round scores for nobody, so two players who never land a hit
   (or an idle opponent online) never finish the match. Seen in ~10 % of random-input soak matches. The soak
   reports these as known issues instead of failures. Common fixes: a draw gives both players a round win (and
   a final-round draw ends the match as a draw), or a draw is decided by damage dealt / a sudden-death round.
2. **Corner infinites for every character.** `chain_cancel` only forbids a move cancelling into *itself*, so
   two light moves cancel into each other forever (Ryokan, Titan, Shadow). Shadow's Fast Jab also *links* into
   itself (+3 on hit, 2-frame startup), and throws can grab an opponent who's still in hitstun (Shadow Grab
   loops). Common fixes: chains only go to a stronger button (light > heavy), a limit on chain length or on
   reusing a move in one combo, throws can't grab a stunned opponent, and hitstun decay. CI runs the audit
   with `--allow-infinites` until this is decided; then drop the flag so new infinites fail the build.
3. **Every normal is minus on block, and almost all are punishable**, jabs included (e.g. Ryokan's jab −4,
   punished by a jab). Blocking is heavily rewarded. Worth settling while designing the 16 movesets.
4. **The F1 overlay shows the wrong frame advantage.** It uses `hitstun − recovery` / `blockstun − recovery`,
   which ignores the active frames and the order of updates: the jab shows +6 / +0 but is really +2 / −4.
   The audit's measured numbers are the right ones.
5. Fighters with an odd width (Titan, 75 px) are clamped at a whole-number half width by `fighter_sim.gd` and a
   fractional one by the pushbox code: half a pixel, harmless, noted so nobody chases it.

## Fixed by this work
- **P1's hits never reached the view.** Hit/block events are written onto the defender while the attacker
  updates, and P2's own update cleared them in the same frame. So P1's melee hits on P2 had no sparks or screen
  shake (P2's hits on P1 were fine), and sound would have had the same problem. `MatchSim.step()` now clears the
  events once per frame (regression test in `test_match.gd`).
