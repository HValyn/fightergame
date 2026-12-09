# Hamza: The Rooftop Runner (Punjab, Walled City, Lahore)

**Fantasy:** the kid who runs across the rooftops at Basant, never stops moving and reels people in like a kite.
**Archetype:** rushdown. Low health (85), the fastest fighter on the ground.

## In 10 seconds you see
He **runs** at you, his kite string **yanks you to him**, then a drum roll of hits. He's never far away.

## Signature: Charkhi Tether (SPECIAL)
Throws the weighted charkhi spool. On hit, the string **pulls the opponent to him**, close enough for ATTACK to
connect right away. On block, nothing is pulled and he is a little minus. Exists today (negative knockback). The
change is to make it the centre of his game: the pull lands you inside his auto combo's range, and the CPU uses it
whenever it's at mid range.

## Movement
- **Run** (new): double-tap forward, keep holding, and he keeps running until you let go or attack. Nobody else runs.
- **Air dash** (keeps). **No double jump** any more: that belongs to Sana now.
- Fast walk (6.3), high and quick jump.

## Auto combo (ATTACK, mash): fast drum roll
5 hits, quick and light, low damage each: jab, jab, elbow, snap kick, **roundhouse that knocks down**. He ends next
to the opponent as they get up, so mashing again keeps the pressure on. The rhythm is tak-tak-tak-tak-BOOM.
- **Low** (down + ATTACK): shin tap, low jab, gutter sweep (knockdown).
- Today it's 3 hits ending in the charkhi. The charkhi moves out of the combo so the pull stays special.

## Specials
| Input | Move | What it does | Status |
|---|---|---|---|
| SPECIAL | **Charkhi Tether** | projectile that pulls on hit | exists, retune |
| forward | **Rooftop Dive** | hops up and dives down feet-first at an angle; in the air it's an air special from any jump or air dash | new (air specials) |
| down | **Patang Uppercut** | rising uppercut, invincible at the start: his anti-air and "get off me" | exists |
| back | **Rooftop Drop** | vanishes over the edge and lands behind the opponent (no hit, invincible). Used to cross them up or get out of a corner | exists (moves from forward to back) |

## Super: Basant Kite Storm (100 meter)
The kite string shoots across the screen. If it catches, he reels them in through a sky full of kites into a
beatdown: tether, reel, flurry, final kick. A projectile super, so you can use it from far away (Ali's is a beam,
Bashir's a grab).

## CPU personality
Always moving forward. Runs in, tethers at mid range, mashes the combo. When he's losing he uses Rooftop Drop to
cross the player up.

## Changes from today's `hamza.json`
Remove the double jump, add the run, move Rooftop Drop to back, new Rooftop Dive on forward, auto combo 3 → 5 hits
ending in a knockdown. Cut normals nothing uses (probably Patang Hammer and Elbow Drive as normals; the elbow
stays in the combo).

## Clips (~25)
- Shared base: idle, walk fwd/back, crouch, jump up/fwd/back, block high/low, hit high/low, knockdown, get up,
  throw, thrown, intro, win, lose.
- His own: **run loop**, air dash, auto combo × 5 (jab, jab, elbow, snap kick, roundhouse), low combo × 3,
  charkhi throw + reel, rooftop dive, patang uppercut, vanish + land (Rooftop Drop), super (throw, reel, flurry).
- Mixamo search words: "run", "jab", "elbow", "roundhouse", "uppercut", "flying kick" / "dive". Film or hand-key:
  **the charkhi throw and reel** (a spool throw isn't a fighting move), the vanish.

## Questions for you
1. Run on double-tap-and-hold, or should he *always* run when you hold forward (simpler for a casual player, but
   then he can't walk)? I lean to double-tap.
2. Is Hamza OK with losing the double jump? It's the cleanest way to make Sana the air fighter.
