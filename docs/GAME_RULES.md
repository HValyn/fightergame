# Game rules (reference)

How the fight works, as the simulation implements it. Most of these are guarded by tests in `godot/tests/`; to
change one, change the test on purpose and say why in the pull request.

## Defence
- Guard = hold away from the attacker **by position** (cross-ups work). Plain down doesn't guard.
- Lows need a crouch guard, overheads a standing guard. Throws are unblockable and beat armor.
- Rear guard: holding toward the opponent blocks a *projectile* coming from behind (a ball back off the wall).
  It never blocks melee.
- Parry (Mahnaz): a stance move with the `parry` property; a hit during its active frames does nothing and a melee
  hit starts its `counter` move (in the character's `extras`). Throws beat it.

## Attacks
- Specials need a fresh button press; the motion must finish within 8 frames of the press and is consumed.
- Cancels need a fresh or buffered press inside the cancel window, only after the attack connected.
- Hitstop freezes both fighters; knockback applies after it.
- Projectiles: one per player; opposing ones cancel. Wall-bounce projectiles: `bounces`, `back`.
- Move properties: `invincible_startup`, `invincible_all`, `low_profile` (evades HIGH), `armor` (`armor_hits`;
  takes damage, no stun), `teleport_behind`, `airborne` hop, `lunge` (travels at `LUNGE_SPEED`, stops on contact),
  `weapon` (an extra hurtbox on the weapon during active and recovery). Back-dash has invincible frames.
- Not simulated yet: `wall_bounce`, `ground_bounce`.

## No infinite combos
- A chain can't reuse a move (`chain_used`, reset by any attack from neutral).
- Throws whiff on a fighter in hitstun, knockdown or blockstun.
- Corner pushback moves the attacker when the defender is within `CORNER_RANGE` of the wall.
- CI fails on any infinite the frame-data audit finds.

## Controls
- Players use **simple controls** (`FighterSim.simple_controls`): ATTACK runs the fighter's `auto_combo` (hold or
  mash; each step is a cancel, so the last hit must connect), SPECIAL + direction picks a special by its `"simple"`
  key, SUPER, double-tap = dash. The CPU, tests and tools use classic inputs (motions) and reach the same moves.
  Tools that script a human side set `simple_controls = false`. Auto combos must be measured to connect.
- Directions in `InputFrame` are screen-absolute; `MotionDetector` normalises them by facing.
- Step-in: a basic attack from neutral that falls short by up to `STEP_IN_MAX` steps in during startup. Only when
  a simple-controls fighter is in the match (so CPU vs CPU and the balance table are untouched), never against a
  reeling opponent (that made jab infinites), and only when the step reaches.
- Jumps: holding the jump's direction keeps its speed (steering is `AIR_CONTROL` x walk speed); diagonal jumps go
  at least `MIN_JUMP_SPEED`. Every fighter can jump over every other.

## Rounds, meter, CPU
- A drawn round (time-out with equal health, double KO) counts for both; both at 2 = drawn match
  (`match_winner == 0`). Matches end within 3 rounds.
- Super meter (max 100) carries over between rounds, resets at match start. Landing a hit gives 5 + damage/4,
  taking one gives 4, blocks 2-3. Supers cost meter.
- Adaptive CPU: `AIController.skill` is a float (-1 BEGINNER .. 3 BRUTAL); `MatchSim.adaptive_cpu` moves it between
  rounds and main.gd carries it between matches. After a landed hit the CPU follows the fighter's `auto_combo`, so
  changing an auto combo changes the CPU and the balance table.
- Training (practice and tutorial): no clock, no KO (health stops at 1), health and meter refill after 60 frames
  in neutral.
