# Sana: Full Throttle (Sindh, Karachi)

**Fantasy:** the delivery rider with a taekwondo black belt: kicks you into the air and follows you up there.
**Archetype:** air fighter. Fast, 95 health, kicks only.

## In 10 seconds you see
She **kicks you into the air, jumps after you and keeps kicking up there**, then spikes you down.

## Signature: Tornado Kick launcher (SPECIAL) and her air game
A spinning kick that **launches** the opponent. If you then press ATTACK, she **jumps up after them by herself**
and her **air auto combo** starts (2–3 air kicks and an axe kick that spikes them to the floor). A casual player
gets the whole air combo by mashing: SPECIAL, then ATTACK ATTACK ATTACK. New sim features: launcher follow (the
auto jump) and an air auto combo.

## Movement
- **Double jump** (keeps; only she has it now). Fast walk (5.8), floaty jump.
- **Air specials** (new, shared with Hamza): SPECIAL in the air does an air Tornado Kick.

## Auto combo (ATTACK, mash): kicks that rise
**Kicks only**, 4 steps: ap chagi, low dollyeo, dollyeo chagi, and the last kick **launches**. Keep mashing and
she follows into the air combo (as above). One continuous rising line, unlike Bashir's grab or Ali's push-back.
- **Low** (down + ATTACK): low dollyeo, then a slide (low profile), then a launch.
- In the air, ATTACK = the air auto combo even without a launcher (jump-in kicks).

## Specials
| Input | Move | What it does | Status |
|---|---|---|---|
| SPECIAL | **Tornado Kick** | launcher, followed by the air combo with ATTACK | exists, add launch + follow |
| forward | **Throttle Slide** | slides in low under high attacks, safe on block, launches on hit | exists as a normal, becomes a special |
| down | **Kick Start** | rising kick, invincible at the start (anti-air) | exists |
| back | **Sky Axe** | hops up and brings an axe kick down: an **overhead** (must be blocked standing). Beats players who crouch-block | exists (moves from forward to back) |

## Super: Full Throttle (100 meter)
She whistles, **her motorbike roars across the screen** and runs over the opponent, she jumps on in passing, and
on hit it slams them into the far wall (wall bounce, shared with Bashir). Hits anywhere on the ground, so jumping
avoids it, like Ali's beam but it ends with her on the other side.

## CPU personality
Aggressive in the air: jumps in with air kicks, slides under waves, and goes for the launcher whenever the player
is close. Uses Sky Axe on players who crouch.

## Changes from today's `sana.json`
Launcher follow and air auto combo (new), Throttle Slide becomes the forward special, Sky Axe moves to back, auto
combo becomes kicks only (today it starts with a jab), the super becomes the motorbike.

## Clips (~25)
- Shared base, plus double jump.
- Her own: auto combo × 4 (all kicks), **air combo × 3** (air kick, air kick, axe spike), slide, tornado kick,
  kick start, sky axe, super (whistle, ride, jump on the bike: the bike itself is a separate model or an
  in-engine sprite).
- Mixamo search words: "taekwondo" / "kick" (front, roundhouse, spin, axe, jump kick), "slide", "flip". Air
  combos are often hand-keyed; the air clips may need editing in Blender.

## Questions for you
1. The motorbike in the super: worth it? It's a second model to make and render. A fallback is a flying kick
   with the bike's headlight as an effect.
2. Should the auto jump after a launcher be automatic (always) or need ATTACK? I lean to ATTACK, so the player
   chooses.
