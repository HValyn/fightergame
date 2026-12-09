# Bashir Pehlwan: The Akhara Lion (Punjab, village akhara near Gujranwala)

**Fantasy:** the village pehlwan. He walks through your punches, grabs you and throws you into the wall.
**Archetype:** armoured grappler. The most health (125), the slowest.

## In 10 seconds you see
He **walks through a hit without flinching** (armour flash), picks you up and **slams you into the wall**, and
the whole screen shakes.

## Signature: Dhobi Pachhar (SPECIAL)
A command grab at short range: it **ignores blocking**, beats armour, and loses to jumps and to getting hit first.
It already exists as a command throw. The change is in the feel: a longer reach than a normal throw, a bigger
slam, and the CPU uses it on players who block a lot. Mashing ATTACK ends in a grab too (below), so grabs are his
whole identity.

## Movement
- Slow walk (3.6), **no dash** (double-tap does a single heavy step instead), low heavy jump.
- **Armour** on his big moves (1 hit). That's how he gets in: he walks through jabs.

## Auto combo (ATTACK, mash): slap, slap, lift
3 steps, slow and heavy: thappar slap, second slap, then **he grabs and lifts you and slams you into the wall**
(combo grab, new). Mashing as Bashir should feel like picking someone up, nothing like Hamza's drum roll.
- The combo grab only connects if the slaps hit (a grab that works on hitstun). On block the third step is a
  shove that pushes them away instead. This is a new sim property, separate from real throws, which still whiff on
  hitstun (the anti-infinite rule stays).
- If the opponent is near a wall: **wall bounce**, and they come back to him (new sim feature).
- **Low** (down + ATTACK): mitti swipe, pindli kick, dharti stomp (knockdown).

## Specials
| Input | Move | What it does | Status |
|---|---|---|---|
| SPECIAL | **Dhobi Pachhar** | command grab, unblockable | exists |
| forward | **Kushti Charge** | shoulder charge with armour across half the screen | exists |
| down | **Mugdar Swing** | swings the club off his back in an overhead arc: armoured anti-air | new move (no new sim feature) |
| back | **Akhara Pound** | slams the clay, a shockwave runs along the floor and hits low: his answer to zoners, jump over it | exists (moves from down to back) |

## Super: Akhara Lion Slam (100 meter)
A grab super: a short-range unblockable lunge. On a catch, a cinematic of three slams on the akhara clay, the last
one bouncing off the wall. Whiffs on a jump, so it's a read, unlike Ali's beam that you can throw from anywhere.

## CPU personality
Patient. Walks forward, armours through pokes, grabs blockers, Mugdar-swings jumpers. At low health he uses the
charge more.

## Changes from today's `bashir.json`
New combo grab ender and wall bounce, new Mugdar Swing (down), Akhara Pound moves to back, dash replaced with a
heavy step. Known issue 3 (weak corner combos) goes away because the combo now ends in a grab, not a hit chain.

## Clips (~25)
- Shared base (see Hamza).
- His own: heavy step, armour flinch (a hit landing while he keeps moving), slap × 2, lift-and-slam (combo grab),
  low combo × 3, Dhobi Pachhar, Kushti Charge, Mugdar Swing, Akhara Pound, super (lunge + 3 slams), thrown-
  into-wall (for the opponent: everyone needs this clip).
- Mixamo search words: "wrestling", "suplex", "shoulder throw", "slap", "stomp", "charge". Mixamo has a fair
  amount of wrestling. Film or hand-key: **the club swing**, the pehlwan intro (thigh slaps, clay in the hands).

## Questions for you
1. Combo grab into the wall when he's near one: is the wall bounce worth a new sim feature, or is a big knockdown
   enough? I think the wall bounce is what sells him.
2. Should he catch projectiles (the old table's back special)? I dropped it: his armour already walks through
   them, and Akhara Pound reaches zoners. It's one less new feature.
