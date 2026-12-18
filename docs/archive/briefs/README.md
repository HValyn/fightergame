# Fighter briefs (Phase 2R, drafted 2026-12-09, waiting for the user's review)

One page per fighter: who they are, the one thing nobody else does, how mashing feels, the four specials, the
super, how they move, and the clip list for the 3D pilot. They replace the "Draft identities" table in
`docs/REDO_PLAN.md`. **Nothing here is built yet.** Once the user signs off, each brief becomes that fighter's
new `godot/data/characters/<id>.json` and their animation list.

| | Brief |
|---|---|
| Hamza | [hamza.md](hamza.md): runner, kite-string pull |
| Bashir Pehlwan | [bashir.md](bashir.md): grappler, armour |
| Ali Changezi | [ali.md](ali.md): karateka, charged Kiai Wave |
| Sana | [sana.md](sana.md): taekwondo, fights in the air |
| Palwasha | [palwasha.md](palwasha.md): squash zoner, ball off the wall |
| Mahnaz | [mahnaz.md](mahnaz.md): counter-fighter, parry |

## The cast at a glance

Rules (from `REDO_PLAN.md`): one signature per fighter that shows within 10 seconds; **the same direction does the
same job for everyone**: SPECIAL alone = signature, forward = get in, down = defence / anti-air, back = utility
(unique to each).

| | Signature (SPECIAL) | Mashing ATTACK feels like | Ender | Movement | Super |
|---|---|---|---|---|---|
| Hamza | pulls you to him on a kite string | a fast 5-hit drum roll | knockdown, stays close | **runs**, air dash | reels you in, kite-string beatdown |
| Bashir | grab that ignores blocking | two heavy slaps, then he picks you up | **slam into the wall** | slow, no dash, armour | grab super (unblockable) |
| Ali | hold SPECIAL to charge a bigger wave | four even, clean beats | pushes you to wave distance | balanced, the "default" | full-screen beam |
| Sana | launches you and **follows into the air** | kicks only, ending up in the sky | air spike back to the floor | fast, **double jump** | motorbike across the screen |
| Palwasha | ball comes back off the far wall | short, keeps you away | push-away to ball range | quick back-dash | a rally: balls from every wall |
| Mahnaz | parry, then counter | flowing, smooth kicks | wave push | glides, a bit slow | counter stance that crashes anyway |

## Overlaps fixed against the old table
- **Hamza and Sana both had a double jump.** Now only Sana has it. Hamza keeps the air dash and gets the run.
- **Hamza and Sana both ended up behind the opponent.** Now only Hamza does (Rooftop Drop). Sana's bike charge
  is gone: her forward special is the Throttle Slide, and the bike moves to her super.
- **Hamza and Mahnaz both pulled the opponent in.** Pulling stays Hamza's. Mahnaz's back special is now Ebb Step,
  an invincible step back that sweeps forward again.
- **Bashir's down special was a low shockwave**, but down = defence. Now down is Mugdar Swing (anti-air with his
  club) and the shockwave moves to back.

## New sim features the briefs need (each with tests and the soak)
Ordered by how many fighters use them. Already exist: tether pull, teleport behind, command throw, armour, parry,
wall-bouncing projectiles, low profile, invincibility.

| Feature | Who | Notes |
|---|---|---|
| **Air specials** (SPECIAL + direction in the air) | Hamza, Sana | Hamza: dive kick. Sana: air tornado / axe. |
| **Air auto combo + launcher follow** | Sana | After a launcher, ATTACK jumps her up after the opponent automatically. |
| **Combo grab** (a grab that works on hitstun, but not on block) | Bashir | Ends his auto combo. The anti-infinite rule "throws whiff on hitstun" stays for real throws; this is a separate `grab_on_hit` property, usable once per combo. |
| **`wall_bounce`** | Bashir, Sana (super) | Already on the CLAUDE.md "not simulated yet" list. |
| **Run** (keep holding forward after a dash) | Hamza | Stop on release, on block, or by attacking. |
| **Hold-to-charge special** | Ali | 3 levels by frames held. Must be in the rollback state. |
| **Powered-up next special** (a buff with a timer) | Ali | Focus. Lasts one special or 3 seconds. |
| `ground_bounce` | none yet | Leave it unsimulated unless a brief asks for it later. |

## What the user decides
1. React to each fighter (keep / change / swap moves). The **Questions** at the bottom of each brief are the
   ones I can't settle alone.
2. Mixamo or phone filming for the signature moves? Each clip list says which clips probably exist on Mixamo
   (search words, not exact names: I haven't checked the library) and which need filming or hand-keying.
