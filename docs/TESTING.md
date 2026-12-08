# Testing

What runs, where, and what it found. The plan behind it is `docs/STRATEGY.md` Part 1; this page is the
state of things.

## What runs on every push / pull request (GitHub Actions, `.github/workflows/tests.yml`)

| Check | What it answers | Run it yourself |
|---|---|---|
| Python tests (prototype, sprite pipeline, rig art) | Do the Python tools still work? | `cd prototype && python -m pytest -q`, `python -m pytest -q tools/sprite_pipeline/tests tools/rig_art/tests` |
| Godot simulation tests (`godot/tests/test_*.gd`, 74) | Does each rule/move do what its data says? | `scripts/run_godot_tests.sh` |
| Soak, 50 matches with new seeds each run | Can any input sequence break the game? Is the state fully saveable (rollback)? | `godot --headless --path godot -s res://tools/soak.gd -- --matches=200 --seed=1` |
| Frame-data audit | Which moves are unsafe, what punishes them, what combos exist, any infinites? | `godot --headless --path godot -s res://tools/frame_audit.gd -- --out=/tmp/audit.md` |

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

## The balance table (`godot/tools/balance.gd`, `scripts/balance.sh`)

CPU vs CPU (HARD) win rates for every pair of fighters, each pair played on both sides:

    scripts/balance.sh                                 # release roster, 12 seeds, all cores (~5 s)
    scripts/balance.sh --chars=hamza,sana --seeds=48   # a closer look at one matchup

It measures the generic CPU's playstyle, not true balance, so use it to find outliers, then look at *why* (which
moves deal the damage) before changing frame data. The CPU mostly presses jab and short kick, so their damage
weighs heavily here; fireball + uppercut fighters do well against it.

## Known issues (found by these tools, not fixed yet)

1. **Every normal is minus on block, and almost all are punishable**, jabs included (e.g. Ryokan's jab −4,
   punished by a jab). Blocking is heavily rewarded. The targets are now in `docs/RELEASE_PLAN.md` (frame-data
   philosophy); each fighter's new JSON in Phase 2 follows them.
2. *(Fixed 2026-12-07: the overlay now measures with `AdvantageMeter`, tested against FrameLab.)*
   **The F1 overlay showed the wrong frame advantage.** It uses `hitstun − recovery` / `blockstun − recovery`,
   which ignores the active frames and the order of updates: the jab shows +6 / +0 but is really +2 / −4.
   The audit's measured numbers are the right ones.
3. *(Fixed 2026-12-07 for Bashir, who replaces Titan: smaller knockback, combos up to 30 damage.)*
   **Titan's corner combos are weak** (16–18 damage) since corner pushback: his big knockback now pushes him out
   of range. Tune when his moveset is redone.
4. Fighters with an odd width (Titan, 75 px) are clamped at a whole-number half width by `fighter_sim.gd` and a
   fractional one by the pushbox code: half a pixel, harmless, noted so nobody chases it.

5. **CPU balance (2026-12-08, 24 seeds, five fighters):** Ali wins ~75 % of CPU matches, Palwasha ~61 %, Hamza
   ~24 %; Sana and Bashir sit near 45 %. Ali's fireball + uppercut suit the CPU; Hamza's light damage vs his 85 health does not. Retune in Phase 5
   with all six fighters in (or earlier if Arcade feels lopsided).

`frame_audit.gd --allow-infinites` still exists for experiments, but CI no longer uses it: any infinite fails.

## Fixed by this work
- **Drawn rounds could repeat forever** (nobody scored on a draw; ~10 % of random-input soak matches never
  ended). A drawn round (equal health at time-out, or a double KO) now counts for both players; if both reach
  2 rounds together the match is a draw (`MatchSim.match_over` with `match_winner == 0`).
- **Corner infinites for every character.** Three causes, three rules: a chain can't reuse a move
  (`FighterSim.chain_used`), throws can't grab a fighter in hitstun/knockdown/blockstun, and the attacker is
  pushed back when the defender is within 40 px of the wall (`pushback_vel`, 1.5 × the move's knockback,
  decaying). The audit now finds none and CI fails on any new one. Tests: `tests/test_rules.gd`.
- **P1's hits never reached the view.** Hit/block events are written onto the defender while the attacker
  updates, and P2's own update cleared them in the same frame. So P1's melee hits on P2 had no sparks or screen
  shake (P2's hits on P1 were fine), and sound would have had the same problem. `MatchSim.step()` now clears the
  events once per frame (regression test in `test_match.gd`).

## Casual check (`tools/casual_check.gd`, added 2026-12-08)
`godot --headless --path godot -s res://tools/casual_check.gd -- --matches=30` plays a casual bot (simple controls:
walks in, mashes ATTACK, specials now and then, SUPER when ready, blocks a third of attacks) against the CPU at each
skill, with the adaptive CPU off and on, and prints the human win rate. Target: easy levels lose to it, hard ones
beat it.
