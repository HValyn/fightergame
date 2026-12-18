# Mahnaz: The Tide of Gwadar (Balochistan, Gwadar)

**Fantasy:** the free-diver. Calm as water: she lets you come, turns your attack around and washes you away.
**Archetype:** counter-fighter. 100 health, smooth and a bit slow.

## In 10 seconds you see
You hit her and **the water flashes, your hit does nothing, and she hits back.**

## Signature: Tide Turn parry (SPECIAL)
A stance. Any melee or projectile hit during it does nothing, and melee triggers Tide Turn Strike. Throws beat
it. It already exists and is tested. The change is in the feel: a water-splash flash, a short slow-motion beat on
a successful parry, and a "Shabash!" pop.

## Movement
- **Glides**: a smooth walk (5.4) with less start and stop, a slightly lower floatier jump, and a long smooth
  dash. Slower in a fight than Hamza or Sana but never jerky.

## Auto combo (ATTACK, mash): flowing kicks
4 steps that **flow without pauses**, like one long movement: swell kick, ripple jab, a spinning lighthouse
kick, then a **wave push** (a palm strike with a splash that pushes the opponent across the screen). The rhythm is
a wave: long, long, long, CRASH.
- **Low** (down + ATTACK): sand sweep, shell pick, waterspout.

## Specials
| Input | Move | What it does | Status |
|---|---|---|---|
| SPECIAL | **Tide Turn** | parry stance, counters melee | exists |
| forward | **Crashing Wave** | a wave that rolls along the floor; she follows in behind it | exists |
| down | **Waterspout** | rising kick in a column of water (anti-air) | exists |
| back | **Ebb Step** | slides back, invincible, like the tide going out, then sweeps forward again with a low kick. Gets away from pressure and punishes a whiff | new move (no new sim feature) |

The old table had "Undertow, pulls the opponent in" on back. That was Hamza's signature, so it's Ebb Step now.

## Super: Storm Surge (100 meter)
A **super parry**: she stands still for about a second while the sea rises behind her. Anything that hits her
(even a projectile) triggers a big wave counter. **If nothing comes, the wave crashes forward anyway**, so the
super is never wasted against a careful player (the casual audience shouldn't feel cheated). The only counter super.

## CPU personality
Waits. Parries attacks it sees coming (at higher skill only, or the parry feels unfair at BEGINNER), throws waves
from mid range, Ebb Steps out of pressure. At low skill it rarely parries and plays like a slow kick fighter.

## Changes from today's `mahnaz.json`
New Ebb Step on back, auto combo gets a fourth step (wave push), the super becomes a parry stance that fires
anyway. The parry, wave and waterspout stay.

## Clips (~25)
- Shared base.
- Her own: auto combo × 4, low × 3, parry stance (loop) + Tide Turn Strike, Crashing Wave, Waterspout, Ebb Step
  (glide back + sweep), super (stance, wave).
- Mixamo search words: "capoeira" (flowing kicks, ginga for the glide), "kick", "block", "palm strike". Her pashk
  hem needs the cloth sim most of all (it's knee-length).

## Questions for you
1. Is a parry fun for your daughter to play, or only fun to play against? If not, a casual option: hold SPECIAL to
   stay in the parry stance as long as you like.
2. Storm Surge firing anyway: good, or does a counter super need to be a pure read?
