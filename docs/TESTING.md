# Testing

What runs, where, and what it found. Godot not on PATH? `GODOT=/path/to/godot scripts/run_godot_tests.sh`.
Everything at once, three processes in parallel (about 3 minutes): `scripts/run_tests_parallel.sh`.

## What runs on every push / pull request (GitHub Actions, `.github/workflows/tests.yml`)

| Check | What it answers | Run it yourself |
|---|---|---|
| Python tests (rig art pipeline) | Do the Python tools still work? | `python -m pytest -q tools/rig_art/tests` |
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
moves deal the damage) before changing frame data. Since 2026-12-11 the CPU follows up a hit along the fighter's
`auto_combo` (the player's ATTACK combo), so the table reflects the simple-controls game better than before.

**Which moves deal the damage** (`godot/tools/damage_report.gd`, 2026-12-11): CPU vs CPU matches with every hit
credited to the attacker's move, per fighter: share of damage, damage / hits / blocks per match.

    godot --headless --path godot -s res://tools/damage_report.gd -- --rows=ali --seeds=6
    godot --headless --path godot -s res://tools/damage_report.gd -- --rows=bashir --vs=ali --seeds=12   # one matchup

A move missing from the list never lands (that's how Bashir's Kushti Charge, which didn't move, was found).

## The motion lab (`godot/tools/motion_lab.gd`, `motion_lab_run.gd`, added 2026-12-16 for Phase A)
Smoothness as numbers, because Claude can't watch motion. It records the pose the game would draw for P1 on every
frame (view functions only, the sim is untouched) and measures, with hitstop frames left out:
- **speed**: mean angular speed of the body bones (deg/frame); **jerk**: RMS third difference of the angles;
- **pops**: a bone turning more than 20 deg in one frame and twice as fast as on the frames either side (a snap:
  state changes with no blend, IK elbow flips; a quick blended move is not one);
- **dead stops**: the body nearly stops for a frame between two moving stretches (key -> stop -> key);
- **slide**: px the planted (lower) foot travels while grounded in idle, walk, crouch or an attack.

```
godot --headless --path godot -s res://tools/motion_lab_run.gd -- --p1=hamza --all-moves   # a line per move
godot --headless --path godot -s res://tools/motion_lab_run.gd -- --p1=hamza --walk        # foot slide
godot --headless --path godot -s res://tools/motion_lab_run.gd -- --p1=hamza --cpu --seed=4 --frames=900
godot --disable-vsync --path godot -s res://tools/motion_lab_run.gd -- --p1=pahar --move=pahar_lp_low \
    --from=6 --to=30 --out=/abs/prefix      # + <prefix>_strip.png (frames, onion skin, speed curve) and .txt
```
In the strip, red cells are pops and orange cells dead stops; the curve's bands are the states. It records what
the fight view draws (`PoseBlender` with its `PoseOverlap`); `--no-blend` records the sim's own pose instead,
`--no-overlap` the blend without the overlap trail.

Numbers on 2026-12-16 (pops counted as spikes; all moves / CPU vs CPU seed 4, 900 frames). "Sim pose" is
`--no-blend` (what was drawn before PoseBlender), "drawn" is what the fight view draws now:

| fighter | moves, sim pose: pops, stops | moves, drawn | moves, step 3 | moves, step 2 | CPU, sim pose: pops, stops, jerk | CPU, drawn | CPU, step 3 | CPU, step 2 |
|---|---|---|---|---|---|---|---|---|
| hamza | 27, 28 | 14, 19 | 9, 15 | 9, 11 | 46, 64, 20.8 | 20, 61, 17.8 | 4, 45, 9.3 | 4, 36, 8.9 |
| bashir | 34, 29 | 21, 21 | 13, 13 | 15, 11 | 50, 70, 24.9 | 23, 65, 21.4 | 11, 43, 12.6 | 13, 34, 12.4 |
| ali | 27, 24 | 13, 18 | 7, 12 | 7, 11 | 60, 73, 20.4 | 20, 67, 15.9 | 6, 44, 8.7 | 6, 30, 8.6 |
| sana | 29, 36 | 21, 27 | 16, 12 | 17, 14 | 45, 67, 42.0 | 30, 53, 35.1 | 25, 38, 27.2 | 26, 34, 26.6 |
| palwasha | 27, 22 | 12, 18 | 5, 12 | 6, 11 | 54, 60, 25.2 | 22, 52, 20.3 | 11, 38, 10.7 | 15, 34, 9.8 |
| mahnaz | 26, 21 | 19, 15 | 16, 10 | 15, 11 | 50, 61, 22.0 | 31, 48, 17.3 | 23, 42, 11.8 | 25, 39, 11.6 |
| pahar | 32, 24 | 18, 18 | 16, 13 | 15, 10 | 51, 66, 24.2 | 20, 60, 19.9 | 18, 37, 10.2 | 20, 29, 9.4 |
| jalal | 32, 28 | 21, 20 | 22, 15 | 22, 11 | 85, 71, 32.0 | 59, 75, 30.7 | 62, 56, 25.3 | 57, 47, 25.3 |

"Step 3" = after Phase A step 3 (same day): the last ~30 % of startup accelerates into the hit, the hit frames keep
moving (a little past the hit pose, or toward the follow-through), recovery starts from there. Hamza's heavy
straight on its own: pops 1 -> 0, dead stops 1 -> 0, jerk 10.3 -> 3.3. Most remaining dead stops are idle and
walk-back frames (not attacks); Sana's and Jalal's CPU numbers are their CPUs flipping between walk and block.

"Step 2" = after Phase A step 2 (2026-12-17, `PoseOverlap`): the head trails the hips' turn, forearms and hands
trail the upper arm, the weapon trails the chest, a few degrees at most, fading out over the strike frames so hit
frames stay exact. Dead stops drop for everyone (Hamza's CPU match 45 -> 36, Ali 44 -> 30), jerk a little; frames
where a bone turns over 30 deg drop too (Pahar 160 -> 124, Palwasha 180 -> 162). The pop count goes up by 1-4 for
some fighters, but the jumps themselves are the same size: the frames before a hit are smoother now, so the
(unchanged) hit-frame jump counts as a spike. `--no-overlap` gives the numbers without it.

Walk foot slide (unchanged by blending): 470-910 px per 160 frames of walking, i.e. the foot skates the whole way.
A first version counted every frame over 20 deg as a pop; that made a blended move (several fast frames) look
worse than one big snap, so pops are spikes now (`POP_SPIKE`). Jalal's CPU count stays high because the CPU flips
between walking forward and blocking (his block raises the oar) every few frames.

What the first looks showed: the planted foot skates the whole walk (the walk cycle runs on time, not distance);
moves whose base is a crouch snap into it in one frame and snap back to standing at the end (no blend between
states); the far arm of two-handed weapons flips its elbow mid-swing (140-175 deg in a frame); startup -> active is
a one-frame snap by design (impact frames hold); recovery often barely moves, then snaps. (Step 3 fixed the last
two: see above.)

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

5. **CPU balance** (HARD, 16 seeds = 480 matches, 2026-12-24, after 0.3.0's second combos): Mahnaz 58 %, Sana 57 %,
   Palwasha 50 %, Hamza 46 %, Bashir 45 %, Ali 44 %. The widest pair is Sana beating Ali 72 %. With 6 seeds the table
   swings by about 10 points, so use at least 16 before changing a number.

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
beat it. D4 target: a masher must not beat HARD (skill 2). Before D4 it won 73 %, because the CPU never
turned its own hits into combos; now 53 % (coin flip; 83 % with the adaptive CPU, which eases off once it wins
rounds). MEDIUM and below: the masher wins 90–100 %. 0.3.0 (16 matches a row, so +-12 points):
63 % against HARD, 69 % with the adaptive CPU, MEDIUM 88 %; 79 % of basic attacks missed, as before.
It also prints how many of the bot's basic attacks missed. `--step-in=N` tries another step-in distance (0 = off),
`--step-always` steps even when the step can't reach (2026-12-15, 24 matches: off 96 % missed and HARD 50 %;
always-step 34 % missed but HARD 63 %; the shipped "only if it reaches" 79 % missed, since the bot mashes from up to
130 px, and HARD 54 %). `--vs=jalal,pahar` plays only against those CPU fighters (2026-12-15, 24 matches: the
same as vs Hamza and Bashir, whose frame data they use: HARD 38 %, 29 % adaptive; story mode's continues ease it).
